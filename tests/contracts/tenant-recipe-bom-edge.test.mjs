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
  new URL("../../supabase/migrations/20261203140622_pos_sale_tenant_recipe_bom_consumption.sql", import.meta.url),
  "utf8",
);
const productionFloorMigration = await readFile(
  new URL("../../supabase/migrations/20261207124419_production_floor_finished_goods_separation.sql", import.meta.url),
  "utf8",
);
const pgTap = await readFile(
  new URL("../../supabase/tests/pos_sale_tenant_recipe_bom.test.sql", import.meta.url),
  "utf8",
);
const workflow = await readFile(
  new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url),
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
  assert.match(r, /if\s*\(!isPlatformOwner\)/);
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
  assert.match(approval, /if\s*\(!isOwner\)/);
  assert.match(approval, /admin\.rpc\("approve_and_rollout_recipe_change"/);
  const enforcement = route("erp-set-tenant-recipe-bom-enforcement", "erp-retire-recipe");
  assert.match(enforcement, /if\s*\(!isOwner\)/);
  assert.match(enforcement, /admin\.rpc\("set_tenant_recipe_bom_enforcement_atomic"/);
});

test("POS consumes finished goods only; production batches consume raw materials", () => {
  assert.match(migration, /create table if not exists public\.pos_sale_recipe_snapshots/i);
  assert.match(productionFloorMigration, /create table if not exists public\.finished_goods_movements/i);
  assert.match(productionFloorMigration, /create table if not exists public\.finished_goods_reservations/i);
  assert.match(productionFloorMigration, /FINISHED_GOODS_PENDING_SALES_EXIST/);
  assert.match(productionFloorMigration, /FINISHED_GOODS_LEDGER_RECONCILIATION_REQUIRED/);
  assert.match(productionFloorMigration, /create table if not exists public\.tenant_finished_goods_policies/i);
  assert.match(productionFloorMigration, /drop trigger if exists dlice_order_recipe_stock_consumption on public\.orders/i);
  assert.match(productionFloorMigration, /production_floor_consumes_raw_materials/);
  assert.match(productionFloorMigration, /POS_LEGACY_RAW_MATERIAL_CONSUMPTION_ANCHOR_MISSING/);
  assert.match(productionFloorMigration, /pos_sales_consume_finished_goods/);
  assert.match(productionFloorMigration, /FINISHED_GOODS_INSUFFICIENT_STOCK/);
  assert.match(productionFloorMigration, /production_output/);
  assert.match(productionFloorMigration, /reconcile_finished_goods_ledger/);
  assert.match(productionFloorMigration, /set_tenant_finished_goods_tracking_atomic/);
  assert.match(productionFloorMigration, /PLATFORM_OWNER_REQUIRED/);
  assert.match(edge, /Hanya Platform Owner yang dapat melihat resep dan komposisi BOM/);
  assert.match(edge, /Hanya Platform Owner yang dapat membuat atau mengubah resep rahasia/);
  assert.match(edge, /Hanya Platform Owner yang dapat mencatat konsumsi bahan rahasia dan menyelesaikan batch produksi/);
  assert.match(edge, /erp-set-tenant-finished-goods-tracking/);
  assert.match(edge, /erp-reconcile-finished-goods/);
  assert.match(edge, /Hanya Platform Owner yang dapat mengaktifkan stok Finished Goods per tenant/);
  assert.ok(edge.includes('recipes(products(name))'), "production batch view may expose product name only");
  assert.ok(!edge.includes("production_consumptions(inventory_item_id,planned_quantity,actual_quantity,unit,inventory_items(name,sku))"), "production batch view must not expose BOM ingredient lines");
});
