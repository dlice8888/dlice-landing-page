/** Owner-authorized Supabase Edge adapter for tenant inventory catalog mapping. */
const required=(value,name)=>{
 if(typeof value!=="string"||!value.trim())throw Object.assign(new Error(name+" is required"),{code:"INVENTORY_MAP_INPUT_REQUIRED"});
 return value.trim();
};
const clientOf=client=>{
 if(typeof client?.functions?.invoke!=="function")throw Object.assign(new Error("Authenticated dlice-orders Edge Function client required"),{code:"INVENTORY_EDGE_CLIENT_REQUIRED"});
 return client;
};
export function createSupabaseInventoryCatalogAdapter(client){
 const db=clientOf(client);
 return Object.freeze({
  mapTenantInventoryItemAtomically:async input=>{
   const response=await db.functions.invoke("dlice-orders",{body:{
    action:"erp-map-tenant-inventory-item",
    tenant_id:required(input.tenantId,"tenantId"),
    branch_id:required(input.branchId,"branchId"),
    inventory_item_id:required(input.inventoryItemId,"inventoryItemId"),
    evidence_reference:required(input.evidenceReference,"evidenceReference"),
   }});
   if(response?.error){const error=new Error(response.error.message||"Tenant inventory mapping failed");error.code=response.error.code||"TENANT_INVENTORY_MAP_EDGE_FAILED";throw error;}
   if(!response?.data?.ok||!response?.data?.inventory_mapping)throw Object.assign(new Error("Tenant inventory mapping result is incomplete"),{code:"TENANT_INVENTORY_MAP_EDGE_FAILED"});
   return response.data.inventory_mapping;
  },
 });
}
