import test from "node:test";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

test("tenant inventory mapping action is permission-classified and Owner-only", () => {
  assert.ok(edge.includes('"erp-map-tenant-inventory-item": "production"'));
  const actionAt = edge.indexOf('if (action === "erp-map-tenant-inventory-item")');
  assert.ok(actionAt >= 0);
  const action = edge.slice(actionAt, edge.indexOf('if (action === "erp-map-tenant-recipe-scope")', actionAt));
  assert.ok(action.includes("if (!isOwner)"));
  assert.ok(action.includes('admin.rpc("map_tenant_inventory_item"'));
  assert.ok(action.includes("actor.user.id"));
  assert.ok(action.includes("branch.tenant_id"));
  assert.ok(action.includes("evidence_reference"));
});

test("existing catalog publication and recipe mapping remain Owner-gated", () => {
  const publishAt = edge.indexOf('if (action === "erp-publish-tenant-product-catalog")');
  const recipeAt = edge.indexOf('if (action === "erp-map-tenant-recipe-scope")');
  assert.ok(publishAt >= 0 && recipeAt > publishAt);
  const publish = edge.slice(publishAt, recipeAt);
  assert.ok(publish.includes("if (!isPlatformOwner)"));
  const recipeEnd = edge.indexOf('if (action === "erp-request-recipe-change")', recipeAt);
  const recipe = edge.slice(recipeAt, recipeEnd);
  assert.ok(recipe.includes("if (!isOwner)"));
  assert.ok(recipe.includes('admin.rpc("map_tenant_recipe_scope"'));
});
