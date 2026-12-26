import test from "node:test";import assert from "node:assert/strict";import {readFile} from "node:fs/promises";
import {getCustomerOrderHistory,requestOrderCancellation,materializeOrderCancellationRefund} from "../../src/order-cancellation-history.mjs";
test("customer history requires token-resolved ownership",async()=>{const r=await getCustomerOrderHistory({trackingToken:"secret-token"},{loadCustomerOrderHistoryByToken:async()=>({orders:[{id:"o1",customerScopeVerified:true}]})});assert.equal(r.orders.length,1);await assert.rejects(getCustomerOrderHistory({trackingToken:"wrong"},{loadCustomerOrderHistoryByToken:async()=>({orders:[{id:"o2",customerScopeVerified:false}]})}),{code:"ORDER_HISTORY_CUSTOMER_SCOPE_DENIED"});});
test("customer cancellation creates a pending request and does not impersonate staff",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Customer requested cancellation",idempotencyKey:"customer-cancel-1",trackingToken:"secret-token"};
 let sent;const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"received",cancellationStatus:"requested",compensation:{refundStatus:"awaiting_approval"}})});
 assert.equal(sent.action,"request");assert.equal(sent.actorId,null);assert.equal(r.operationalStatus,"received");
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
 let sent;const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"received",cancellationStatus:"requested",compensation:{refundStatus:"not_required"}})});
 assert.equal(sent.actorId,"u1");assert.equal(sent.trackingToken,null);assert.equal(r.cancellationStatus,"requested");
});

test("Finance materializes an approved cancellation refund into the canonical refund ledger",async()=>{
 const input={tenantId:"t1",orderId:"o1",actorId:"finance1",refundRequestId:"rr1",expectedVersion:6,idempotencyKey:"materialize-refund-1"};
 let sent;const r=await materializeOrderCancellationRefund(input,{materializeOrderCancellationRefundAtomically:async x=>(sent=x,{tenantId:x.tenantId,orderId:x.orderId,refundRequestId:x.refundRequestId,refundRecordId:"rf1",amountIdr:120000,status:"submitted"})});
 assert.equal(sent.expectedVersion,6);assert.equal(r.refundRecordId,"rf1");
 await assert.rejects(materializeOrderCancellationRefund({...input,expectedVersion:null},{materializeOrderCancellationRefundAtomically:async()=>({})}),{code:"ORDER_REFUND_VERSION_REQUIRED"});
});

test("pending cancellation is a request state and does not invent an operational status",async()=>{
 const input={tenantId:"t1",orderId:"o1",reason:"Customer requested cancellation",idempotencyKey:"customer-cancel-2",trackingToken:"secret-token"};
 const r=await requestOrderCancellation(input,{cancelOrderWithCompensationsAtomically:async x=>({tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"confirmed",cancellationStatus:"requested",compensation:{refundStatus:"awaiting_approval"}})});
 assert.equal(r.cancellationStatus,"requested");assert.equal(r.operationalStatus,"confirmed");
 await assert.rejects(
  requestOrderCancellation(input,{
   cancelOrderWithCompensationsAtomically:async x=>({
    tenantId:x.tenantId,orderId:x.orderId,operationalStatus:"cancelled",
    cancellationStatus:"requested",compensation:{refundStatus:"awaiting_approval"}
   })
  }),
  {code:"ORDER_CANCEL_REQUEST_STATE_INVALID"}
 );
});
test("cancellation approval enforces separation of duties for staff-originated requests",async()=>{
 const sql=await readFile(new URL("../../docs/migration-source-archive/20261214/20261129104922_order_management_workflows_modified_candidate.sql",import.meta.url),"utf8");
 const start=sql.indexOf("create or replace function public.cancel_order_with_compensations(");
 const end=sql.indexOf("\nrevoke all on function public.cancel_order_with_compensations",start);
 const block=sql.slice(start,end);
 assert.match(block,/v_request\.actor_user_id is not null and v_request\.actor_user_id=p_actor_user_id/);
 assert.match(block,/ORDER_CANCEL_SEPARATION_OF_DUTIES/);
 assert.match(block,/operationalStatus',v_order\.operational_status/);
 assert.doesNotMatch(block,/operationalStatus','cancellation_pending'/);
});

test("customer cancellation endpoint is token-scoped, rate-limited and RPC-only",async()=>{
 const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
 const start=edge.indexOf('if (action === "request-order-cancellation")');
 const end=edge.indexOf('const actor = await getAdmin(req);',start);
 assert.ok(start>=0&&end>start);
 const block=edge.slice(start,end);
 assert.match(block,/consumeRateLimit\("request-order-cancellation"/);
 assert.match(block,/tracking_token_hash/);
 assert.match(block,/admin\.rpc\("cancel_order_with_compensations"/);
 assert.doesNotMatch(block,/\.from\("orders"\)\.update/);
});
test("staff cancellation and Finance materialization enforce permissions and branch scope",async()=>{
 const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
 const cancelStart=edge.indexOf('if (action === "erp-cancel-order")');
 const cancelEnd=edge.indexOf('if (action === "erp-materialize-order-cancellation-refund")',cancelStart);
 const cancel=edge.slice(cancelStart,cancelEnd);
 assert.match(cancel,/hasPerm\("orders"\)/);assert.match(cancel,/actorCanAccessBranch/);
 assert.match(cancel,/admin\.rpc\("cancel_order_with_compensations"/);
 const refundStart=cancelEnd;
 const refundEnd=edge.indexOf('if (action === "erp-list-refunds")',refundStart);
 const refund=edge.slice(refundStart,refundEnd);
 assert.match(refund,/hasPerm\("finance"\)/);assert.match(refund,/actorCanAccessBranch/);
 assert.match(refund,/admin\.rpc\("materialize_order_cancellation_refund"/);
});
