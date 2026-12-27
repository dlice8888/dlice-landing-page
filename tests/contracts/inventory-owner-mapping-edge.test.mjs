import test from "node:test";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");

test("tenant inventory mapping is classified as Inventory and remains Platform Owner-only", () => {
  assert.ok(edge.includes('"erp-map-tenant-inventory-item": "inventory"'));
  const start = edge.indexOf('if (action === "erp-map-tenant-inventory-item")');
  const end = edge.indexOf('if (action === "erp-request-recipe-change")', start);
  assert.ok(start >= 0 && end > start);
  const handler = edge.slice(start, end);
  assert.ok(handler.includes("if (!isOwner)"));
  assert.ok(handler.includes('admin.rpc("map_tenant_inventory_item"'));
  assert.ok(handler.includes("p_tenant_id:tenantId"));
  assert.ok(handler.includes("actor.user.id"));
  assert.ok(handler.includes("branch.tenant_id!==tenantId"));
  assert.ok(handler.includes("evidence_reference"));
});

test("tenant inventory mapping RPC exists in the canonical migration and is service-role only",()=>{
  const migration=readFileSync("supabase/migrations/20261129104916_20261129050000_menu_recipe_workflows.sql","utf8");
  const start=migration.indexOf("create or replace function public.map_tenant_inventory_item");
  const end=migration.indexOf("$map_tenant_inventory_item$;",start);
  assert.ok(start>=0&&end>start);
  const body=migration.slice(start,end);
  assert.match(body,/security invoker set search_path=''/);
  assert.match(body,/TENANT_INVENTORY_MAP_BRANCH_SCOPE_DENIED/);
  assert.match(body,/TENANT_INVENTORY_MAP_OWNER_REQUIRED/);
  assert.match(body,/tenant_memberships/);
  assert.match(body,/raw_app_meta_data->'platform_owner'='true'::jsonb/);
  assert.ok(migration.slice(end,end+500).includes("revoke all on function public.map_tenant_inventory_item"));
  assert.ok(migration.slice(end,end+500).includes("grant execute on function public.map_tenant_inventory_item")&&migration.slice(end,end+500).includes("to service_role"));
  assert.doesNotMatch(migration.slice(end,end+500),/grant execute.*authenticated/);
});
