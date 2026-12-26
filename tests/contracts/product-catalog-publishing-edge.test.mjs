import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";

const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const adapter=await readFile(new URL("../../src/supabase-menu-recipe-adapter.mjs",import.meta.url),"utf8");
const catalog=await readFile(new URL("../../src/product-catalog-admin.mjs",import.meta.url),"utf8");
const erp=await readFile(new URL("../../erp.html",import.meta.url),"utf8");
const migration=await readFile(new URL("../../supabase/migrations/20261129170000_catalog_publication_active_product_guard.sql",import.meta.url),"utf8");

test("tenant catalog publication is exposed only through a verified Owner session",()=>{
 const start=edge.indexOf('if (action === "erp-publish-product-catalog")');
 const end=edge.indexOf("const isPlatformOwner =",start);
 assert.ok(start>=0&&end>start);
 const block=edge.slice(start,end);
 assert.match(edge.slice(0,start),/const actor = await getAdmin\(req\)/);
 assert.match(block,/membership\?\.role !== "tenant_owner"/);
 assert.match(block,/p_actor_user_id: actor\.user\.id/);
 assert.doesNotMatch(block,/body\.actor_user_id/);
 assert.match(block,/admin\.rpc\("publish_product_catalog"/);
 assert.match(block,/owner_approved_explicit/);
 assert.match(block,/catalog-publish/);
});

test("catalog publication validates tenant, products, evidence, and verifies the RPC result",()=>{
 const start=edge.indexOf('if (action === "erp-publish-product-catalog")');
 const end=edge.indexOf("const isPlatformOwner =",start);
 const block=edge.slice(start,end);
 assert.match(block,/tenant_id/);
 assert.match(block,/catalog_version/);
 assert.match(block,/mappingEvidence/);
 assert.match(block,/mappedProductIds/);
 assert.match(block,/publishedBranches/);
 assert.match(block,/exceptions/);
 assert.match(block,/from\("products"\)/);
 assert.match(block,/activeProductsError/);
 assert.match(block,/!product\.is_active/);
});

test("catalog adapter calls the same atomic owner publication RPC",()=>{
 assert.match(adapter,/functions\.invoke\("dlice-orders"/);
 assert.match(adapter,/erp-publish-product-catalog/);
 assert.doesNotMatch(adapter,/call\("publish_product_catalog"/);
 assert.match(catalog,/owner_approved_explicit/);
 assert.match(catalog,/publishProductCatalogAtomically/);
});

test("catalog candidate discovery is tenant-owner scoped and read-only",()=>{
 const start=edge.indexOf('if (action === "erp-list-tenant-catalog-candidates")');
 const end=edge.indexOf("// Owner-only tenant catalog publication",start);
 assert.ok(start>=0&&end>start);
 const block=edge.slice(start,end);
 assert.match(block,/membership\?\.role !== "tenant_owner"/);
 assert.match(block,/is_active", true/);
 assert.match(block,/tenant_product_catalog/);
 assert.match(block,/catalog_version/);
 assert.doesNotMatch(block,/\.insert\(|\.update\(|\.upsert\(/);
});

test("ERP exposes catalog approval only to Platform Owner and publishes for selected branch",()=>{
 assert.match(erp,/id="catalogApprovalPanel"/);
 assert.match(erp,/if\(!isOwner\(\)\)\{panel\.classList\.add\('hidden'\)/);
 assert.match(erp,/call\('erp-list-tenant-catalog-candidates'/);
 assert.match(erp,/call\('erp-publish-product-catalog'/);
 assert.match(erp,/branch_ids:\[branch\.id\]/);
 assert.match(erp,/mappingEvidence:\{source:'owner_approved_explicit',reference:evidence\}/);
 assert.match(erp,/Online ordering tidak diaktifkan/);
});

test("atomic catalog publication rejects inactive global products and preserves service-role-only ACL",()=>{
 assert.match(migration,/not v_product\.is_active/);
 assert.match(migration,/revoke all on function public\.publish_product_catalog/);
 assert.match(migration,/grant execute on function public\.publish_product_catalog[\s\S]*to service_role/);
 assert.doesNotMatch(migration,/grant execute on function public\.publish_product_catalog[\s\S]*to authenticated/);
});
