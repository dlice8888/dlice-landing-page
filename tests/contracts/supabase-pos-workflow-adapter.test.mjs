import test from "node:test";
import assert from "node:assert/strict";
import {createSupabasePosWorkflowAdapter} from "../../src/supabase-pos-workflow-adapter.mjs";
function fake({status="paid",branchExists=true}={}){const calls=[];return {calls,client:{
 rpc:async(name,args)=>{calls.push({name,args});if(name==="erp_create_pos_sale_idempotent"||name==="erp_create_pos_sale_split_tender_idempotent")return {data:{sale_id:"s1",transaction_code:"DLC-28/11/2026-00001"},error:null};if(name==="pos_create_order_with_fulfillment_atomic")return {data:{order_id:"s1",sale_id:"s1",fulfillment_id:"f1",order_type:args.p_fulfillment?.order_type??"takeaway",payment_status:"paid",fulfillment_status:"queued",transaction_code:"DLC-28/11/2026-00001",total_idr:1000},error:null};if(name==="erp_get_pos_receipt")return {data:{receipt_id:"r1",receipt_version:1,snapshot:{sale_id:"s1"}},error:null};if(name==="pos_request_refund_atomic")return {data:{refundId:"r1",approvalId:"approval-1",approvalVersion:1,tenantId:args.p_tenant_id,branchId:args.p_branch_id,status:"requested",idempotentReplay:false},error:null};if(name==="pos_decide_refund_atomic")return {data:{refundId:args.p_refund_id,approvalId:"approval-1",tenantId:args.p_tenant_id,branchId:args.p_branch_id,status:"approved"},error:null};return {data:{ok:true},error:null};},
 from:table=>({select(){return this},eq(){return this},maybeSingle:async()=>table==="branches"?(branchExists?{data:{id:"b1"},error:null}:{data:null,error:null}):table==="executive_approval_requests"?({data:{version:2},error:null}):({data:{id:"s1",branch_id:"b1",total_idr:1000,payment_status:status},error:null})})
}};}
const base={tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"cart-key-1",items:[{slug:"coffee",quantity:"2",modifiers:[],substitutions:[]}],discountIdr:0,paymentMethod:"cash",tenders:[]};
test("shift mutations map to atomic server RPCs",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);await a.openShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",openingCashIdr:1000});await a.closeShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",countedCashIdr:1000,reason:"close"});assert.deepEqual(f.calls.map(x=>x.name),["pos_open_shift_atomic","pos_close_shift_atomic"]);});
test("cart uses canonical idempotent POS sale and immutable receipt RPC",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);const r=await a.checkoutPosCartAtomically(base);assert.equal(r.saleId,"s1");assert.equal(r.receiptImmutable,true);assert.deepEqual(f.calls.map(x=>x.name),["erp_create_pos_sale_idempotent","erp_get_pos_receipt"]);});
test("split tender checkout fails closed before calling a missing tender RPC", async () => {
 const calls=[];
 const client={
  from(table){return {select(){return this},eq(){return this},maybeSingle:async()=>({data:table==="branches"?{id:"branch-1"}:null,error:null})}},
  async rpc(name,args){calls.push({name,args});return {data:null,error:null}}
 };
 const adapter=createSupabasePosWorkflowAdapter(client);
 await assert.rejects(adapter.checkoutPosCartAtomically({
  tenantId:"tenant-1",branchId:"branch-1",actorId:"user-1",shiftId:"shift-1",
  idempotencyKey:"offline-split-1",items:[{slug:"kopi",quantity:1}],
  paymentMethod:"split",tenders:[{paymentMethod:"cash",amountIdr:10000},{paymentMethod:"card",amountIdr:15000}]
 }),error=>error.code==="POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED");
 assert.deepEqual(calls,[]);
});

test("pending cash sale does not receive an immutable final receipt", async () => {
 const calls=[];
 const client={
  from(table){return {select(){return this},eq(){return this},maybeSingle:async()=>({data:table==="branches"?{id:"branch-1"}:{id:"sale-1",branch_id:"branch-1",total_idr:25000,payment_status:"pending"},error:null})}},
  async rpc(name,args){calls.push({name,args});return {data:{sale_id:"sale-1",transaction_code:"DLC-2026-00001"},error:null}}
 };
 const adapter=createSupabasePosWorkflowAdapter(client);
 const result=await adapter.checkoutPosCartAtomically({
  tenantId:"tenant-1",branchId:"branch-1",actorId:"user-1",shiftId:"shift-1",
  idempotencyKey:"cash-pending-1",items:[{slug:"kopi",quantity:1}],
  paymentMethod:"cash",discountIdr:0
 });
 assert.equal(result.paymentStatus,"pending");
 assert.equal(result.receiptId,null);
 assert.equal(result.receiptImmutable,false);
 assert.deepEqual(calls.map(x=>x.name),["erp_create_pos_sale_idempotent"]);
});

test("cart refuses branch outside tenant before creating sale",async()=>{const f=fake({branchExists:false}),a=createSupabasePosWorkflowAdapter(f.client);await assert.rejects(()=>a.checkoutPosCartAtomically(base),{code:"POS_BRANCH_SCOPE_DENIED"});assert.equal(f.calls.length,0);});
test("POS order type checkout maps all fields to one atomic fulfillment RPC",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);const r=await a.createPosOrderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"order-key",paymentMethod:"cash",items:[{slug:"coffee",quantity:"1"}],fulfillment:{orderType:"dine_in",tableId:"T1"}});assert.equal(r.orderId,"s1");assert.equal(r.fulfillmentId,"f1");assert.equal(r.orderType,"dine_in");assert.equal(f.calls[0].name,"pos_create_order_with_fulfillment_atomic");assert.equal(f.calls[0].args.p_fulfillment.table_code,"T1");});
test("payment, provider event, settlement, refund, cash and order transitions map exact RPC arguments",async()=>{
 const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);
 await a.createPaymentIntentAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"pay-key-1",paymentMethod:"qris"});
 await a.recordTenderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"tender-key",paymentMethod:"cash",amountIdr:1000});
 await a.recordTenderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"manual-tender-key",paymentMethod:"qris",amountIdr:1000,manualApprovalId:"manual-approval",manualApprovedBy:"approver"});
 await a.applyVerifiedProviderEventAtomically({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"txn-1:settlement",timestamp:123,signatureVerified:true,payloadHash:"a".repeat(64),saleId:"s1",amountIdr:1000,providerOrderId:"DLC-1",providerTransactionId:"txn-1",transactionStatus:"settlement",statusCode:"200",fraudStatus:"accept"});
 await a.reconcileSettlementAtomically({tenantId:"t1",actorId:"u1",settlementId:"set1",items:[{pos_sale_id:"s1",amount_idr:1000}]});
 await a.requestRefundAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"refund-key",amountIdr:100,reason:"refund reason",items:[{sale_item_id:"11111111-1111-4111-8111-111111111111",quantity:1,amount_idr:100}]});
 await a.decideRefundAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",refundId:"r1",decision:"approve",reason:"reviewed",expectedVersion:1});
 await a.processRefundAndCompensationsAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",refundId:"r1",idempotencyKey:"process-key",providerReference:"provider"});
 await a.voidUnpaidSaleAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"void-key",reason:"duplicate"});
 await a.recordCashMovementAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"cash-key",movementType:"cash_in",amountIdr:100,reason:"float"});
 await a.reconcileCashDrawerAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",countedCashIdr:100,reason:"count"});
 await a.transitionOrderStateAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",orderId:"o1",domain:"payment",nextStatus:"paid",expectedVersion:1,idempotencyKey:"state-key"});
 assert.deepEqual(f.calls.map(x=>x.name),["pos_create_payment_intent_atomic","pos_record_tender_atomic","pos_record_tender_atomic","pos_apply_provider_event_atomic","pos_reconcile_settlement_atomic","pos_request_refund_atomic","pos_decide_refund_atomic","pos_process_refund_atomic","pos_void_sale_atomic","pos_record_cash_movement_atomic","pos_reconcile_cash_drawer_atomic","pos_transition_order_state_atomic"]);
 assert.equal(f.calls[1].args.p_provider_event_id,null);assert.equal(f.calls[1].args.p_manual_approval_id,null);assert.equal(f.calls[1].args.p_manual_approved_by,null);
 assert.equal(f.calls[2].args.p_manual_approval_id,"manual-approval");assert.equal(f.calls[2].args.p_manual_approved_by,"approver");
 assert.equal(f.calls[3].args.p_timestamp,"123");assert.equal(f.calls[3].args.p_provider_transaction_id,"txn-1");assert.equal(f.calls[3].args.p_fraud_status,"accept");
 assert.deepEqual(f.calls[4].args.p_items,[{pos_sale_id:"s1",amount_idr:1000}]);
 assert.deepEqual(f.calls[5].args.p_items,[{sale_item_id:"11111111-1111-4111-8111-111111111111",quantity:1,amount_idr:100}]);
});
test("adapter fails closed when verifier is missing and preserves RPC errors",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);await assert.rejects(a.verifyProviderSignature({}),{code:"POS_PROVIDER_VERIFIER_REQUIRED"});const b=createSupabasePosWorkflowAdapter({rpc:async()=>({data:null,error:{message:"denied",code:"42501"}})});await assert.rejects(b.openShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",openingCashIdr:0}),{code:"42501",message:"denied"});});
