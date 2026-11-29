/**
 * Supabase adapter for CRM customer-segment refresh.
 * The database RPC is the single atomic boundary; never emulate a transaction
 * with multiple PostgREST calls.
 */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
export function createSupabaseCrmSegmentationAdapter(client){
 if(!client||typeof client.rpc!=="function")fail("CRM_SEGMENT_SUPABASE_CLIENT_REQUIRED","Supabase RPC client is required");
 return Object.freeze({
  async refreshSegmentAtomically(scope){
   const {data,error}=await client.rpc("crm_refresh_customer_segment_atomic",{
    p_tenant_id:scope.tenantId,
    p_segment_id:scope.segmentId,
    p_actor_user_id:scope.actorId,
    p_idempotency_key:scope.idempotencyKey
   });
   if(error)throw error;
   if(!data||typeof data!=="object"||Array.isArray(data))fail("CRM_SEGMENT_RPC_RESPONSE_INVALID","Segment refresh RPC response is invalid");
   return {
    status:data.status,
    snapshotId:data.snapshot_id,
    tenantId:data.tenant_id,
    segmentId:data.segment_id,
    evaluatedCustomerCount:data.evaluated_customer_count,
    matchedCount:data.matched_count,
    sourceRevision:data.source_revision
   };
  }
 });
}
