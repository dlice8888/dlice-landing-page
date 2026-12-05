import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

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
