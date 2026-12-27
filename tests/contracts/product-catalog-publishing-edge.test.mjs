import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const erp = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const migration = await readFile(new URL("../../supabase/migrations/20261129170000_catalog_publication_active_product_guard.sql", import.meta.url), "utf8");
const denyMigration = await readFile(new URL("../../supabase/migrations/20261221163550_explicit_deny_client_rls_for_service_only_tables.sql", import.meta.url), "utf8");
const tenantPermissions = await readFile(new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url), "utf8");

test("tenant catalog publication is restricted to the server-authorized Platform Owner action", () => {
  const start = edge.indexOf('if (action === "erp-publish-tenant-product-catalog")');
  const end = edge.indexOf('if (action === "erp-map-tenant-recipe-scope")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /if\s*\(!isPlatformOwner\)/);
  assert.match(block, /p_actor_user_id:actor\.user\.id/);
  assert.doesNotMatch(block, /body\.actor_user_id/);
  assert.match(block, /admin\.rpc\("publish_product_catalog"/);
  assert.match(block, /owner_approved_explicit/);
  assert.match(block, /tenantId/);
  assert.match(block, /branchIds/);
});

test("catalog publication rejects inactive, QA and cross-tenant branches before the atomic RPC", () => {
  const start = edge.indexOf('if (action === "erp-publish-tenant-product-catalog")');
  const end = edge.indexOf('if (action === "erp-map-tenant-recipe-scope")', start);
  const block = edge.slice(start, end);
  assert.match(block, /from\("products"\)/);
  assert.match(block, /p\.is_active!==true/);
  assert.match(block, /publishableBranches\.some/);
  assert.match(block, /b\.tenant_id!==tenantId/);
  assert.match(block, /b\.status!=="active"/);
  assert.match(block, /b\.accepts_online_orders!==true/);
  assert.ok(block.indexOf("publishableProducts.some") < block.indexOf('admin.rpc("publish_product_catalog"'));
  assert.ok(block.indexOf("publishableBranches.some") < block.indexOf('admin.rpc("publish_product_catalog"'));
});

test("atomic catalog RPC is service-role-only, invoker-secured and rejects inactive products", () => {
  assert.match(migration, /language plpgsql security invoker/);
  assert.match(migration, /coalesce\(auth\.jwt\(\)->>'role',''\)<>'service_role'/);
  assert.match(migration, /not v_product\.is_active/);
  assert.match(migration, /revoke all on function public\.publish_product_catalog[\s\S]*from public,anon,authenticated/);
  assert.match(migration, /grant execute on function public\.publish_product_catalog[\s\S]*to service_role/);
  assert.doesNotMatch(migration, /grant execute on function public\.publish_product_catalog[\s\S]*to authenticated/);
});

test("global products table is inaccessible directly to browser roles", () => {
  assert.match(migration, /alter table public\.products enable row level security/i);
  assert.match(migration, /revoke all on table public\.products from public, anon, authenticated/i);
  assert.match(migration, /revoke all privileges \(%s\) on table public\.products from public, anon, authenticated/i);
  assert.match(denyMigration, /products_deny_client_roles[\s\S]*as restrictive[\s\S]*for all[\s\S]*to anon, authenticated[\s\S]*using \(false\)[\s\S]*with check \(false\)/i);
});

test("tenant inventory mapping is Platform Owner-only and derives actor from the authenticated session", () => {
  const start = edge.indexOf('if (action === "erp-map-tenant-inventory-item")');
  const end = edge.indexOf('if (action === "erp-request-recipe-change")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /if\s*\(!isOwner\)/);
  assert.match(block, /branch\.tenant_id!==tenantId/);
  assert.match(block, /p_tenant_id:tenantId/);
  assert.match(block, /p_actor_user_id:actor\.user\.id/);
  assert.match(block, /admin\.rpc\("map_tenant_inventory_item"/);
  assert.doesNotMatch(block, /body\.actor_user_id/);
  assert.doesNotMatch(tenantPermissions, /"erp-map-tenant-inventory-item"/);
});

test("ERP remains preview-only and does not invoke live catalog publication", () => {
  assert.match(erp, /ERP_PREVIEW_ONLY\s*=\s*true/);
  assert.match(erp, /DATA SINTETIS/);
  assert.match(erp, /Pratinjau saja/);
  assert.match(erp, /Preview UI\/UX saja/);
  assert.doesNotMatch(erp, /catalogApprovalPanel/);
  assert.match(erp, /async function call\(action,extra=\{\}\)\{if\(ERP_PREVIEW_ONLY\)throw new Error\('Mode pratinjau: API dan transaksi dinonaktifkan\.'/);
});
