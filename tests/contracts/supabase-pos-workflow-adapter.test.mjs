import test from "node:test";
import assert from "node:assert/strict";
import {createSupabasePosWorkflowAdapter} from "../../src/supabase-pos-workflow-adapter.mjs";
function fake({status="paid",branchExists=true}={}){const calls=[];return {calls,client:{
 rpc:async(name,args)=>{calls.push({name,args});if(name==="erp_create_pos_sale_idempotent"||name==="erp_create_pos_sale_split_tender_idempotent")return {data:{sale_id:"s1",transaction_code:"DLC-28/11/2026-00001"},error:null};if(name==="pos_create_order_with_fulfillment_atomic")return {data:{order_id:"s1",sale_id:"s1",fulfillment_id:"f1",order_type:args.p_fulfillment?.order_type??"takeaway",payment_status:args.p_payment_method==="cash"?"paid":"pending",fulfillment_status:"queued",transaction_code:"DLC-28/11/2026-00001",total_idr:1000},error:null};if(name==="erp_get_pos_receipt")return {data:{receipt_id:"r1",receipt_version:1,snapshot:{sale_id:"s1"}},error:null};if(name==="pos_record_tender_atomic")return {data:{tenderId:"t1",tenantId:"t1",branchId:"b1",saleId:"s1",paymentStatus:"paid",allocatedTotalIdr:1000,remainingIdr:0},error:null};if(name==="pos_resolve_tenant_account_type")return {data:"reseller",error:null};return {data:{ok:true},error:null};},
 from:table=>({select(){return this},eq(){return this},maybeSingle:async()=>table==="tenants"?{data:{account_type:"reseller"},error:null}:table==="branches"?(branchExists?{data:{id:"b1"},error:null}:{data:null,error:null}):({data:{id:"s1",branch_id:"b1",total_idr:1000,payment_status:status},error:null})})
}};}
const base={tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"cart-key-1",items:[{slug:"coffee",quantity:"2",modifiers:[],substitutions:[]}],discountIdr:0,paymentMethod:"cash",tenders:[]};
test("shift mutations map to atomic server RPCs",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);await a.openShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",openingCashIdr:1000});await a.closeShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",countedCashIdr:1000,reason:"close"});assert.deepEqual(f.calls.map(x=>x.name),["pos_open_shift_atomic","pos_close_shift_atomic"]);});
test("cart uses canonical idempotent POS sale and immutable receipt RPC",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);const r=await a.checkoutPosCartAtomically(base);assert.equal(r.saleId,"s1");assert.equal(r.receiptImmutable,true);assert.deepEqual(f.calls.map(x=>x.name),["erp_create_pos_sale_idempotent","pos_record_tender_atomic","erp_get_pos_receipt"]);});
test("split tender checkout fails closed before calling a missing tender RPC", async () => {
 const calls=[];
 const client={
  from(table){return {select(){return this},eq(){return this},maybeSingle:async()=>({data:table==="tenants"?{account_type:"standard"}:table==="branches"?{id:"branch-1"}:null,error:null})}},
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

test("cash checkout allocates tender and only then returns immutable receipt", async () => {
 const calls=[];
 const client={
  from(table){return {select(){return this},eq(){return this},maybeSingle:async()=>({data:table==="branches"?{id:"branch-1"}:{id:"sale-1",branch_id:"branch-1",total_idr:25000,payment_status:"pending"},error:null})}},
  async rpc(name,args){calls.push({name,args});if(name==="pos_record_tender_atomic")return {data:{tenderId:"t1",paymentStatus:"paid",allocatedTotalIdr:25000,remainingIdr:0},error:null};if(name==="erp_get_pos_receipt")return {data:{receipt_id:"r1",receipt_version:1,snapshot:{sale_id:"sale-1"}},error:null};return {data:{sale_id:"sale-1",transaction_code:"DLC-2026-00001"},error:null}}
 };
 const adapter=createSupabasePosWorkflowAdapter(client);
 const result=await adapter.checkoutPosCartAtomically({
  tenantId:"tenant-1",branchId:"branch-1",actorId:"user-1",shiftId:"shift-1",
  idempotencyKey:"cash-pending-1",items:[{slug:"kopi",quantity:1}],
  paymentMethod:"cash",discountIdr:0
 });
 assert.equal(result.paymentStatus,"paid");
 assert.equal(result.receiptId,"r1");
 assert.equal(result.receiptImmutable,true);
 assert.deepEqual(calls.map(x=>x.name),["erp_create_pos_sale_idempotent","pos_record_tender_atomic","erp_get_pos_receipt"]);
});

test("cart refuses branch outside tenant before creating sale",async()=>{const f=fake({branchExists:false}),a=createSupabasePosWorkflowAdapter(f.client);await assert.rejects(()=>a.checkoutPosCartAtomically(base),{code:"POS_BRANCH_SCOPE_DENIED"});assert.equal(f.calls.length,0);});
test("POS order type checkout maps all fields to one atomic fulfillment RPC",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);const r=await a.createPosOrderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"order-key",paymentMethod:"cash",items:[{slug:"coffee",quantity:"1"}],fulfillment:{orderType:"dine_in",tableId:"T1"}});assert.equal(r.orderId,"s1");assert.equal(r.fulfillmentId,"f1");assert.equal(r.orderType,"dine_in");assert.equal(f.calls[0].name,"pos_create_order_with_fulfillment_atomic");assert.equal(f.calls[0].args.p_fulfillment.table_code,"T1");});
test("payment, refund, cash and order transitions call atomic RPCs",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);await a.createPaymentIntentAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"pay-key-1",paymentMethod:"midtrans",providerId:"midtrans"});await a.recordTenderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"tender-key",paymentMethod:"qris",amountIdr:1000,manualApprovalId:"approval-1",manualApprovedBy:"u2"});await a.requestRefundAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"refund-key",amountIdr:100,reason:"refund",items:[]});await a.decideRefundAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",refundId:"r1",decision:"approve",reason:"reviewed",expectedVersion:1});await a.processRefundAndCompensationsAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",refundId:"r1",idempotencyKey:"process-key",providerReference:"provider"});await a.voidUnpaidSaleAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"void-key",reason:"duplicate"});await a.recordCashMovementAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",idempotencyKey:"cash-key",movementType:"cash_in",amountIdr:100,reason:"float"});await a.reconcileCashDrawerAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",countedCashIdr:100,reason:"count"});await a.transitionOrderStateAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",orderId:"o1",domain:"payment",nextStatus:"paid",expectedVersion:1,idempotencyKey:"state-key"});assert.deepEqual(f.calls.map(x=>x.name),["pos_create_payment_intent_atomic","pos_record_tender_atomic","pos_request_refund_atomic","pos_decide_refund_atomic","pos_process_refund_atomic","pos_void_sale_atomic","pos_record_cash_movement_atomic","pos_reconcile_cash_drawer_atomic","pos_transition_order_state_atomic"]);});
test("adapter fails closed when verifier is missing and preserves RPC errors",async()=>{const f=fake(),a=createSupabasePosWorkflowAdapter(f.client);await assert.rejects(a.verifyProviderSignature({}),{code:"POS_PROVIDER_VERIFIER_REQUIRED"});const b=createSupabasePosWorkflowAdapter({rpc:async()=>({data:null,error:{message:"denied",code:"42501"}})});await assert.rejects(b.openShiftAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",openingCashIdr:0}),{code:"42501",message:"denied"});});

test("tenant account type resolver uses the membership-scoped RPC and fails closed",async()=>{
 const f=fake(),adapter=createSupabasePosWorkflowAdapter(f.client);
 assert.equal(await adapter.resolveTenantAccountType("t1"),"reseller");
 assert.ok(f.calls.some(x=>x.name==="pos_resolve_tenant_account_type"&&x.args.p_tenant_id==="t1"));
 const denied=createSupabasePosWorkflowAdapter({rpc:async()=>({data:null,error:null})});
 await assert.rejects(denied.resolveTenantAccountType("missing"),{code:"POS_ACCOUNT_TYPE_LOOKUP_FAILED"});
});
test("manual approval metadata is passed to the atomic tender RPC",async()=>{
 const f=fake(),adapter=createSupabasePosWorkflowAdapter(f.client);
 await adapter.recordTenderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"manual-key",paymentMethod:"qris",amountIdr:1000,manualApprovalId:"approval-1",manualApprovedBy:"u2"});
 const call=f.calls.find(x=>x.name==="pos_record_tender_atomic");
 assert.equal(call.args.p_manual_approval_id,"approval-1");
 assert.equal(call.args.p_manual_approved_by,"u2");
});

test("manual reseller submission and independent approval map to atomic RPCs",async()=>{
 const f=fake(),adapter=createSupabasePosWorkflowAdapter(f.client);
 await adapter.submitManualPaymentAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",paymentMethod:"qris",amountIdr:1000,reference:"QR-REF-1",proofStoragePath:"t1/b1/proof.png",idempotencyKey:"manual-submit-1"});
 await adapter.decideManualPaymentAtomically({tenantId:"t1",branchId:"b1",actorId:"u2",submissionId:"submission-1",decision:"approved",reason:"verified bank mutation"});
 assert.deepEqual(f.calls.map(x=>x.name),["pos_submit_manual_payment_atomic","pos_decide_manual_payment_atomic"]);
 assert.equal(f.calls[0].args.p_proof_storage_path,"t1/b1/proof.png");
 assert.equal(f.calls[1].args.p_actor_user_id,"u2");
});
test("Midtrans event adapter sends signed payload metadata and authoritative status",async()=>{
 const f=fake(),adapter=createSupabasePosWorkflowAdapter(f.client);
 await adapter.applyVerifiedProviderEventAtomically({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"txn-1:settlement",
  timestamp:"2026-11-29T10:00:00Z",signatureVerified:true,payloadHash:"a".repeat(64),saleId:"s1",amountIdr:1000,
  providerOrderId:"DLC-1",providerTransactionId:"txn-1",transactionStatus:"settlement",statusCode:"200",fraudStatus:"accept"});
 const call=f.calls[0];
 assert.equal(call.name,"pos_apply_provider_event_atomic");
 assert.equal(call.args.p_provider_order_id,"DLC-1");
 assert.equal(call.args.p_provider_transaction_id,"txn-1");
 assert.equal(call.args.p_transaction_status,"settlement");
});

test("Midtrans POS order creates a pending intent and obtains Snap token through authenticated Edge Function",async()=>{
 const f=fake();
 f.client.functions={invoke:async(name,options)=>({data:{ok:true,snap:{token:"snap-token-123",redirect_url:"https://app.sandbox.midtrans.com/snap/v2/vtweb/snap-token-123"},clientKey:"SB-Midtrans-Client"},error:null})};
 const adapter=createSupabasePosWorkflowAdapter(f.client);
 const result=await adapter.createPosOrderAtomically({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"shift-1",
  idempotencyKey:"midtrans-order-0001",paymentMethod:"midtrans",items:[{product_id:"p1",quantity:1}],
  fulfillment:{orderType:"takeaway"}});
 assert.equal(result.paymentStatus,"pending");
 assert.equal(result.paymentIntent.snap.token,"snap-token-123");
 assert.equal(result.paymentIntent.clientKey,"SB-Midtrans-Client");
 assert.deepEqual(f.calls.map(x=>x.name),["pos_create_order_with_fulfillment_atomic","pos_create_payment_intent_atomic"]);
});
