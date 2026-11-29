import test from "node:test";import assert from "node:assert/strict";import {getCustomerOrderHistory,requestOrderCancellation,materializeOrderCancellationRefund} from "../../src/order-cancellation-history.mjs";
test("customer history requires token-resolved ownership",async()=>{const r=await getCustomerOrderHistory({trackingToken:"secret-token"},{loadCustomerOrderHistoryByToken:async()=>({orders:[{id:"o1",customerScopeVerified:true}]})});assert.equal(r.orders.length,1);await assert.rejects(getCustomerOrderHistory({trackingToken:"wrong"},{loadCustomerOrderHistoryByToken:async()=>({orders:[{id:"o2",customerScopeVerified:false}]})}),{code:"ORDER_HISTORY_CUSTOMER_SCOPE_DENIED"});});
test("customer cancellation creates a pending request and does not impersonate staff",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Customer requested cancellation",idempotencyKey:"customer-cancel-1",trackingToken:"secret-token"};
 let sent;const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"cancellation_pending",cancellationStatus:"requested",compensation:{refundStatus:"awaiting_approval"}})});
 assert.equal(sent.action,"request");assert.equal(sent.actorId,null);assert.equal(r.operationalStatus,"cancellation_pending");
});
test("staff approval requires request ID, actor and expected state version",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Approved by branch manager",idempotencyKey:"staff-approve-1",action:"approve",actorId:"u1",expectedVersion:4,cancellationRequestId:"cr1"};
 let sent;const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"cancelled",cancellationStatus:"approved",compensation:{refundStatus:"refund_requested"}})});
 assert.equal(sent.expectedVersion,4);assert.equal(sent.cancellationRequestId,"cr1");assert.equal(r.cancellationStatus,"approved");
 await assert.rejects(requestOrderCancellation({...input,expectedVersion:null},{cancelOrderWithCompensationsAtomically:async()=>({})}),{code:"ORDER_CANCEL_STAFF_DECISION_REQUIRED"});
});
test("staff rejection preserves the existing order state",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Insufficient cancellation evidence",idempotencyKey:"staff-reject-1",action:"reject",actorId:"u1",expectedVersion:2,cancellationRequestId:"cr1"};
 const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>({tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"confirmed",cancellationStatus:"rejected",compensation:{refundStatus:"not_required"}})});
 assert.equal(r.operationalStatus,"confirmed");assert.equal(r.cancellationStatus,"rejected");
});

test("customer request retry reflects an already approved cancellation",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Customer requested cancellation",idempotencyKey:"customer-cancel-1",trackingToken:"secret-token"};
 const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>({tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"cancelled",cancellationStatus:"approved",compensation:{refundStatus:"refund_requested"},idempotentReplay:true})});
 assert.equal(r.operationalStatus,"cancelled");assert.equal(r.cancellationStatus,"approved");
});

test("authorized staff may open a cancellation request without a customer token",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Branch manager requested cancellation",idempotencyKey:"staff-request-1",action:"request",actorId:"u1"};
 let sent;const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"cancellation_pending",cancellationStatus:"requested",compensation:{refundStatus:"not_required"}})});
 assert.equal(sent.actorId,"u1");assert.equal(sent.trackingToken,null);assert.equal(r.cancellationStatus,"requested");
});

test("Finance materializes an approved cancellation refund into the canonical refund ledger",async()=>{
 const input={tenantId:"t1",orderId:"o1",actorId:"finance1",refundRequestId:"rr1",expectedVersion:6,idempotencyKey:"materialize-refund-1"};
 let sent;const r=await materializeOrderCancellationRefund(input,{materializeOrderCancellationRefundAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,refundRequestId:x.refundRequestId,refundRecordId:"rf1",amountIdr:120000,status:"submitted"})});
 assert.equal(sent.expectedVersion,6);assert.equal(r.refundRecordId,"rf1");
 await assert.rejects(materializeOrderCancellationRefund({...input,expectedVersion:null},{materializeOrderCancellationRefundAtomically:async()=>({})}),{code:"ORDER_REFUND_VERSION_REQUIRED"});
});
