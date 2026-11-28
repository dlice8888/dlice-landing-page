/** D05-F01: tenant-scoped catalog master and branch publication. */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const req=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("CATALOG_INPUT_REQUIRED",k);return v.trim();};
const fn=(d,k)=>{if(typeof d?.[k]!=="function")fail("CATALOG_ADAPTER_REQUIRED",k);return d[k];};
export async function publishProductCatalog(input,deps){
 const payload={tenantId:req(input?.tenantId,"tenantId"),actorId:req(input?.actorId,"actorId"),version:input.version,
  products:input.products,categories:input.categories??[],branchIds:input.branchIds??[]};
 if(!Number.isSafeInteger(payload.version)||payload.version<1||!Array.isArray(payload.products)||!payload.products.length||
  !Array.isArray(payload.categories)||!Array.isArray(payload.branchIds))
  fail("CATALOG_PAYLOAD_INVALID","Catalog version, products, categories and branch IDs are required");
 const productIds=new Set(),skus=new Set();
 for(const p of payload.products){
  const productId=req(p.productId,"productId"),sku=req(p.sku,"sku"),name=req(p.name,"product name");
  if(productIds.has(productId))fail("CATALOG_DUPLICATE_PRODUCT","Product IDs must be unique in the catalog batch");
  if(skus.has(sku))fail("CATALOG_DUPLICATE_SKU","SKU must be unique in the catalog batch");
  productIds.add(productId);skus.add(sku);
  if(!p.mappingEvidence||p.mappingEvidence.source!=="owner_approved_explicit"||
   typeof p.mappingEvidence.reference!=="string"||!p.mappingEvidence.reference.trim())
   fail("CATALOG_MAPPING_EVIDENCE_REQUIRED","Each global product requires explicit tenant-owner mapping evidence");
  if(p.mappingEvidence.reference.trim().length>240)
   fail("CATALOG_MAPPING_EVIDENCE_INVALID","Mapping evidence reference is too long");
 }
 const branchSet=new Set();
 for(const branchId of payload.branchIds){const id=req(branchId,"branchId");if(branchSet.has(id))fail("CATALOG_DUPLICATE_BRANCH","Branch IDs must be unique");branchSet.add(id);}
 const result=await fn(deps,"publishProductCatalogAtomically")(payload);
 if(!result?.catalogVersion||result.catalogVersion!==payload.version||result.tenantId!==payload.tenantId||
  !Array.isArray(result.publishedBranches)||!Array.isArray(result.exceptions)||
  !Array.isArray(result.mappedProductIds)||payload.products.some(p=>!result.mappedProductIds.includes(p.productId)))
  fail("CATALOG_PUBLISH_FAILED","Catalog mapping and rollout result is incomplete");
 return Object.freeze(result);
}
