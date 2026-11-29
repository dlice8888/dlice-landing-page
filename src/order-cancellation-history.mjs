/** D03-F09: customer-scoped order history and atomic staff cancellation. */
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
 const payload={tenantId:req(input?.tenantId,"tenantId"),branchId:req(input?.branchId,"branchId"),
  orderId:req(input?.orderId,"orderId"),reason:req(input?.reason,"reason"),
  idempotencyKey:req(input?.idempotencyKey,"idempotencyKey"),actorId:req(input?.actorId,"actorId"),
  expectedVersion:input?.expectedVersion};
 if(!Number.isSafeInteger(payload.expectedVersion)||payload.expectedVersion<1)
  fail("ORDER_CANCEL_VERSION_REQUIRED","Expected order state version is required");
 if(payload.reason.length<4||payload.reason.length>500)
  fail("ORDER_CANCEL_REASON_INVALID","Cancellation reason must contain 4 to 500 characters");
 const result=await fn(deps,"cancelOrderWithCompensationsAtomically")(payload);
 if(!result?.orderId||result.tenantId!==payload.tenantId||result.branchId!==payload.branchId||
  result.operationalStatus!=="cancelled"||result.version!==payload.expectedVersion+1||
  !result.compensation||!["not_required","refund_requested"].includes(result.compensation.refundStatus))
  fail("ORDER_CANCEL_COMPENSATION_INCOMPLETE","Cancellation result must prove the order transition and refund request state");
 return Object.freeze(result);
}
