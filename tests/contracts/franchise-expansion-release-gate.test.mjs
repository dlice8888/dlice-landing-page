import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const gap = await readFile("docs/architecture/FRANCHISE_EXPANSION_DOMAIN_GAP.md", "utf8");
const orders = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");

test("Franchise & Expansion is explicitly GAP until Owner policy and E6 exist", () => {
  assert.match(gap, /Status: \*\*GAP \/ NOT BUILT\*\*/);
  assert.match(gap, /No commercial terms, percentages, territory rules or approval authorities are inferred/);
  assert.match(gap, /Owner-approved franchise policy and legal agreement schema/);
  assert.match(gap, /Authenticated E6 with database reconciliation/);
});

test("Franchise tenant provisioning cannot bypass fail-closed tenant release gates", () => {
  assert.match(orders, /TENANT_ISOLATION_RELEASED = false/);
  assert.match(orders, /PUBLIC_TENANT_ROUTING_RELEASED = false/);
  assert.match(gap, /Do not create a franchise tenant, branch, user, membership or permission fixture/);
});
