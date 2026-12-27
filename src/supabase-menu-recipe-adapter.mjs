/** Server-authorized Edge adapter for D05 Menu, Recipe and Product Engineering.
 * Never call service_role-only RPCs from the browser client. The dlice-orders
 * Edge Function derives the actor from the verified JWT and uses service_role
 * only after role, tenant and branch checks.
 */
const required=(v,k)=>{if(typeof v!=="string"||!v.trim())throw Object.assign(new Error(k+" is required"),{code:"MENU_EDGE_INPUT_REQUIRED"});return v.trim();};
const clientOf=c=>{if(typeof c?.functions?.invoke!=="function")throw Object.assign(new Error("Supabase dlice-orders Edge Function client required"),{code:"MENU_EDGE_CLIENT_REQUIRED"});return c;};
const failure=(response,code)=>{const e=new Error(response?.data?.error||response?.error?.message||"Menu/Recipe Edge action failed");e.code=response?.data?.code||response?.error?.code||code;return e;};
export function createSupabaseMenuRecipeAdapter(client){
 const db=clientOf(client);
 const invoke=async(action,body={},resultKey=null,{requireOk=true}={})=>{
  const response=await db.functions.invoke("dlice-orders",{body:{action,...body}});
  if(response?.error)throw failure(response,"MENU_EDGE_REQUEST_FAILED");
  const data=response?.data;
  if(!data|| (requireOk&&data.ok!==true))throw failure(response,"MENU_EDGE_RESPONSE_INVALID");
  if(resultKey!==null){
   if(!(resultKey in data))throw Object.assign(new Error("Menu/Recipe Edge response omitted "+resultKey),{code:"MENU_EDGE_RESPONSE_INVALID"});
   return data[resultKey];
  }
  return data;
 };
 return Object.freeze({
  listTenantProductCatalog:i=>invoke("erp-list-tenant-product-catalog",{tenant_id:required(i.tenantId,"tenantId")},"mappings",{requireOk:false}),
  publishProductCatalogAtomically:async i=>{
   const tenantId=required(i.tenantId,"tenantId");
   if(!Array.isArray(i.products)||!i.products.length)throw Object.assign(new Error("products are required"),{code:"MENU_EDGE_INPUT_REQUIRED"});
   const products=i.products.map(p=>({
    product_id:required(p.productId??p.product_id,"productId"),
    sku:required(p.sku,"sku"),
    name:required(p.name,"name"),
    evidence_reference:required(p.mappingEvidence?.reference??p.evidence_reference,"mappingEvidence.reference"),
   }));
   return invoke("erp-publish-tenant-product-catalog",{
    tenant_id:tenantId,catalog_version:i.version,products,
    categories:Array.isArray(i.categories)?i.categories:[],
    branch_ids:Array.isArray(i.branchIds)?i.branchIds:[],
   },"publication");
  },
  mapTenantInventoryItemAtomically:i=>invoke("erp-map-tenant-inventory-item",{
   branch_id:required(i.branchId,"branchId"),
   inventory_item_id:required(i.inventoryItemId,"inventoryItemId"),
   evidence_reference:required(i.evidenceReference,"evidenceReference"),
  },"inventory_mapping"),
  mapTenantRecipeScopeAtomically:i=>invoke("erp-map-tenant-recipe-scope",{
   branch_id:required(i.branchId,"branchId"),
   recipe_id:required(i.recipeId,"recipeId"),
   product_id:required(i.productId,"productId"),
   evidence_reference:required(i.evidenceReference,"evidenceReference"),
  },"recipe_scope"),
  listRecipes:()=>invoke("erp-list-recipes",{},"recipes",{requireOk:false}),
  saveRecipeAtomically:i=>invoke("erp-save-recipe",{
   product_id:required(i.productId,"productId"),
   yield_quantity:i.yieldQuantity,yield_unit:required(i.yieldUnit,"yieldUnit"),
   ingredients:i.ingredients,instructions:i.instructions,
  },"recipe"),
  activateRecipeAtomically:i=>invoke("erp-activate-recipe",{recipe_id:required(i.recipeId,"recipeId")},"recipe"),
  requestRecipeChangeAtomically:i=>invoke("erp-request-recipe-change",{
   branch_id:required(i.branchId,"branchId"),recipe_id:required(i.recipeId,"recipeId"),
   reason:required(i.reason,"reason"),idempotency_key:required(i.idempotencyKey,"idempotencyKey"),
   change_set:i.changeSet,
  },"recipe_change"),
  approveAndRolloutRecipeChangeAtomically:i=>invoke("erp-approve-recipe-change",{
   tenant_id:required(i.tenantId,"tenantId"),request_id:required(i.requestId,"requestId"),
   decision:required(i.decision,"decision"),reason:required(i.reason,"reason"),
   expected_version:i.expectedVersion,
  },"rollout"),
  setTenantRecipeBomEnforcementAtomically:i=>invoke("erp-set-tenant-recipe-bom-enforcement",{
   tenant_id:required(i.tenantId,"tenantId"),enabled:i.enabled,reason:required(i.reason,"reason"),
  },"enforcement"),
  retireRecipeAtomically:i=>invoke("erp-retire-recipe",{recipe_id:required(i.recipeId,"recipeId")}),
  listInventory:i=>invoke("erp-list-inventory",{branch_id:required(i.branchId,"branchId")},null,{requireOk:false}),
  saveInventoryAtomically:i=>invoke("erp-save-inventory",{
   id:i.id,sku:required(i.sku,"sku"),name:required(i.name,"name"),unit:i.unit,
   category:i.category,min_stock:i.minStock,is_active:i.isActive,
  },"item"),
 });
}
