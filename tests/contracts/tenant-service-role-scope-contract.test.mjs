import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const source = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);

const tenantPermissions = await readFile(
  new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url),
  "utf8",
);
const acceptance = tenantPermissions.match(/const TENANT_SCOPED_ACCEPTANCE_ACTIONS = new Set\(\[([\s\S]*?)\]\);/)?.[1] ?? "";
const certifiedActions = new Set([...acceptance.matchAll(/"([^"]+)"/g)].map((match) => match[1]));

test("unscoped service-role inventory writes and tenant invites remain blocked until individually certified", () => {
  for (const action of ["erp-accept-tenant-invite", "erp-save-inventory"]) {
    assert.ok(source.includes('"' + action + '"'), `missing handler for ${action}`);
    assert.equal(certifiedActions.has(action), false, `${action} must not be in the certified acceptance allowlist`);
  }
  assert.match(source, /if \(shouldBlockTenantSensitiveAction\(action, isPlatformOwner\)\)/);
  assert.match(tenantPermissions, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
  assert.match(tenantPermissions, /return action\.startsWith\("admin-"\) \|\| action\.startsWith\("erp-"\)/);
});

test("branch ID resolution is explicitly delegated to tenant-scoped membership helper", () => {
  assert.ok(source.includes("resolveTenantScopedBranchIds(membershipRows, assignedRows, branches || [])"));
});

test("branch and inventory reads use tenant membership and branch assignment guards", () => {
  assert.equal(certifiedActions.has("erp-list-branches"), true);
  assert.equal(certifiedActions.has("erp-list-inventory"), true);

  const branchListStart = source.indexOf('if (action === "erp-list-branches")');
  const branchListEnd = source.indexOf("\n  if (action ===", branchListStart + 1);
  const branchList = source.slice(branchListStart, branchListEnd);
  assert.match(branchList, /branchIdsForActor\(\)/);
  assert.match(branchList, /select\("id,tenant_id,code/);

  const inventoryStart = source.indexOf('if (action === "erp-list-inventory")');
  const inventoryEnd = source.indexOf("\n  if (action ===", inventoryStart + 1);
  const inventory = source.slice(inventoryStart, inventoryEnd);
  assert.match(inventory, /branchAccess\(branchId\)/);
  assert.match(inventory, /eq\("branch_id",branchId/);
  assert.match(inventory, /inventoryItemIds\.length/);
  assert.match(inventory, /\.in\("id",inventoryItemIds\)/);
  assert.match(inventory, /if\(!branchId\|\|!await branchAccess\(branchId\)\)/);
});

test("global funnel metrics are not exposed to tenant members before tenant-scoped reporting exists", () => {
  const start = source.indexOf('if (action === "admin-funnel-summary")');
  const end = source.indexOf('if (action === "list-products")', start);
  const block = source.slice(start, end);
  assert.match(block, /funnelPlatformOwner/);
  assert.match(block, /!TENANT_ISOLATION_RELEASED/);
  assert.match(block, /423/);
  assert.ok(block.indexOf("funnelPlatformOwner") < block.indexOf('from("funnel_daily_metrics")'));
});

test("service-role branch mutations derive scope from a database-backed branch authorization check", () => {
  const helpers = source.slice(source.indexOf("const actorCanAccessBranch"), source.indexOf("const actorBranchIds"));
  assert.match(helpers, /branches[\s\S]*?select\("tenant_id"\)[\s\S]*?eq\("id"/);
  assert.match(helpers, /tenant_memberships[\s\S]*?eq\("tenant_id"/);
  assert.match(helpers, /branch_assignments[\s\S]*?eq\("branch_id"/);
  for (const [action, marker] of [
    ["erp-open-shift", "branchAccess(branchId)"],
    ["erp-create-pos-sale", "branchAccess(branchId)"],
    ["erp-create-expense", "branchAccess(branchId)"],
    ["erp-create-purchase-requisition", "requireBranchAccess(branchId)"],
    ["erp-create-production-batch", "branchAccess(branchId)"],
    ["erp-create-cash-reconciliation", "branchAccess(branchId)"],
  ]) {
    const start = source.indexOf(`if (action === "${action}")`);
    const next = source.indexOf("\n  if (action ===", start + 1);
    const block = source.slice(start, next === -1 ? undefined : next);
    assert.ok(start >= 0 && block.includes(marker), `missing server-side scope guard for ${action}`);
  }
  const branchGuard = source.slice(source.indexOf("const requireBranchAccess"), source.indexOf("const branchIdsForActor"));
  assert.match(branchGuard, /for \(let attempt = 0; attempt < 3; attempt\+\+\)/);
  assert.match(branchGuard, /branchAccess\(branchId\)/);
  assert.match(branchGuard, /return fail\([\s\S]*?503/);
});


test("every handler using unscoped Head Office helpers remains behind per-action tenant-scope certification", () => {
  const starts = [...source.matchAll(/^  if\s*\(action\s*===\s*"([^"]+)"\)/gm)];
  for (let index = 0; index < starts.length; index++) {
    const action = starts[index][1];
    const start = starts[index].index;
    const end = starts[index + 1]?.index ?? source.length;
    const block = source.slice(start, end);
    if (/hasHQPermission\(|hasFinanceHQ\(/.test(block)) {
      assert.ok(
        !certifiedActions.has(action) ||
        ((action.startsWith("admin-") || action.startsWith("erp-")) && !["admin-login", "admin-session-info"].includes(action)),
        `unscoped HQ helper action is not gated: ${action}`,
      );
    }
  }
});
