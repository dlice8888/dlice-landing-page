import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";

const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const adapter=await readFile(new URL("../../src/supabase-menu-recipe-adapter.mjs",import.meta.url),"utf8");
const catalog=await readFile(new URL("../../src/product-catalog-admin.mjs",import.meta.url),"utf8");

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
});

test("catalog adapter calls the same atomic owner publication RPC",()=>{
 assert.match(adapter,/functions\.invoke\("dlice-orders"/);\n assert.match(adapter,/erp-publish-product-catalog/);\n assert.doesNotMatch(adapter,/call\("publish_product_catalog"/);
 assert.match(catalog,/owner_approved_explicit/);
 assert.match(catalog,/publishProductCatalogAtomically/);
});
