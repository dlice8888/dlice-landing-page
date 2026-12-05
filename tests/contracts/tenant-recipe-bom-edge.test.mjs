import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);
const tenantPermissions = await readFile(
  new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url),
  "utf8",
);
const acceptance = tenantPermissions.match(/const TENANT_SCOPED_ACCEPTANCE_ACTIONS = new Set\(\[([\s\S]*?)\]\);/)?.[1] ?? "";
const migration = await readFile(
  new URL("../../supabase/migrations/20261203130000_pos_sale_tenant_recipe_bom_consumption.sql", import.meta.url),
  "utf8",
);
const pgTap = await readFile(
  new URL("../../supabase/tests/pos_sale_tenant_recipe_bom.test.sql", import.meta.url),
  "utf8",
);
const workflow = await readFile(
  new URL("../../.github/workflows/disposable-migration-replay.yml", import.meta.url),
  "utf8",
);
const bomScript = await readFile(
  new URL("../../scripts/qa/pos-tenant-bom-consumption.sh", import.meta.url),
  "utf8",
);

const route = (name, nextName) => {
  const start = edge.indexOf(`if (action === "${name}")`);
  const end = nextName ? edge.indexOf(`if (action === "${nextName}")`, start) : edge.length;
  assert.ok(start >= 0 && end > start, `route ${name} must exist`);
  return edge.slice(start, end);
};

test("tenant catalog and recipe lifecycle actions remain blocked until individually certified", () => {
  assert.ok(edge.includes("shouldBlockTenantSensitiveAction(action, isPlatformOwner)"));
  assert.match(tenantPermissions, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
  for (const name of [
    "erp-publish-tenant-product-catalog",
    "erp-map-tenant-recipe-scope",
    "erp-request-recipe-change",
    "erp-approve-recipe-change",
    "erp-set-tenant-recipe-bom-enforcement",
  ]) {
    assert.ok(edge.includes('"' + name + '"'), "missing route: " + name);
    assert.doesNotMatch(acceptance, new RegExp('"' + name + '"'));
  }
});

test("tenant product catalog publication requires Platform Owner and calls the atomic publisher", () => {
  const r = route("erp-publish-tenant-product-catalog", "erp-map-tenant-recipe-scope");
  assert.match(r, /if\s*\(!isOwner\)/);
  assert.match(r, /source:"owner_approved_explicit"/);
  assert.match(r, /admin\.rpc\("publish_product_catalog"/);
  assert.match(r, /p_branch_ids:branchIds/);
});

test("tenant recipe scope mapping is Owner-only and uses the audited database function", () => {
  const r = route("erp-map-tenant-recipe-scope", "erp-request-recipe-change");
  assert.match(r, /if\s*\(!isOwner\)/);
  assert.match(r, /admin\.rpc\("map_tenant_recipe_scope"/);
  assert.match(r, /p_evidence_reference:evidence/);
});

test("recipe change request and approval preserve branch scope and separation of duties", () => {
  const request = route("erp-request-recipe-change", "erp-approve-recipe-change");
  const approval = route("erp-approve-recipe-change", "erp-set-tenant-recipe-bom-enforcement");
  assert.match(request, /branchAccess\(branchId\)/);
  assert.match(request, /admin\.rpc\("request_recipe_change"/);
  assert.match(approval, /hasHQPermissionForTenant\("production",tenantId\)/);
  assert.match(approval, /admin\.rpc\("approve_and_rollout_recipe_change"/);
  const enforcement = route("erp-set-tenant-recipe-bom-enforcement", "erp-retire-recipe");
  assert.match(enforcement, /if\s*\(!isOwner\)/);
  assert.match(enforcement, /admin\.rpc\("set_tenant_recipe_bom_enforcement_atomic"/);
});

test("POS sale gates legacy stock consumption and snapshots tenant BOM consumption", () => {
  assert.match(migration, /create table if not exists public\.pos_sale_recipe_snapshots/i);
  assert.match(migration, /create trigger pos_sale_recipe_snapshots_immutable/i);
  assert.match(migration, /consume_pos_sale_recipe_bom_atomic/);
  assert.match(migration, /set_tenant_recipe_bom_enforcement_atomic/);
  assert.match(migration, /tenant_recipe_bom_enabled/);
  assert.match(migration, /tenant_recipe_bom_setup_incomplete/);
  assert.match(migration, /tenant_recipe_scopes/);
  assert.match(migration, /tenant_product_catalog/);
  assert.match(migration, /recipe_bom_versions/);
  assert.match(migration, /tenant_inventory_catalog/);
  assert.match(migration, /insert into public\.stock_movements/);
  assert.match(pgTap, /legacy recipe consumption is retained only while tenant BOM enforcement is disabled/);
  assert.match(workflow, /scripts\/qa\/pos-tenant-bom-consumption\.sh/);
  assert.match(bomScript, /set_tenant_recipe_bom_enforcement_atomic/);
  assert.match(bomScript, /consume_pos_sale_recipe_bom_atomic/);
  assert.match(bomScript, /replayed": false/);
  assert.match(bomScript, /replayed": true/);
  assert.match(bomScript, /flour_on_hand/);
  assert.match(bomScript, /sugar_on_hand/);
  assert.match(bomScript, /kds_scope_valid/);
});
