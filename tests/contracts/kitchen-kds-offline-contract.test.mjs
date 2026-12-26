import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261023175347_kitchen_kds_idempotency_modifiers.sql", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const platform = readFileSync("supabase/migrations/20261023175514_tenant_branch_platform_foundation.sql", "utf8");
const tenantIntegrity = readFileSync("supabase/migrations/20261023175946_tenant_branch_integrity_constraints.sql", "utf8");
const posDispatch = readFileSync("supabase/migrations/20261023180455_kds_pos_deferred_dispatch.sql", "utf8");
const kdsE2E = readFileSync("tests/staging/kds-pos-stock-positive.mjs", "utf8");
const masterWorkflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const e6Start = masterWorkflow.indexOf("  authenticated-e6:");
const e6End = masterWorkflow.indexOf("  legacy-contract-path-filter:", e6Start);
const kdsWorkflow = masterWorkflow.slice(e6Start, e6End);
const hrE2E = readFileSync("tests/staging/hr-onboarding-positive.mjs", "utf8");
const ui = readFileSync("erp.html", "utf8");

test("KDS tickets are branch-scoped, source-linked, versioned and idempotent", () => {
  assert.match(migration, /create table if not exists public\.kitchen_tickets/i);
  assert.match(migration, /branch_id uuid not null references public\.branches/i);
  assert.match(migration, /idempotency_key text/i);
  assert.match(migration, /unique index[^;]*kitchen_tickets_order_unique/i);
  assert.match(migration, /unique index[^;]*kitchen_tickets_pos_sale_unique/i);
  assert.match(migration, /enable row level security/i);
  assert.match(migration, /revoke all on table public\.%I from anon, authenticated/i);
});

test("order and POS events create KDS tickets without duplicating a source", () => {
  assert.match(migration, /create or replace function public\.dlice_dispatch_kitchen_ticket/i);
  assert.match(migration, /create trigger[^;]*kitchen_ticket/i);
  assert.match(migration, /on conflict do nothing/i);
  assert.match(migration, /payment_status\s*=\s*'paid'/i);
});

test("POS retry key returns the original result and rejects changed payloads", () => {
  assert.match(migration, /create table if not exists public\.pos_idempotency_requests/i);
  assert.match(migration, /payload_fingerprint/i);
  assert.match(migration, /create or replace function public\.erp_create_pos_sale_idempotent/i);
  assert.match(edge, /erp-create-pos-sale/);
  assert.match(edge, /pos_create_order_with_fulfillment_atomic/);
  assert.match(edge, /idempotency_key/);
});

test("KDS API enforces operational permission and branch scope", () => {
  assert.match(edge, /erp-list-kitchen-tickets/);
  assert.match(edge, /erp-transition-kitchen-ticket/);
  assert.match(edge, /branchAccess\(/);
  assert.match(edge, /kitchen_ticket_transition/i);
});

test("modifier and substitution snapshots preserve the sale-time recipe choice", () => {
  assert.match(migration, /create table if not exists public\.product_modifiers/i);
  assert.match(migration, /create table if not exists public\.recipe_substitutions/i);
  assert.match(migration, /modifier_snapshot jsonb/i);
  assert.match(migration, /substitution_snapshot jsonb/i);
});

test("offline sync receipt records deduplicate device operations", () => {
  assert.match(migration, /create table if not exists public\.offline_sync_receipts/i);
  assert.match(migration, /device_id text not null/i);
  assert.match(migration, /client_operation_id text not null/i);
  assert.match(migration, /unique\s*\(device_id, client_operation_id\)/i);
});

test("paid online orders and POS sales consume recipe stock atomically", () => {
  assert.match(migration, /create table if not exists public\.order_stock_consumptions/i);
  assert.match(migration, /create or replace function public\.dlice_consume_order_recipe_stock/i);
  assert.match(migration, /reference_type,reference_id,notes,created_by/i);
  assert.match(migration, /active_recipe_required/i);
  assert.match(migration, /insufficient_stock/i);
});

test("tenant membership, branch settings, warehouse, waste, handover and integrations have private data boundaries", () => {
  for (const table of ["tenants","tenant_memberships","tenant_invites","warehouses","branch_settings","shift_handover_records","inventory_waste_events","integration_connections","integration_outbox","backup_restore_runs"]) {
    assert.match(platform, new RegExp("create table if not exists public\\."+table, "i"));
    assert.match(platform, new RegExp("'"+table+"'", "i"));
  }
  assert.match(platform, /enable row level security/i);
  assert.match(migration, /revoke all on table public\.%I from anon, authenticated/i);
  assert.match(edge, /tenant_memberships/);
  assert.match(edge, /erp-record-waste/);
  assert.match(edge, /erp-create-shift-handover/);
  assert.match(edge, /erp-save-branch-setting/);
  assert.match(edge, /erp-create-tenant/);
});

test("ERP UI exposes KDS, offline replay, modifiers, substitutions, waste and handover controls", () => {
  for (const id of ["loadKitchenTickets","syncOfflineSales","modifierForm","substitutionForm","stockTrackingForm","wasteForm","handoverForm","tenantForm","tenantInviteForm","branchSettingForm","integrationForm","backupRunForm"]) {
    assert.match(ui, new RegExp('id="' + id + '"'));
  }
  assert.match(ui, /indexedDB\.open\(OFFLINE_DB/);
  assert.match(ui, /TRANSAKSI BELUM DIKONFIRMASI SERVER/);
  assert.match(ui, /erp-sync-offline-operation/);
  assert.match(ui, /actor_user_id:session\.user\.id/);
  assert.match(ui, /item\.actor_user_id!==session\.user\.id/);
  assert.match(ui, /if\(\[401,403,409\]\.includes\(e\.status\)\)/);
  const offlineSync = ui.slice(ui.indexOf("async function syncOfflineSales"), ui.indexOf("\n$('syncOfflineSales').onclick"));
  assert.match(offlineSync, /if\(e\.status&&e\.status<500\)\{note\(/);
  assert.match(offlineSync, /antrean tidak dihapus|tidak dihapus otomatis/);
  assert.doesNotMatch(offlineSync, /if\(e\.status&&e\.status<500\)\{await offlineQueueDelete/);
});

test("tenant migration has balanced SQL dollar quotes and no duplicated table declarations", () => {
  assert.equal((platform.match(/\$\$/g) || []).length % 2, 0, "PL/pgSQL dollar quotes must be balanced");
  assert.doesNotMatch(platform, /as \$\n/, "PL/pgSQL function body must use a valid dollar-quote delimiter");
  assert.doesNotMatch(platform, /payload_fingerprint ~ '\^\[0-9a-f\]\{64\} check/, "waste idempotency fingerprint constraint must be complete");
  const declarations = [...platform.matchAll(/create table if not exists public\.(\w+)/gi)].map(m => m[1]);
  assert.equal(new Set(declarations).size, declarations.length, "each platform table should be declared once per migration");
});

test("tenant and branch identifiers are constrained consistently by composite foreign keys", () => {
  assert.match(tenantIntegrity, /unique\(tenant_id,id\)/i);
  assert.match(tenantIntegrity, /foreign key\(tenant_id,branch_id\) references public\.branches\(tenant_id,id\)/i);
  assert.match(tenantIntegrity, /foreign key\(branch_id,warehouse_id\) references public\.warehouses\(branch_id,id\)/i);
  assert.match(tenantIntegrity, /integration_outbox_tenant_branch_fkey/i);
});

test("POS KDS dispatch is deferred until sale lines and snapshots are written", () => {
  assert.match(posDispatch, /create constraint trigger dlice_kitchen_ticket_from_pos_sale/i);
  assert.match(posDispatch, /deferrable initially deferred/i);
  assert.match(posDispatch, /execute function public\.dlice_dispatch_kitchen_ticket/i);
});

test("POS reconciliation cross-checks sale lines, KDS, stock ledger, balances and audit", () => {
  assert.match(edge, /action === "erp-reconcile-pos-sale"/);
  assert.match(edge, /action === "erp-list-waste-events"/);
  assert.match(platform, /inventory_waste_posted/);
  assert.match(edge, /reference_type","pos_sale"/);
  assert.match(edge, /stock_movements/);
  assert.match(edge, /kitchen_ticket_items/);
  assert.match(edge, /audit_events/);
  assert.match(edge, /branchAccess\(branchId\)/);
});

test("manual staging E2E covers the required POS to report vertical slice", () => {
  for (const action of ["erp-create-pos-sale","erp-sync-offline-operation","erp-list-kitchen-tickets","erp-transition-kitchen-ticket","erp-list-sales","erp-reconcile-pos-sale"]) {
    assert.match(kdsE2E, new RegExp(action));
  }
  assert.match(kdsE2E, /idempotent_replay/);
  assert.match(kdsE2E, /erp-complete-production-batch/);
  assert.match(kdsE2E, /POS sale must not consume raw material/);
  assert.match(kdsE2E, /finished-goods balance/);
  assert.match(kdsE2E, /POS deducts Finished Goods only; raw-material balance remains unchanged/);
  assert.match(kdsE2E, /raw_materials_unchanged: true/);
  assert.match(kdsE2E, /finished_goods_movements/);
  assert.match(kdsE2E, /erp-reconcile-finished-goods/);
  assert.match(kdsE2E, /finally/);
  for (const unrelatedAction of ["erp-record-waste","erp-create-shift-handover","erp-acknowledge-shift-handover","erp-start-branch-checklist","erp-update-branch-checklist-item","erp-complete-branch-checklist"]) {
    assert.doesNotMatch(kdsE2E, new RegExp(unrelatedAction));
  }
  assert.ok(kdsWorkflow.includes("github.event_name == 'workflow_dispatch'"));
  assert.ok(kdsWorkflow.includes("github.ref == 'refs/heads/staging'"));
  assert.match(kdsWorkflow, /github\.ref\s*==\s*'refs\/heads\/staging'/);
  assert.match(kdsWorkflow, /github\.event_name\s*==\s*'workflow_dispatch'/);
  assert.ok(kdsWorkflow.includes("inputs.confirm_staging_mutations == true"));
  assert.match(masterWorkflow, /confirm_staging_mutations:[\s\S]{0,180}required:\s*true[\s\S]{0,80}default:\s*false/);
  assert.match(kdsWorkflow, /inputs\.confirm_staging_mutations\s*==\s*true/);
  assert.match(kdsWorkflow, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.doesNotMatch(kdsWorkflow, /STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
  assert.match(kdsE2E, /const cashierUserId = process\.env\.STAGING_CASHIER_USER_ID/);
  assert.match(kdsE2E, /STAGING_CASHIER_USER_ID must be a distinct identity from STAGING_OWNER_USER_ID/);
  assert.match(kdsE2E, /let ownerUserId = process\.env\.STAGING_OWNER_USER_ID/);
  assert.match(kdsE2E, /tokenForExistingUser/);
  assert.match(kdsE2E, /cashierUserId, ownerUserId/);
  assert.match(kdsE2E, /tokenForExistingUser/);
  assert.match(kdsE2E, /STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.doesNotMatch(kdsE2E, /STAGING_TEST_OWNER_(?:USERNAME|PASSWORD)/);
  assert.doesNotMatch(kdsE2E, /STAGING_TEST_BRANCH_A_(?:USERNAME|PASSWORD)/);
  assert.doesNotMatch(kdsE2E, /erp-create-tenant/);
  assert.doesNotMatch(kdsE2E, /erp-invite-tenant-member/);
  assert.doesNotMatch(kdsWorkflow, /STAGING_TEST_BRANCH_A_(?:USERNAME|PASSWORD)/);
});

test("tenant onboarding fails closed until cross-tenant isolation is accepted", () => {
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false/);
  assert.match(edge, /if \(action === "erp-create-tenant"\)[\s\S]{0,260}if \(!TENANT_ISOLATION_RELEASED\) return fail\("Tenant onboarding is paused until cross-tenant isolation tests pass\.", 423, origin\);/);
  assert.match(edge, /if \(action === "erp-invite-tenant-member"\)[\s\S]{0,280}if \(!TENANT_ISOLATION_RELEASED\) return fail\("Tenant onboarding is paused until cross-tenant isolation tests pass\.", 423, origin\);/);
});


test("legacy branch access helpers require active tenant membership before granting access", () => {
  const singleBranchHelper = edge.match(/const actorCanAccessBranch = async[\s\S]*?\n  };/);
  const branchListHelper = edge.match(/const actorBranchIds = async[\s\S]*?\n  };/);
  assert.ok(singleBranchHelper, "legacy single-branch authorization helper must exist");
  assert.ok(branchListHelper, "legacy branch-list authorization helper must exist");
  assert.match(singleBranchHelper[0], /tenant_memberships/);
  assert.match(singleBranchHelper[0], /tenant_id/);
  assert.match(singleBranchHelper[0], /status/, "membership must be active");
  assert.match(branchListHelper[0], /tenant_memberships/);
  assert.match(branchListHelper[0], /tenant_id/);
  assert.match(branchListHelper[0], /status/, "membership must be active");
});


test("staging KDS E2E uses only existing Owner-approved non-QA business records", () => {
  assert.match(kdsE2E, /No product activation, price creation, recipe activation/);
  assert.match(kdsE2E, /!\/qa\|test\|fixture\|sample\/i/);
  assert.match(kdsE2E, /mapping_status === "approved"/);
  assert.match(kdsE2E, /row\.is_active && row\.mapping_status === "approved"/);
  assert.match(kdsE2E, /row\.tracking_enabled/);
  assert.doesNotMatch(kdsE2E, /restoreQaProduct|erp-set-tenant-finished-goods-tracking|erp-set-product-stock-tracking/);
  assert.match(kdsE2E, /finally \{/);
  assert.match(kdsE2E, /closeCreatedShift\(\)/);
  assert.match(kdsE2E, /revokeLocalSession/);
});

test("manual POS E2E uses the existing least-privilege Cashier identity for transaction and shift mutations", () => {
  assert.match(kdsE2E, /const cashierUserId = process\.env\.STAGING_CASHIER_USER_ID/);
  assert.match(kdsE2E, /STAGING_CASHIER_USER_ID must be a valid UUID/);
  assert.ok(hrE2E.includes("STAGING_CASHIER_USER_ID=${employeeUserId}"));
  assert.doesNotMatch(kdsE2E, /b930897c-f8fb-443b-9056-e70c08b31446/);
  assert.match(kdsE2E, /membershipRows\[0\]\.role, "cashier"/);
  assert.match(kdsE2E, /membershipRows\[0\]\.permissions, \["pos"\]/);
  assert.match(kdsE2E, /profileRows\[0\]\.role, "branch_worker"/);
  assert.match(kdsE2E, /effectiveAssignments\.length, 1/);
  assert.match(kdsE2E, /cashierToken = cashierSession\.accessToken/);
  assert.match(kdsE2E, /erp-create-pos-sale/);
  assert.match(kdsE2E, /erp-close-shift/);
  assert.match(kdsE2E, /erp-reconcile-cash-drawer/);
  assert.match(kdsE2E, /call\("erp-list-inventory", \{ branch_id: branchId \}, ownerToken\)/);
  assert.match(kdsE2E, /call\("erp-reconcile-pos-sale", \{ branch_id: branchId, sale_id: saleId \}, ownerToken\)/);
});

test("POS E2E is gated on the existing Cashier/POS identity and never falls back to Owner for transactions", () => {
  assert.match(kdsE2E, /token = cashierToken/);
  assert.match(kdsE2E, /membershipRows\[0\]\.role, "cashier"/);
  assert.match(kdsE2E, /membershipRows\[0\]\.permissions, \["pos"\]/);
  assert.match(kdsE2E, /call\("erp-create-pos-sale",[\s\S]{0,400}cashierToken\)/);
  assert.match(kdsE2E, /call\("erp-reconcile-cash-drawer",[\s\S]{0,400}cashierToken\)/);
  assert.match(kdsE2E, /call\("erp-close-shift",/);
  assert.match(kdsWorkflow, /confirm_staging_mutations/);
  assert.ok(kdsWorkflow.includes("POS/KDS/Inventory/Finance E6"));
});
