import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");

const edge = readFileSync(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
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
  assert.match(edge, /admin\.rpc\("dlice_finalize_due_reseller_sales_orders"/);
});

test("reseller workspace calls authenticated Edge actions and never calls privileged RPCs directly", () => {
  assert.match(ui, /call\('erp-list-reseller-order-catalog'/);
  assert.match(ui, /call\('erp-list-reseller-sales-orders'/);
  assert.match(ui, /call\('erp-create-reseller-sales-order'/);
  assert.match(ui, /call\('erp-edit-reseller-sales-order'/);
  assert.match(ui, /data-edit-reseller-order/);
  assert.match(ui, /Menunggu finalisasi harga/);
  assert.doesNotMatch(ui, /supabase\.rpc\('dlice_(?:list_reseller_order_catalog|list_reseller_sales_orders|create_reseller_sales_order)'/);
});

test("due prices are finalized before reseller order listing or new order creation", () => {
  const listStart = edge.indexOf('if (action === "erp-list-reseller-sales-orders")');
  const createStart = edge.indexOf('if (action === "erp-create-reseller-sales-order")');
  const listPreflight = edge.indexOf('admin.rpc("dlice_list_reseller_sales_orders"', listStart);
  const listFinalize = edge.indexOf('admin.rpc("dlice_finalize_due_reseller_sales_orders"', listStart);
  const listQuery = edge.indexOf('admin.rpc("dlice_list_reseller_sales_orders"', listPreflight + 1);
  const createPreflight = edge.indexOf('admin.rpc("dlice_list_reseller_sales_orders"', createStart);
  const createFinalize = edge.indexOf('admin.rpc("dlice_finalize_due_reseller_sales_orders"', createStart);
  const createRpc = edge.indexOf('admin.rpc("dlice_create_reseller_sales_order_provisional"', createStart);
  assert.ok(listStart >= 0 && listPreflight > listStart && listFinalize > listPreflight && listQuery > listFinalize);
  assert.ok(createStart >= 0 && createPreflight > createStart && createFinalize > createPreflight && createRpc > createFinalize);
  assert.match(edge, /if \(finalizeError \|\| Number\(finalized\?\.failedCount \|\| 0\) > 0\)/);
  assert.match(edge, /RESELLER_TIER1_RETAIL_PRICE_PARITY_REQUIRED/);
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
