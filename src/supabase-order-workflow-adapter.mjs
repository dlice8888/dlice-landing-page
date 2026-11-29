/** Atomic Supabase RPC adapter for D03 Order Management workflows. */
const required=(v,k)=>{if(typeof v!=="string"||!v.trim())throw Object.assign(new Error(k+" is required"),{code:"ORDER_RPC_INPUT_REQUIRED"});return v.trim();};
const clientOf=c=>{if(typeof c?.rpc!=="function")throw Object.assign(new Error("Supabase RPC client required"),{code:"ORDER_RPC_CLIENT_REQUIRED"});return c;};
const unwrap=(r,code)=>{if(r?.error){const e=new Error(r.error.message||"Order workflow RPC failed");e.code=r.error.code||code;throw e;}return r?.data??null;};
export function createSupabaseOrderWorkflowAdapter(client,options={}){
 const db=clientOf(client),send=options.sendWhatsAppNotification;
 const call=async(name,args,code)=>unwrap(await db.rpc(name,args),code);
 return Object.freeze({
  listUnifiedOrderQueueAtomically:i=>call("list_unified_order_queue",{p_tenant_id:required(i.tenantId,"tenantId"),p_actor_user_id:required(i.actorId,"actorId"),p_branch_ids:i.branchIds,p_channels:i.channels,p_cursor:i.cursor,p_limit:i.limit,p_statuses:i.statuses},"ORDER_QUEUE_RPC_FAILED"),
  quoteOrderAvailabilityAtomically:i=>call("quote_order_availability",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_service_date:i.serviceDate,p_requested_time:i.requestedTime,p_items:i.items},"ORDER_AVAILABILITY_RPC_FAILED"),
  reserveOrderBranchAtomically:i=>call("reserve_order_branch",{p_tenant_id:required(i.tenantId,"tenantId"),p_order_id:required(i.orderId,"orderId"),p_actor_user_id:required(i.actorId,"actorId"),p_postal_code:required(i.postalCode,"postalCode"),p_service_date:i.serviceDate,p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_items:i.items},"ORDER_ROUTING_RPC_FAILED"),
  releaseOrderBranchCapacityAtomically:i=>call("release_order_branch_capacity",{p_tenant_id:required(i.tenantId,"tenantId"),p_actor_user_id:required(i.actorId,"actorId"),p_order_id:required(i.orderId,"orderId"),p_reservation_id:required(i.reservationId,"reservationId"),p_reason:required(i.reason,"reason")},"ORDER_CAPACITY_RELEASE_RPC_FAILED"),
  generateBusinessOrderNumberAtomically:i=>call("generate_business_order_number",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_order_id:required(i.orderId,"orderId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey")},"ORDER_NUMBER_RPC_FAILED"),
  appendOrderTimelineEventAtomically:i=>call("append_order_timeline_event",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_order_id:required(i.orderId,"orderId"),p_source:required(i.source,"source"),p_source_event_id:required(i.sourceEventId,"sourceEventId"),p_actor_user_id:i.actorId,p_status_type:i.statusType,p_old_status:i.oldStatus,p_new_status:i.newStatus,p_reason:i.reason,p_expected_version:i.expectedVersion,p_idempotency_key:required(i.idempotencyKey,"idempotencyKey")},"ORDER_TIMELINE_APPEND_RPC_FAILED"),
  listOrderTimelineReadOnly:i=>call("list_order_timeline",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_order_id:required(i.orderId,"orderId")},"ORDER_TIMELINE_LIST_RPC_FAILED"),
  loadCustomerOrderHistoryByToken:i=>call("get_customer_order_history_by_token",{p_tracking_token:required(i.trackingToken,"trackingToken")},"ORDER_CUSTOMER_HISTORY_RPC_FAILED"),
  cancelOrderWithCompensationsAtomically:i=>call("cancel_order_with_compensations",{
   p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),
   p_order_id:required(i.orderId,"orderId"),p_actor_user_id:required(i.actorId,"actorId"),
   p_tracking_token:null,p_reason:required(i.reason,"reason"),
   p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_expected_version:i.expectedVersion
  },"ORDER_CANCEL_RPC_FAILED"),
  transitionOrderStateAtomically:i=>call("pos_transition_order_state_atomic",{
   p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),
   p_actor_user_id:required(i.actorId,"actorId"),p_order_id:required(i.orderId,"orderId"),
   p_domain:i.domain,p_next_status:i.nextStatus,p_expected_version:i.expectedVersion,
   p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),
   p_payment_evidence_type:i.paymentEvidenceType,
   p_handover_acknowledgement:i.handoverAcknowledgement,p_reason:i.reason
  },"ORDER_STATE_RPC_FAILED"),
  claimNotificationOutboxAtomically:i=>call("claim_order_notification_outbox",{p_worker_id:required(i.workerId,"workerId"),p_lease_seconds:i.leaseSeconds},"ORDER_NOTIFICATION_CLAIM_RPC_FAILED"),
  completeNotificationAttemptAtomically:i=>call("complete_order_notification_attempt",{p_event_id:required(i.eventId,"eventId"),p_worker_id:required(i.workerId,"workerId"),p_status:i.status,p_reason:i.reason,p_provider_message_id:i.providerMessageId},"ORDER_NOTIFICATION_COMPLETE_RPC_FAILED"),
  recordNotificationFailureAtomically:i=>call("record_order_notification_failure",{p_event_id:required(i.eventId,"eventId"),p_worker_id:required(i.workerId,"workerId"),p_error_code:i.errorCode,p_retryable:i.retryable},"ORDER_NOTIFICATION_FAILURE_RPC_FAILED"),
  sendWhatsAppNotification:async i=>{if(typeof send!=="function")throw Object.assign(new Error("WhatsApp provider is not configured"),{code:"ORDER_NOTIFICATION_PROVIDER_REQUIRED"});return send(i);},
 });
}
