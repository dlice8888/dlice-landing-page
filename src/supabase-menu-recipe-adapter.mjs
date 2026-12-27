/** Atomic Supabase RPC adapter for D05 Menu, Recipe and Product Engineering. */
const required=(v,k)=>{if(typeof v!=="string"||!v.trim())throw Object.assign(new Error(k+" is required"),{code:"MENU_RPC_INPUT_REQUIRED"});return v.trim();};
const clientOf=c=>{if(typeof c?.rpc!=="function")throw Object.assign(new Error("Supabase RPC client required"),{code:"MENU_RPC_CLIENT_REQUIRED"});return c;};
const unwrap=(r,code)=>{if(r?.error){const e=new Error(r.error.message||"Menu/Recipe RPC failed");e.code=r.error.code||code;throw e;}return r?.data??null;};
export function createSupabaseMenuRecipeAdapter(client){
 const db=clientOf(client),call=async(name,args,code)=>unwrap(await db.rpc(name,args),code);
 const invoke=async(action,body,code)=>{
  if(typeof db.functions?.invoke!=="function")throw Object.assign(new Error("Authenticated dlice-orders Edge Function client required"),{code:"MENU_EDGE_FUNCTION_CLIENT_REQUIRED"});
  const response=await db.functions.invoke("dlice-orders",{body:{action,...body}});
  if(response?.error){const e=new Error(response.error.message||"Menu/Recipe Edge Function failed");e.code=response.error.code||code;throw e;}
  if(!response?.data?.ok)throw Object.assign(new Error("Menu/Recipe Owner action returned an incomplete result"),{code});
  return response.data;
 };
 return Object.freeze({
  mapTenantInventoryItemAtomically:async i=>{
   const result=await invoke("erp-map-tenant-inventory-item",{tenant_id:required(i.tenantId,"tenantId"),branch_id:required(i.branchId,"branchId"),inventory_item_id:required(i.inventoryItemId,"inventoryItemId"),evidence_reference:required(i.evidenceReference,"evidenceReference")},"TENANT_INVENTORY_MAP_EDGE_FAILED");
   return result.inventory_mapping;
  },
  mapTenantRecipeScopeAtomically:async i=>{
   const result=await invoke("erp-map-tenant-recipe-scope",{branch_id:required(i.branchId,"branchId"),recipe_id:required(i.recipeId,"recipeId"),product_id:required(i.productId,"productId"),evidence_reference:required(i.evidenceReference,"evidenceReference")},"TENANT_RECIPE_SCOPE_EDGE_FAILED");
   return result.recipe_scope;
  },
  publishProductCatalogAtomically:async i=>{
   const result=await invoke("erp-publish-tenant-product-catalog",{tenant_id:required(i.tenantId,"tenantId"),catalog_version:i.version,products:i.products,categories:i.categories??[],branch_ids:i.branchIds??[]},"CATALOG_PUBLISH_EDGE_FAILED");
   return result.catalog;
  },
  setBranchProductAvailabilityAtomically:i=>call("set_branch_product_availability",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_product_id:required(i.productId,"productId"),p_available:i.available,p_starts_at:i.startsAt,p_ends_at:i.endsAt,p_reason:required(i.reason,"reason"),p_expected_version:i.expectedVersion},"BRANCH_AVAILABILITY_RPC_FAILED"),
  resolveEffectiveProductPriceReadOnly:i=>call("resolve_effective_product_price",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_product_id:required(i.productId,"productId"),p_business_at:required(i.businessAt,"businessAt")},"PRICING_RESOLUTION_RPC_FAILED"),
  requestProductPriceChangeAtomically:i=>call("request_product_price_change",{p_tenant_id:required(i.tenantId,"tenantId"),p_actor_user_id:required(i.actorId,"actorId"),p_scope:i.scope,p_branch_id:i.branchId,p_region_id:i.regionId,p_product_id:required(i.productId,"productId"),p_price_idr:i.priceIdr,p_effective_from:i.effectiveFrom,p_reason:i.reason,p_idempotency_key:i.idempotencyKey},"PRICING_CHANGE_RPC_FAILED"),
  saveRecipeBomAtomically:i=>call("save_recipe_bom",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_recipe_id:required(i.recipeId,"recipeId"),p_version:i.version,p_lines:i.lines,p_expected_version:i.expectedVersion},"RECIPE_BOM_RPC_FAILED"),
  activateRecipeVersionAtomically:i=>call("activate_recipe_version",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_recipe_id:required(i.recipeId,"recipeId"),p_version:i.version,p_effective_from:i.effectiveFrom,p_expected_active_version:i.expectedActiveVersion,p_approval_id:i.approvalId},"RECIPE_VERSION_RPC_FAILED"),
  quoteMenuStockAvailabilityAtomically:i=>call("quote_menu_stock_availability",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_service_date:i.serviceDate,p_items:i.items,p_idempotency_key:i.idempotencyKey},"MENU_STOCK_AVAILABILITY_RPC_FAILED"),
  requestRecipeChangeAtomically:i=>call("request_recipe_change",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_recipe_id:required(i.recipeId,"recipeId"),p_change_set:i.changeSet,p_reason:i.reason,p_idempotency_key:i.idempotencyKey},"RECIPE_CHANGE_REQUEST_RPC_FAILED"),
  approveAndRolloutRecipeChangeAtomically:i=>call("approve_and_rollout_recipe_change",{p_tenant_id:required(i.tenantId,"tenantId"),p_actor_user_id:required(i.actorId,"actorId"),p_request_id:required(i.requestId,"requestId"),p_decision:i.decision,p_reason:i.reason,p_expected_version:i.expectedVersion},"RECIPE_CHANGE_ROLLOUT_RPC_FAILED"),
 });
}
