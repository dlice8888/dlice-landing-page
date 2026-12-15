import test from "node:test";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

test("tenant inventory mapping is classified as Inventory and remains Owner-only", () => {
  assert.ok(edge.includes('"erp-map-tenant-inventory-item": "inventory"'));
  const start = edge.indexOf('if (action === "erp-map-tenant-inventory-item")');
  const end = edge.indexOf('if (action === "erp-map-tenant-recipe-scope")', start);
  assert.ok(start >= 0 && end > start);
  const handler = edge.slice(start, end);
  assert.ok(handler.includes("if (!isOwner)"));
  assert.ok(handler.includes('admin.rpc("map_tenant_inventory_item"'));
  assert.ok(handler.includes("actor.user.id"));
  assert.ok(handler.includes("branch.tenant_id"));
  assert.ok(handler.includes("evidence_reference"));
});
