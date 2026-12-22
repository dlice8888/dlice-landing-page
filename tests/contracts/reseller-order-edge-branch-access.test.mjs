import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");

const edge = readFileSync(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);
const tenantPermissions = readFileSync(
  new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url),
  "utf8",
);
const migration = readFileSync(
  new URL("../../supabase/migrations/20261222130443_20261222183000_reseller_cutoff_provisional_finalization.sql", import.meta.url),
  "utf8",
);

test("reseller tenant members can load only branches returned by their tenant/assignment scope", () => {
  assert.match(edge, /const ids=await branchIdsForActor\(\)/i);
  assert.match(edge, /scopedBranches=await admin\.from\("branches"\)\.select\("tenant_id"\)\.in\("id",ids\)/i);
  assert.match(edge, /from\("tenants"\).*eq\("account_type","reseller"\)/i);
  assert.match(edge, /q=ids\?\.length\?q\.in\("id",ids\)/i);
});

test("reseller workspace branch listing does not grant cross-tenant access", () => {
  assert.match(edge, /branchIdsForActor/);
  assert.match(edge, /resellerWorkspaceAllowed/);
  assert.match(edge, /Izin cabang tidak diizinkan/);
});

test("reseller order RPCs are invoked only by the authenticated Edge Function service-role boundary", () => {
  assert.match(edge, /erp-list-reseller-order-catalog/);
  assert.match(edge, /erp-list-reseller-sales-orders/);
  assert.match(edge, /erp-create-reseller-sales-order/);
  assert.match(edge, /branchAccess\(branchId\)/);
  assert.match(edge, /account_type.*reseller/);
  assert.match(edge, /p_actor_user_id: actor\.user\.id/);
  assert.match(edge, /admin\.rpc\("dlice_create_reseller_sales_order_provisional"/);
  assert.match(edge, /admin\.rpc\("dlice_edit_reseller_sales_order_provisional"/);
  assert.doesNotMatch(edge, /admin\.rpc\("dlice_finalize_due_reseller_sales_orders"/);
});

test("reseller workspace calls authenticated Edge actions and never calls privileged RPCs directly", () => {
  assert.match(ui, /call\('erp-list-reseller-order-catalog'/);
  assert.match(ui, /call\('erp-list-reseller-sales-orders'/);
  assert.match(ui, /call\('erp-create-reseller-sales-order'/);
  assert.match(ui, /call\('erp-edit-reseller-sales-order'/);
  assert.match(ui, /data-edit-reseller-order/);
  assert.match(ui, /Menunggu finalisasi/);
  assert.doesNotMatch(ui, /supabase\.rpc\('dlice_(?:list_reseller_order_catalog|list_reseller_sales_orders|create_reseller_sales_order)'/);
});

test("cutoff finalization is independent of user traffic and reseller Edge actions do not invoke the global worker", () => {
  const listStart = edge.indexOf('if (action === "erp-list-reseller-sales-orders")');
  const createStart = edge.indexOf('if (action === "erp-create-reseller-sales-order")');
  const listEnd = edge.indexOf('if (action === "erp-edit-reseller-sales-order")',listStart);
  const createEnd = edge.indexOf('if (action === "erp-list-branches")',createStart);
  assert.ok(listStart>=0 && listEnd>listStart && createStart>=0 && createEnd>createStart);
  assert.match(edge.slice(listStart,listEnd),/admin\.rpc\("dlice_list_reseller_sales_orders"/);
  assert.match(edge.slice(createStart,createEnd),/admin\.rpc\("dlice_create_reseller_sales_order_provisional"/);
  assert.doesNotMatch(edge.slice(listStart,listEnd),/dlice_finalize_due_reseller_sales_orders/);
  assert.doesNotMatch(edge.slice(createStart,createEnd),/dlice_finalize_due_reseller_sales_orders/);
  assert.match(migration,/cron\.schedule\([\s\S]*?\* \* \* \* \*/);
  assert.match(migration,/internal\.run_reseller_cutoff_finalizer\(100\)/);
});

test("reseller provisional edits carry a durable idempotency key end-to-end", () => {
  assert.match(edge, /const idempotencyKey = safeText\(body\.idempotency_key, 160\)/);
  assert.match(edge, /p_idempotency_key: idempotencyKey/);
  assert.match(ui, /idempotencyKey:crypto\.randomUUID\(\)/);
  assert.match(ui, /idempotency_key:resellerEditingOrder\.idempotencyKey/);
  assert.match(ui, /let resellerCreateIdempotency=null/);
  assert.match(ui, /idempotency_key:resellerCreateIdempotency\.key/);
  assert.match(ui, /resellerCreateIdempotency=null/);
});

test("reseller order HQ approval is restricted to Platform Owner and routed through service-role RPCs", () => {
  assert.match(edge, /erp-list-reseller-order-approvals/);
  assert.match(edge, /erp-decide-reseller-order-approval/);
  assert.match(edge, /resellerOrderApprovalActions\.has\(action\) && !isPlatformOwner/);
  assert.match(edge, /admin\.rpc\("dlice_list_reseller_order_approvals"/);
  assert.match(edge, /admin\.rpc\("dlice_decide_reseller_order_approval"/);
  assert.match(ui, /id="resellerOrderApprovalPanel"/);
  assert.match(ui, /call\('erp-list-reseller-order-approvals'/);
  assert.match(ui, /call\('erp-decide-reseller-order-approval'/);
});

test("reseller order actions are individually tenant-scoped before global tenant release", () => {
  for (const action of [
    "erp-list-reseller-order-catalog",
    "erp-list-reseller-sales-orders",
    "erp-create-reseller-sales-order",
    "erp-edit-reseller-sales-order",
  ]) assert.ok(tenantPermissions.includes('"' + action + '"'), "missing individual branch-scope certification: " + action);
  const start = edge.indexOf('if (["erp-list-reseller-order-catalog"');
  const end = edge.indexOf('if (action === "erp-list-branches")', start);
  assert.ok(start >= 0 && end > start, "reseller branch-scoped route block must exist");
  const scoped = edge.slice(start, end);
  assert.match(scoped, /branchAccess\(branchId\)/);
  assert.match(scoped, /if \(!branchId \|\| !hasScopedBranchAccess\)/);
  assert.match(scoped, /dlice_create_reseller_sales_order_provisional/);
  assert.match(scoped, /dlice_edit_reseller_sales_order_provisional/);
});

test("Platform Owner reseller approvals are HQ-only and do not depend on a reseller branch id", () => {
  const approvalStart = edge.indexOf('if (action === "erp-list-reseller-order-approvals")');
  const scopeStart = edge.indexOf('if (["erp-list-reseller-order-catalog"');
  assert.ok(approvalStart >= 0 && approvalStart < scopeStart,
    "HQ approval routes must be handled outside the reseller branch-scoped block");
  assert.match(edge.slice(approvalStart, scopeStart), /if \(!isPlatformOwner\)/);
  assert.match(edge.slice(approvalStart, scopeStart), /dlice_list_reseller_order_approvals/);
  assert.match(edge.slice(approvalStart, scopeStart), /dlice_decide_reseller_order_approval/);
});
