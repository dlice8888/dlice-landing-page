import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");
const helper = await readFile("supabase/functions/dlice-orders/tenant-permissions.ts", "utf8");

test("global tenant release cannot unlock uncertified admin or ERP actions", () => {
  assert.match(edge, /shouldBlockTenantSensitiveAction\(action,\s*isPlatformOwner\)/);
  assert.doesNotMatch(edge, /!TENANT_ISOLATION_RELEASED[\s\S]{0,400}isTenantSensitiveAction/);
  assert.doesNotMatch(edge, /TENANT_SCOPE_UNCERTIFIED_ACTIONS/);
  assert.match(helper, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
});

test("tenant release flags remain fail-closed in this implementation batch", () => {
  assert.match(edge, /const TENANT_ISOLATION_RELEASED = false;/);
  assert.match(edge, /const PUBLIC_TENANT_ROUTING_RELEASED = false;/);
});


test("held POS orders and cash reconciliation reads are individually branch-scoped before gate exemption", () => {
  const heldStart = edge.indexOf('if (action === "erp-list-held-pos-orders")');
  const heldEnd = edge.indexOf('if (action === "erp-create-pos-sale-split")', heldStart);
  assert.ok(heldStart >= 0 && heldEnd > heldStart);
  const held = edge.slice(heldStart, heldEnd);
  assert.match(held, /hasPerm\("pos"\)/);
  assert.match(held, /branchAccess\(branchId\)/);
  assert.match(held, /eq\("actor_user_id", actor\.user\.id\)/);
  assert.match(helper, /"erp-list-held-pos-orders"/);

  const financeStart = edge.indexOf('if (action === "erp-list-cash-reconciliations")');
  const financeEnd = edge.indexOf('if (action === "erp-review-cash-reconciliation")', financeStart);
  assert.ok(financeStart >= 0 && financeEnd > financeStart);
  const finance = edge.slice(financeStart, financeEnd);
  assert.match(finance, /hasPerm\("finance"\)/);
  assert.match(finance, /hasPerm\("reports"\)/);
  assert.match(finance, /branchAccess\(branchId\)/);
  assert.match(finance, /\.eq\("branch_id",\s*branchId\)/);
  assert.match(helper, /"erp-list-cash-reconciliations"/);
});
