import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261212063325_20261211220000_procurement_supplier_invoice_intake.sql", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const permissions = readFileSync("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");
const ui = readFileSync("erp.html", "utf8");
const runtimeProbe = readFileSync("tests/runtime/procurement-supplier-invoice-intake-local.mjs", "utf8");
const replayWorkflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const replayScript = readFileSync("scripts/qa/disposable-migration-replay.sh", "utf8");
const apMigration = readFileSync("supabase/migrations/20261212063328_20261211220100_procurement_supplier_three_way_ap.sql", "utf8");
const paymentMigration = readFileSync("supabase/migrations/20261212063330_20261211220200_procurement_supplier_payment_settlement.sql", "utf8");

test("supplier invoice proof storage is private, bounded, and restricted to supported MIME types", () => {
  assert.match(migration, /'dlice-supplier-invoice-proofs'\s*,\s*'dlice-supplier-invoice-proofs'\s*,\s*false\s*,\s*5242880/s);
  assert.match(migration, /array\['application\/pdf','image\/jpeg','image\/png','image\/webp'\]/);
  assert.match(migration, /attachment_sha256/);
  assert.match(migration, /attachment_mime_type/);
  assert.match(migration, /attachment_size_bytes/);
});

test("invoice intake validates tenant, branch, PO and active supplier before storing proof", () => {
  const start = edge.indexOf('if(action==="erp-procurement-create-invoice")');
  const end = edge.indexOf('if(action==="erp-procurement-list-invoices")', start);
  assert.ok(start >= 0 && end > start, "invoice create handler must exist");
  const handler = edge.slice(start, end);
  const branchAuthorization = handler.indexOf("await procurementInvoiceBranchAccess(branchId)");
  const branchTenantLookup = handler.indexOf('admin.from("branches")');
  const poLookup = handler.indexOf('admin.from("purchase_orders")');
  const supplierLookup = handler.indexOf('admin.from("supplier_tenant_links")');
  const upload = handler.indexOf("storage.upload(proofPath");
  assert.ok(branchAuthorization >= 0 && branchAuthorization < branchTenantLookup);
  assert.ok(branchTenantLookup < poLookup && poLookup < supplierLookup && supplierLookup < upload);
  assert.match(handler, /eq\("branch_id",branchId\)/);
  assert.match(handler, /eq\("tenant_id",branch\.tenant_id\)/);
  assert.match(handler, /eq\("status","active"\)/);
  assert.match(edge, /const procurementInvoiceBranchAccess = async/);
  assert.match(edge, /\.lte\("starts_on",\s*today\)[\s\S]*\.or\(`ends_on\.is\.null,ends_on\.gte\.\$\{today\}`\)/);
  assert.match(handler, /storage\.upload\(proofPath,bytes,\{contentType:mime,upsert:false\}\)/);
  assert.match(handler, /await sha256Bytes\(bytes\)/);
  assert.match(handler, /signatureMatches/);
  assert.match(handler, /attachment_object_path!==proofPath/);
  assert.match(handler, /existingProof\.arrayBuffer\(\)/);
});

test("database intake is service-role-only, branch-scoped, idempotent and audited atomically", () => {
  assert.match(migration, /revoke all on function public\.procurement_receive_supplier_invoice[\s\S]*from public,anon,authenticated/);
  assert.match(migration, /grant execute on function public\.procurement_receive_supplier_invoice[\s\S]*to service_role/);
  assert.match(migration, /b\.id=p_branch_id and b\.tenant_id=p_tenant_id and b\.status='active'/);
  assert.match(migration, /tm\.tenant_id=p_tenant_id and tm\.user_id=p_actor_user_id and tm\.status='active'/);
  assert.match(migration, /po\.id=p_purchase_order_id and po\.branch_id=p_branch_id/);
  assert.match(migration, /pg_advisory_xact_lock/);
  assert.match(migration, /SUPPLIER_INVOICE_IDEMPOTENCY_KEY_REUSED/);
  assert.match(migration, /SUPPLIER_INVOICE_NUMBER_EXISTS/);
  assert.match(migration, /insert into public\.admin_audit_logs/);
});

test("three-way match and AP posting require independent tenant-scoped approval", () => {
  assert.match(apMigration, /procurement_match_supplier_invoice[\s\S]*SUPPLIER_INVOICE_BRANCH_ASSIGNMENT_REQUIRED/);
  assert.match(apMigration, /procurement_approve_supplier_invoice[\s\S]*INDEPENDENT_INVOICE_APPROVER_REQUIRED/);
  assert.match(apMigration, /procurement_invoice_match_lines[\s\S]*reviewed_by=p_actor_user_id/);
  assert.match(apMigration, /procurement_prepare_supplier_ap_journal[\s\S]*SUPPLIER_AP_FINANCE_PERMISSION_REQUIRED/);
  assert.match(apMigration, /procurement_finalize_supplier_ap_journal[\s\S]*INDEPENDENT_SUPPLIER_AP_POSTER_REQUIRED/);
  assert.match(apMigration, /procurement_ap_finance_account_mappings/);
  assert.match(apMigration, /procurement_ap_postings/);
  assert.match(apMigration, /OPEN_FISCAL_PERIOD_REQUIRED/);
  assert.match(apMigration, /source_type='procurement_supplier_invoice'/);
  assert.match(apMigration, /status='draft'/);
  assert.match(apMigration, /status='posted'/);
});

test("supplier payment and settlement remain posted-AP, tenant, independent and immutable", () => {
  assert.match(paymentMigration, /procurement_supplier_payments/);
  assert.match(paymentMigration, /procurement_supplier_payment_settlements/);
  assert.match(paymentMigration, /POSTED_SUPPLIER_INVOICE_REQUIRED/);
  assert.match(paymentMigration, /POSTED_TENANT_AP_JOURNAL_REQUIRED/);
  assert.match(paymentMigration, /INDEPENDENT_SUPPLIER_PAYMENT_EXECUTOR_REQUIRED/);
  assert.match(paymentMigration, /INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED/);
  assert.match(paymentMigration, /SUPPLIER_PAYMENT_AMOUNT_MISMATCH/);
  assert.match(paymentMigration, /SETTLEMENT_RECONCILER_REQUIRED|SUPPLIER_SETTLEMENT/);
  assert.match(paymentMigration, /PROCUREMENT_SUPPLIER_PAYMENT_RECORD_IMMUTABLE/);
  assert.match(paymentMigration, /revoke all on function public\.procurement_record_supplier_payment[\s\S]*from public,anon,authenticated/);
  assert.match(paymentMigration, /grant execute on function public\.procurement_reconcile_supplier_payment[\s\S]*to service_role/);
});

test("invoice create/list are per-action tenant-accepted; AP posting/payment remain fail-closed", () => {
  const tenantAccepted = [
    "erp-procurement-list-invoices",
    "erp-procurement-create-invoice",
  ];
  const stillBlocked = [
    "erp-procurement-match-invoice",
    "erp-procurement-approve-invoice",
    "erp-procurement-prepare-ap",
    "erp-procurement-finalize-ap",
    "erp-procurement-record-payment",
    "erp-procurement-reconcile-payment",
  ];
  for (const action of [...tenantAccepted, ...stillBlocked]) {
    assert.ok(edge.includes(`"${action}"`), `${action} handler must be preserved`);
  }
  for (const action of tenantAccepted) {
    assert.ok(permissions.includes(`"${action}"`), `${action} requires explicit per-action tenant acceptance`);
  }
  for (const action of stillBlocked) {
    assert.doesNotMatch(permissions, new RegExp(`"${action}"`), `${action} must remain blocked until separate authenticated E2E`);
  }
  assert.match(permissions, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
  assert.match(edge, /const procurementInvoiceBranchAccess = async/);
  assert.match(edge, /if\(!isPlatformOwner&&!hasPerm\("procurement"\)&&!hasPerm\("finance"\)\)/);
});


test("invoice intake UI retains idempotency across identical retries", () => {
  assert.match(ui, /id="supplierInvoiceIntakeForm"/);
  assert.match(ui, /id="supplierInvoiceProof" type="file"/);
  assert.match(ui, /const fingerprint=JSON\.stringify\(invoice\)/);
  assert.match(ui, /saved\?\.fingerprint===fingerprint\?saved\.key:crypto\.randomUUID\(\)/);
  assert.match(ui, /sessionStorage\.setItem\(stateKey/);
  assert.match(ui, /file_base64:btoa\(binary\)/);
});

test("runtime acceptance requires a confirmed disposable loopback stack and reports no credentials", () => {
  assert.match(runtimeProbe, /LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes"/);
  assert.match(runtimeProbe, /127\.0\.0\.1.*localhost.*::1/);
  assert.match(runtimeProbe, /isServiceRoleKey\(local\.SERVICE_ROLE_KEY\)/);
  assert.match(runtimeProbe, /secretsPrinted:\s*false/);
  assert.match(runtimeProbe, /crossCreateA\.response\.status,\s*403/);
  assert.match(runtimeProbe, /crossCreateB\.response\.status,\s*403/);
  assert.match(runtimeProbe, /crossList\.response\.status,\s*403/);
  assert.match(replayScript, /supabase functions serve dlice-orders --no-verify-jwt/);
  assert.match(replayScript, /tests\/runtime\/procurement-supplier-invoice-intake-local\.mjs/);
  assert.match(replayScript, /kill "\$function_pid"/);
  assert.match(replayWorkflow, /disposable-migration-replay\.sh/);
});


test("local supplier invoice runtime retries only transient Edge gateway 502 with a strict bound", () => {
  assert.match(runtimeProbe, /attempt < 6/);
  assert.match(runtimeProbe, /result\.response\.status !== 502/);
  assert.match(runtimeProbe, /setTimeout\(resolve, 300 \* \(attempt \+ 1\)\)/);
  assert.ok(runtimeProbe.includes("application responses (including 4xx/5xx from the handler) are returned as-is."));
});
