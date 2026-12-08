import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const [edge, tenantPermissions, migration, pgTap, ui] = await Promise.all([
  readFile(new URL("supabase/functions/dlice-orders/index.ts", root), "utf8"),
  readFile(new URL("supabase/functions/dlice-orders/tenant-permissions.ts", root), "utf8"),
  readFile(new URL("supabase/migrations/20261206063012_procurement_po_approval.sql", root), "utf8"),
  readFile(new URL("supabase/tests/procurement_purchase_order_approval.test.sql", root), "utf8"),
  readFile(new URL("erp.html", root), "utf8"),
]);

const route = (action) => {
  const start = edge.indexOf(`if (action === "${action}")`);
  assert.notEqual(start, -1, `missing route for ${action}`);
  const end = edge.indexOf("\n  if (action ===", start + 1);
  return edge.slice(start, end === -1 ? undefined : end);
};

const assertBefore = (source, guard, operation, label) => {
  const guardIndex = source.indexOf(guard);
  const operationIndex = source.indexOf(operation);
  assert.ok(guardIndex >= 0, `${label} must have its tenant/branch guard`);
  assert.ok(operationIndex > guardIndex, `${label} must guard before data access or mutation`);
};

test("PO acceptance exposes only the individually scoped procurement routes", () => {
  assert.match(edge, /const action = safeText\(body\.action, 80\)/);
  const listed = tenantPermissions.match(/const TENANT_SCOPED_ACCEPTANCE_ACTIONS = new Set\(\[([\s\S]*?)\]\);/)?.[1] ?? "";
  const allowed = new Set([...listed.matchAll(/"([^"]+)"/g)].map((match) => match[1]));
  for (const action of [
    "erp-create-purchase-requisition",
    "erp-transition-purchase-requisition",
    "erp-list-purchase-orders",
    "erp-list-purchase-order-approval-policies",
    "erp-create-purchase-order-approval-policy",
    "erp-approve-purchase-order-approval-policy",
    "erp-update-purchase-order",
  ]) assert.ok(allowed.has(action), `${action} must be available to Tenant B acceptance`);
  for (const action of ["erp-create-purchase-order", "erp-receive-purchase-order", "erp-reconcile-purchase-receipt"]) {
    assert.equal(allowed.has(action), false, `${action} must remain blocked until separately certified`);
  }
});

test("requisition creation and submission check branch membership before service-role RPCs", () => {
  const create = route("erp-create-purchase-requisition");
  assertBefore(create, "requireBranchAccess(branchId)", 'admin.rpc("erp_create_purchase_requisition"', "requisition creation");
  const transition = route("erp-transition-purchase-requisition");
  assertBefore(transition, "branchAccess(old.branch_id)", 'admin.rpc("erp_transition_purchase_requisition"', "requisition transition");
  assert.match(transition, /if \(\["approved", "rejected", "converted"\]\.includes\(next\) && !isOwner\)/);
});

test("PO reads and transitions are restricted to active branch assignments and scoped permissions", () => {
  assert.match(edge, /const branchAccess = async \(branchId: string\): Promise<boolean> => \{\n    if \(isOwner\) return true;/);
  const list = route("erp-list-purchase-orders");
  assertBefore(list, "branchAccess(branchId)", "await q", "purchase-order list");
  assert.match(list, /branchIdsForActor\(\)/);
  assert.match(list, /q\.eq\("branch_id",branchId\)/);

  const update = route("erp-update-purchase-order");
  assert.match(update, /const permission=\["approve","reject"\]\.includes\(poAction\)\?"finance":"procurement"/);
  assertBefore(update, "branchAccess(old.branch_id)", 'admin.rpc("procurement_transition_purchase_order_atomic"', "purchase-order transition");
  assert.match(update, /p_tenant_id:branch\.tenant_id,p_branch_id:old\.branch_id/);
});

test("policy routes require branch scope at the Edge and active Tenant Owner scope in RPC", () => {
  const list = route("erp-list-purchase-order-approval-policies");
  assertBefore(list, "requireBranchAccess(branchId)", 'admin.from("procurement_purchase_order_approval_policies")', "PO policy list");
  assert.match(list, /\.eq\("tenant_id",branch\.tenant_id\)\.eq\("branch_id",branchId\)/);
  const create = route("erp-create-purchase-order-approval-policy");
  assertBefore(create, "requireBranchAccess(branchId)", 'admin.rpc("procurement_create_purchase_order_approval_policy"', "policy creation");
  assert.match(create, /p_idempotency_key:idempotencyKey/);
  assert.match(migration, /unique \(tenant_id,create_idempotency_key\)/);
  assert.match(migration, /PROCUREMENT_PO_POLICY_IDEMPOTENCY_KEY_REUSED/);
  assert.match(edge, /const requireBranchAccess = async[\s\S]*?for \(let attempt = 0; attempt < 3; attempt\+\+\)[\s\S]*?branchAccess\(branchId\)[\s\S]*?return fail\("Akses tenant\/cabang tidak diizinkan\.", 403, origin\)[\s\S]*?return fail\("Akses cabang sementara tidak dapat diverifikasi\.[^"]*", 503, origin\)/);
  assert.match(create, /catch \{\s*return fail\("Layanan pembuatan policy PO sementara tidak tersedia\.[^"]*",503,origin\)/);
  const approval = route("erp-approve-purchase-order-approval-policy");
  assert.ok(approval.includes('admin.rpc("procurement_approve_purchase_order_approval_policy"'));
  assert.match(migration, /tm\.tenant_id=v_policy\.tenant_id and tm\.user_id=p_actor_user_id\s+and tm\.status='active' and tm\.role='tenant_owner'/);
  assert.match(migration, /if v_policy\.created_by=p_actor_user_id then/);
  assert.match(pgTap, /policy creation cannot cross tenant and branch scope/);
  assert.match(pgTap, /owner from another tenant cannot approve a PO policy/);
});

test("branch-scoped purchasing UI supports policy creation, review and independent approval", () => {
  assert.match(ui, /id="poApprovalPolicyForm"/);
  assert.match(ui, /erp-create-purchase-order-approval-policy/);
  assert.match(ui, /erp-list-purchase-order-approval-policies/);
  assert.match(ui, /created_by!==session\.user\.id/);
  assert.match(ui, /idempotency_key:idempotencyKey/);
});
