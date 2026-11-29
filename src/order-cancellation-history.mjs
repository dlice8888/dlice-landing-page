/** D03-F09: token-scoped cancellation requests and staff-approved atomic compensation. */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const req=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("ORDER_HISTORY_INPUT_REQUIRED",k);return v.trim();};
const fn=(d,k)=>{if(typeof d?.[k]!=="function")fail("ORDER_HISTORY_ADAPTER_REQUIRED",k);return d[k];};
export async function getCustomerOrderHistory(input,deps){
 const trackingToken=req(input?.trackingToken,"trackingToken");
 const result=await fn(deps,"loadCustomerOrderHistoryByToken")({trackingToken});
 if(!result||!Array.isArray(result.orders)||result.orders.some(x=>x.customerScopeVerified!==true))fail("ORDER_HISTORY_CUSTOMER_SCOPE_DENIED","Customer history token did not resolve to owned orders");
 return Object.freeze(result);
}
export async function requestOrderCancellation(input,deps){
 const action=input?.action??(input?.trackingToken?"request":"approve");
 if(!["request","approve","reject"].includes(action))fail("ORDER_CANCEL_ACTION_INVALID","Cancellation action must be request, approve, or reject");
 const payload={tenantId:req(input?.tenantId,"tenantId"),orderId:req(input?.orderId,"orderId"),reason:req(input?.reason,"reason"),
  idempotencyKey:req(input?.idempotencyKey,"idempotencyKey"),action,actorId:input.actorId??null,
  trackingToken:input.trackingToken??null,expectedVersion:input.expectedVersion??null,
  cancellationRequestId:input.cancellationRequestId??null};
 if(action==="request"&&((!payload.trackingToken&&!payload.actorId)||(payload.trackingToken&&payload.actorId)))
  fail("ORDER_CANCEL_IDENTITY_REQUIRED","Cancellation request requires either a customer tracking token or an authenticated staff actor, not both");
 if(action!=="request"&&(!payload.actorId||payload.trackingToken||!payload.cancellationRequestId||
  !Number.isInteger(payload.expectedVersion)||payload.expectedVersion<1))
  fail("ORDER_CANCEL_STAFF_DECISION_REQUIRED","Staff decisions require an authorized actor, request ID, and expected order version");
 const result=await fn(deps,"cancelOrderWithCompensationsAtomically")(payload);
 if(!result?.orderId||result.tenantId!==payload.tenantId||
  !["received","confirmed","preparing","ready_for_pickup","waiting_for_courier","in_delivery","delivery_issue","completed","cancelled","cancellation_pending"].includes(result.operationalStatus)||!result.compensation||
  !["not_required","awaiting_approval","refund_requested","refunded","failed"].includes(result.compensation.refundStatus))
  fail("ORDER_CANCEL_COMPENSATION_INCOMPLETE","Cancellation did not return source and compensation states");
 if(action==="request"&&(!["requested","approved","rejected","completed"].includes(result.cancellationStatus)||
  (result.cancellationStatus==="requested"&&result.operationalStatus!=="cancellation_pending")||
  (["approved","completed"].includes(result.cancellationStatus)&&result.operationalStatus!=="cancelled")))
  fail("ORDER_CANCEL_REQUEST_STATE_INVALID","Customer cancellation replay must reflect the persisted request and decision state");
 if(action==="approve"&&(result.operationalStatus!=="cancelled"||result.cancellationStatus!=="approved"))
  fail("ORDER_CANCEL_APPROVAL_STATE_INVALID","Staff approval did not complete the canonical cancellation transition");
 if(action==="reject"&&result.cancellationStatus!=="rejected")
  fail("ORDER_CANCEL_REJECTION_STATE_INVALID","Staff rejection did not persist the decision");
 return Object.freeze(result);
}

export async function materializeOrderCancellationRefund(input,deps){
 const payload={tenantId:req(input?.tenantId,"tenantId"),orderId:req(input?.orderId,"orderId"),
  actorId:req(input?.actorId,"actorId"),refundRequestId:req(input?.refundRequestId,"refundRequestId"),
  expectedVersion:input?.expectedVersion,idempotencyKey:req(input?.idempotencyKey,"idempotencyKey")};
 if(!Number.isInteger(payload.expectedVersion)||payload.expectedVersion<1)
  fail("ORDER_REFUND_VERSION_REQUIRED","Expected order version is required");
 const result=await fn(deps,"materializeOrderCancellationRefundAtomically")(payload);
 if(!result?.refundRecordId||result.tenantId!==payload.tenantId||result.orderId!==payload.orderId||
  result.refundRequestId!==payload.refundRequestId||!["submitted"].includes(result.status))
  fail("ORDER_REFUND_MATERIALIZATION_FAILED","Finance refund record was not materialized");
 return Object.freeze(result);
}
