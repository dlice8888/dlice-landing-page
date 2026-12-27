import test from "node:test";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import { createSupabaseMenuRecipeAdapter } from "../../src/supabase-menu-recipe-adapter.mjs";

function fake() {
  const calls = [];
  const invokes = [];
  return {
    calls,
    invokes,
    client: {
      rpc: async (name, args) => {
        calls.push({ name, args });
        return { data: { ok: true }, error: null };
      },
      functions: {
        invoke: async (name, options) => {
          invokes.push({ name, body: options.body });
          return {
            data: {
              ok: true,
              catalog: { version: options.body.catalog_version },
              inventory_mapping: { inventoryItemId: options.body.inventory_item_id },
              recipe_scope: { recipeId: options.body.recipe_id },
            },
            error: null,
          };
        },
      },
    },
  };
}

test("Owner catalog publication uses the authenticated dlice-orders action; availability and pricing use scoped RPCs", async () => {
  const f = fake();
  const adapter = createSupabaseMenuRecipeAdapter(f.client);
  const publication = await adapter.publishProductCatalogAtomically({
    tenantId: "t1", version: 3, products: [{ product_id: "p1" }], categories: [], branchIds: ["b1"],
  });
  await adapter.setBranchProductAvailabilityAtomically({
    tenantId: "t1", branchId: "b1", actorId: "u1", productId: "p1",
    available: true, reason: "available", expectedVersion: 1,
  });
  await adapter.resolveEffectiveProductPriceReadOnly({
    tenantId: "t1", branchId: "b1", actorId: "u1", productId: "p1", businessAt: "2026-11-28",
  });

  assert.deepEqual(publication, { version: 3 });
  assert.deepEqual(f.invokes[0], {
    name: "dlice-orders",
    body: {
      action: "erp-publish-tenant-product-catalog", tenant_id: "t1", catalog_version: 3,
      products: [{ product_id: "p1" }], categories: [], branch_ids: ["b1"],
    },
  });
  assert.deepEqual(f.calls.map((x) => x.name), ["set_branch_product_availability", "resolve_effective_product_price"]);
  assert.deepEqual(f.calls[1].args, {
    p_tenant_id: "t1", p_branch_id: "b1", p_actor_user_id: "u1",
    p_product_id: "p1", p_business_at: "2026-11-28",
  });
});

test("tenant recipe scope mapping uses the Owner-authorized Edge action, not a client RPC call", async () => {
  const f = fake();
  const adapter = createSupabaseMenuRecipeAdapter(f.client);
  const recipe = await adapter.mapTenantRecipeScopeAtomically({
    branchId: "b1", recipeId: "r1", productId: "p1", evidenceReference: "owner-approval-recipe-1",
  });
  assert.deepEqual(recipe, { recipeId: "r1" });
  assert.deepEqual(f.invokes.map((x) => x.body.action), ["erp-map-tenant-recipe-scope"]);
  assert.deepEqual(f.calls, []);
});

test("tenant inventory mapping uses the authenticated Platform Owner Edge action, never a client RPC", async () => {
  const f = fake();
  const adapter = createSupabaseMenuRecipeAdapter(f.client);
  const mapping = await adapter.mapTenantInventoryItemAtomically({
    tenantId: "t1", branchId: "b1", actorId: "caller-controlled-id",
    inventoryItemId: "i1", evidenceReference: "owner-approved inventory mapping",
  });
  assert.deepEqual(mapping, { inventoryItemId: "i1" });
  assert.deepEqual(f.invokes[0], {
    name: "dlice-orders",
    body: {
      action: "erp-map-tenant-inventory-item", tenant_id: "t1", branch_id: "b1",
      inventory_item_id: "i1", evidence_reference: "owner-approved inventory mapping",
    },
  });
  assert.deepEqual(f.calls, []);
});

test("BOM, version activation, stock quote and recipe rollout map to atomic RPCs", async () => {
  const f = fake();
  const adapter = createSupabaseMenuRecipeAdapter(f.client);
  await adapter.requestProductPriceChangeAtomically({
    tenantId: "t1", actorId: "u1", scope: "branch", productId: "p1",
    priceIdr: 100, effectiveFrom: "2026-12-01", reason: "cost", idempotencyKey: "price-key",
  });
  await adapter.saveRecipeBomAtomically({
    tenantId: "t1", branchId: "b1", actorId: "u1", recipeId: "r1", version: 2, lines: [], expectedVersion: 1,
  });
  await adapter.activateRecipeVersionAtomically({
    tenantId: "t1", branchId: "b1", actorId: "u1", recipeId: "r1", version: 2,
    effectiveFrom: "2026-12-01", expectedActiveVersion: 1,
  });
  await adapter.quoteMenuStockAvailabilityAtomically({
    tenantId: "t1", branchId: "b1", actorId: "u1", serviceDate: "2026-11-28", items: [],
  });
  await adapter.requestRecipeChangeAtomically({
    tenantId: "t1", branchId: "b1", actorId: "u1", recipeId: "r1",
    changeSet: {}, reason: "change", idempotencyKey: "change-key",
  });
  await adapter.approveAndRolloutRecipeChangeAtomically({
    tenantId: "t1", actorId: "u2", requestId: "rc1", decision: "approve", reason: "review", expectedVersion: 1,
  });
  assert.deepEqual(f.calls.map((x) => x.name), [
    "request_product_price_change", "save_recipe_bom", "activate_recipe_version",
    "quote_menu_stock_availability", "request_recipe_change", "approve_and_rollout_recipe_change",
  ]);
});

test("adapter fails closed and preserves permission errors", async () => {
  assert.throws(() => createSupabaseMenuRecipeAdapter({}), { code: "MENU_RPC_CLIENT_REQUIRED" });
  const noEdge = createSupabaseMenuRecipeAdapter({ rpc: async () => ({ data: null, error: null }) });
  await assert.rejects(
    noEdge.publishProductCatalogAtomically({ tenantId: "t1", version: 1, products: [], branchIds: [] }),
    { code: "MENU_EDGE_FUNCTION_CLIENT_REQUIRED" },
  );
  const denied = createSupabaseMenuRecipeAdapter({
    rpc: async () => ({ data: null, error: { message: "forbidden", code: "42501" } }),
  });
  await assert.rejects(
    denied.resolveEffectiveProductPriceReadOnly({ tenantId: "t1", branchId: "b1", actorId: "u1", productId: "p1", businessAt: "now" }),
    { code: "42501" },
  );
});

test("pricing SQL draft matches actor-scoped adapter signature", () => {
  const sql = readFileSync("docs/implementation/sql/MENU_RECIPE_WORKFLOWS_DRAFT.sql", "utf8");
  assert.ok(sql.includes("p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz"));
  assert.ok(sql.includes("pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id)"));
  assert.ok(sql.includes("revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated"));
  assert.ok(sql.includes("as " + "$$"));
});
