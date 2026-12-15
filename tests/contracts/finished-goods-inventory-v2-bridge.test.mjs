import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261215155336_finished_goods_inventory_v2_bridge.sql", "utf8");
const edge = readFileSync("supabase/functions/inventory-operations/index.ts", "utf8");

test("FG-to-inventory mapping is explicit, tenant scoped, bin scoped and unit-identical", () => {
  assert.match(migration, /unique\(tenant_id,branch_id,product_id\)/i);
  assert.match(migration, /inventory_items i[\s\S]*?i\.unit=btrim\(p_base_unit\)/i);
  assert.match(migration, /warehouse_bins b[\s\S]*?b\.warehouse_id=p_warehouse_id/i);
  assert.match(migration, /FG_INVENTORY_MAPPING_SCOPE_OR_UNIT_NO_LONGER_VALID/i);
});

test("mapping request requires branch permission and independent approval", () => {
  assert.match(migration, /pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/i);
  assert.match(migration, /FG_INVENTORY_PERMISSION_REQUIRED/i);
  assert.match(migration, /p_actor_user_id=v_req\.requested_by/i);
  assert.match(migration, /FG_INVENTORY_MAPPING_APPROVAL_SOD_OR_SCOPE_DENIED/i);
});

test("source Finished Goods movements are enqueued once", () => {
  assert.match(migration, /after insert on public\.finished_goods_movements/i);
  assert.match(migration, /new\.movement_type not in \('production_output','sale'\)/i);
  assert.match(migration, /unique\(movement_id\)/i);
});

test("inventory bridge uses the immutable ledger RPC and stable idempotency", () => {
  assert.match(migration, /public\.inventory_post_stock_ledger\(/i);
  assert.match(migration, /'finished-goods:'\|\|v_move\.id::text/i);
  assert.match(migration, /'production_output' then v_qty:=v_move\.quantity/i);
  assert.match(migration, /'sale' then v_qty:=-v_move\.quantity/i);
});

test("missing mappings are blocked rather than silently inventing stock", () => {
  assert.match(migration, /MAPPING_REQUIRED/i);
  assert.match(migration, /status='blocked'/i);
  assert.doesNotMatch(migration, /insert into public\.inventory_stock_ledger/i);
});

test("mapping and outbox tables are service read-only and RPC controlled", () => {
  assert.match(migration, /from public,anon,authenticated,service_role/i);
  assert.match(migration, /grant select on public\.finished_goods_inventory_mappings/i);
  assert.match(migration, /grant execute on function public\.finished_goods_inventory_mapping_review/i);
});

test("Edge actions are authenticated and scoped through the shared branch authorization", () => {
  for (const action of ["request-fg-inventory-mapping","review-fg-inventory-mapping","sync-fg-inventory-movement","list-fg-inventory-outbox"]) {
    assert.ok(edge.includes(`action === "${action}"`), `missing action ${action}`);
  }
  assert.match(edge, /finished_goods_inventory_post_movement/);
  assert.match(edge, /request\.branch_id !== branchId/);
  assert.match(edge, /outbox\.branch_id !== branchId/);
});
