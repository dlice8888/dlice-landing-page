import test from "node:test";
import assert from "node:assert/strict";
import { createSupabaseInventoryCatalogAdapter } from "../../src/supabase-inventory-catalog-adapter.mjs";

test("tenant inventory mapping invokes the authenticated Owner Edge action with explicit tenant scope", async () => {
  const calls = [];
  const adapter = createSupabaseInventoryCatalogAdapter({
    functions: { invoke: async (name, options) => {
      calls.push({ name, body: options.body });
      return { data: { ok: true, inventory_mapping: { inventoryItemId: options.body.inventory_item_id } }, error: null };
    } },
  });
  const result = await adapter.mapTenantInventoryItemAtomically({
    tenantId: "tenant-1", branchId: "branch-1", inventoryItemId: "item-1", evidenceReference: "owner-approved-source-1",
  });
  assert.deepEqual(result, { inventoryItemId: "item-1" });
  assert.deepEqual(calls, [{
    name: "dlice-orders",
    body: {
      action: "erp-map-tenant-inventory-item", tenant_id: "tenant-1", branch_id: "branch-1",
      inventory_item_id: "item-1", evidence_reference: "owner-approved-source-1",
    },
  }]);
});

test("tenant inventory mapping fails closed without Edge client, tenant scope or Owner authorization", async () => {
  assert.throws(() => createSupabaseInventoryCatalogAdapter({}), { code: "INVENTORY_EDGE_CLIENT_REQUIRED" });
  const adapter = createSupabaseInventoryCatalogAdapter({
    functions: { invoke: async () => ({ error: { code: "42501", message: "forbidden" }, data: null }) },
  });
  await assert.rejects(adapter.mapTenantInventoryItemAtomically({
    tenantId: "tenant-1", branchId: "branch-1", inventoryItemId: "item-1", evidenceReference: "owner-approved-source-1",
  }), { code: "42501" });
});
