import test from "node:test";import assert from "node:assert/strict";import {readFileSync} from "node:fs";import {publishProductCatalog} from "../../src/product-catalog-admin.mjs";
const product={productId:"p1",sku:"KOPI-01",name:"Kopi",mappingEvidence:{source:"owner_approved_explicit",reference:"catalog-approval-001"}};
const input={tenantId:"t1",actorId:"u1",version:2,products:[product],categories:[],branchIds:["b1"]};
const published=x=>({tenantId:x.tenantId,catalogVersion:x.version,publishedBranches:x.branchIds,exceptions:[],mappedProductIds:x.products.map(p=>p.productId)});
test("publishes only explicitly mapped products and returns mapping evidence IDs",async()=>{const r=await publishProductCatalog(input,{publishProductCatalogAtomically:async x=>published(x)});assert.equal(r.catalogVersion,2);assert.deepEqual(r.mappedProductIds,["p1"]);});
test("rejects duplicate SKU, duplicate product and duplicate branch IDs",async()=>{
 await assert.rejects(publishProductCatalog({...input,products:[product,{...product,productId:"p2",name:"Another"}]},{}),{code:"CATALOG_DUPLICATE_SKU"});
 await assert.rejects(publishProductCatalog({...input,products:[product,{...product,sku:"KOPI-02"}]},{}),{code:"CATALOG_DUPLICATE_PRODUCT"});
 await assert.rejects(publishProductCatalog({...input,branchIds:["b1","b1"]},{}),{code:"CATALOG_DUPLICATE_BRANCH"});
});
test("rejects catalog mapping inferred from sales or missing approval evidence",async()=>{
 await assert.rejects(publishProductCatalog({...input,products:[{...product,mappingEvidence:{source:"historical_sales",reference:"orders"}}]},{}),{code:"CATALOG_MAPPING_EVIDENCE_REQUIRED"});
 await assert.rejects(publishProductCatalog({...input,products:[{...product,mappingEvidence:null}]},{}),{code:"CATALOG_MAPPING_EVIDENCE_REQUIRED"});
});
test("rejects incomplete mapping and rollout results",async()=>{
 await assert.rejects(publishProductCatalog(input,{publishProductCatalogAtomically:async()=>({})}),{code:"CATALOG_PUBLISH_FAILED"});
 await assert.rejects(publishProductCatalog(input,{publishProductCatalogAtomically:async x=>({...published(x),mappedProductIds:[]})}),{code:"CATALOG_PUBLISH_FAILED"});
});

test("catalog SQL draft requires explicit owner-approved mapping and records immutable evidence",()=>{
 const sql=readFileSync("docs/implementation/sql/MENU_RECIPE_WORKFLOWS_DRAFT.sql","utf8");
 assert.match(sql,/mapping_source text not null check\(mapping_source='owner_approved_explicit'\)/);
 assert.match(sql,/CATALOG_TENANT_OWNER_REQUIRED/);
 assert.match(sql,/CATALOG_MAPPING_EVIDENCE_REQUIRED/);
 assert.match(sql,/CATALOG_GLOBAL_PRODUCT_MISMATCH/);
 assert.match(sql,/existing_branch_product_capacity/);
 assert.match(sql,/pending_approval/);
 assert.match(sql,/from public\.branch_product_capacity c\s+join public\.branches b on b\.id=c\.branch_id/i);
 assert.doesNotMatch(sql,/from public\.order_items|from public\.pos_sale_items/i);
 assert.match(sql,/tenant_product_catalog_mapping_events/);
 assert.match(sql,/revoke update,delete on public\.tenant_product_catalog_mapping_events from service_role/i);
 assert.match(sql,/foreign key\s*\(tenant_id,parent_id\) references public\.tenant_product_categories\(tenant_id,id\)/i);
 assert.match(sql,/revoke all on function public\.publish_product_catalog\(uuid,uuid,integer,jsonb,jsonb,uuid\[\]\) from public,anon,authenticated/i);
 assert.match(sql,/grant execute on function public\.publish_product_catalog\(uuid,uuid,integer,jsonb,jsonb,uuid\[\]\) to service_role/i);
 assert.match(sql,/rollback;/i);
});
