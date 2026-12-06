/**
 * One service-side RPC owns the PO lock, policy re-evaluation, version transition,
 * approval ledger, audit and PO issue/cancel side effects.
 */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
export function createSupabasePurchaseOrderAdapter(client){
 if(!client||typeof client.rpc!=="function")fail("PROCUREMENT_PO_SUPABASE_CLIENT_REQUIRED","Supabase RPC client is required");
 return Object.freeze({
  async transitionPurchaseOrderAtomically(scope){
   const {data,error}=await client.rpc("procurement_transition_purchase_order_atomic",{
    p_tenant_id:scope.tenantId,p_branch_id:scope.branchId,p_purchase_order_id:scope.purchaseOrderId,
    p_actor_user_id:scope.actorId,p_action:scope.action,p_decision:scope.decision,
    p_reason:scope.reason,p_expected_version:scope.expectedVersion,p_idempotency_key:scope.idempotencyKey
   });
   if(error)throw error;
   if(!data||typeof data!=="object"||Array.isArray(data))fail("PROCUREMENT_PO_RPC_RESPONSE_INVALID","PO transition RPC response is invalid");
   return {tenantId:data.tenant_id,branchId:data.branch_id,purchaseOrderId:data.purchase_order_id,
    status:data.status,version:data.version,transitionId:data.transition_id,auditEventId:data.audit_event_id,
    approvalCount:data.approval_count,requiredApprovals:data.required_approvals,
    policySnapshotVersion:data.policy_snapshot_version,poNumber:data.po_number,issuedAt:data.issued_at};
  }
 });
}
