import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createHmac} from "node:crypto";
import {createPosPaymentIntent,recordPosTender,ingestPosProviderCallback,reconcilePosSettlement,verifyHmacSha256ProviderSignature,createHmacSha256ProviderVerifier} from "../../src/pos-payment-methods.mjs";
const scope={tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"payment-key"};
const base=()=>({nowMs:()=>1000000,createPaymentIntentAtomically:async x=>({intentId:"i1",tenantId:x.tenantId,branchId:x.branchId,amountIdr:10000,status:"pending"}),
 recordTenderAtomically:async x=>({tenderId:"t1",tenantId:x.tenantId,branchId:x.branchId,paymentStatus:"paid",allocatedTotalIdr:x.amountIdr,remainingIdr:0}),
 verifyProviderSignature:async({rawBody})=>({valid:true,payloadHash:"a".repeat(64)}),
 applyVerifiedProviderEventAtomically:async x=>({status:"applied",eventId:x.eventId,paymentStatus:"paid"}),
 reconcileSettlementAtomically:async x=>({tenantId:x.tenantId,matched:true,varianceIdr:0})});
test("Midtrans payment intent is created by server with source sale amount",async()=>{const r=await createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},base());assert.equal(r.amountIdr,10000);});
test("record tender rejects split as an individual tender method",async()=>{await assert.rejects(recordPosTender({...scope,paymentMethod:"split",amountIdr:100,verifiedProviderEventId:"evt1"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});});
test("split tender record uses server atomic allocation result",async()=>{const r=await recordPosTender({...scope,paymentMethod:"cash",amountIdr:6000},base());assert.equal(r.paymentStatus,"paid");});
test("payment intents are Midtrans-only; manual QRIS/bank-transfer tenders require independent approval",async()=>{await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"crypto"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"card",providerId:"midtrans"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"midtrans"},base()),{code:"POS_PAYMENT_PROVIDER_REQUIRED"});
 const intent=await createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},base());assert.equal(intent.status,"pending");
 await assert.rejects(recordPosTender({...scope,paymentMethod:"qris",amountIdr:10000},base()),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
 await assert.rejects(recordPosTender({...scope,paymentMethod:"card",amountIdr:10000,manualApprovalId:"a1",manualApprovedBy:"u2"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});
 const approved=await recordPosTender({...scope,paymentMethod:"qris",amountIdr:10000,manualApprovalId:"approval-1",manualApprovedBy:"approver-1"},base());assert.equal(approved.paymentStatus,"paid");
});
test("Midtrans callback maps its signed fields to the complete provider-event RPC contract",async()=>{
 const rawBody=JSON.stringify({order_id:"DLC-ORDER-1",transaction_id:"txn-1",transaction_status:"settlement",status_code:"200",gross_amount:"10000.00",fraud_status:"accept",currency:"IDR"});
 const r=await ingestPosProviderCallback({tenantId:"t1",branchId:"b1",saleId:"s1",providerId:"midtrans",eventId:"txn-1:settlement",timestamp:1000000,signature:"sig",rawBody},base());
 assert.equal(r.status,"applied");
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",saleId:"s1",providerId:"midtrans",eventId:"txn-1:settlement",timestamp:1,signature:"sig",rawBody,nowMs:1000000},base()),{code:"POS_PAYMENT_REPLAY_WINDOW_EXCEEDED"});
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",saleId:"s1",providerId:"midtrans",eventId:"txn-2:settlement",timestamp:1000000,signature:"sig",rawBody,nowMs:1000000},base()),{code:"POS_PAYMENT_EVENT_INVALID"});
});
test("provider signature verifier receives exact Midtrans body and requires a digest",async()=>{
 const rawBody=' { "order_id":"DLC-ORDER-1","transaction_id":"txn-1","transaction_status":"settlement","status_code":"200","gross_amount":"10000.00","fraud_status":"accept" } ';
 let seen="";
 const input={tenantId:"t1",branchId:"b1",saleId:"s1",providerId:"midtrans",eventId:"txn-1:settlement",timestamp:1000000,signature:"sig",rawBody};
 const deps={...base(),verifyProviderSignature:async({rawBody:received})=>{seen=received;return {valid:true,payloadHash:"b".repeat(64)};}};
 await ingestPosProviderCallback(input,deps);
 assert.equal(seen,rawBody,"signature verification must receive the exact untrimmed body");
 await assert.rejects(ingestPosProviderCallback(input,{...base(),verifyProviderSignature:async()=>true}),{code:"POS_PAYMENT_SIGNATURE_INVALID"});
 await assert.rejects(ingestPosProviderCallback(input,{...base(),verifyProviderSignature:async()=>({valid:true,payloadHash:"sha256:abc"})}),{code:"POS_PAYMENT_SIGNATURE_INVALID"});
});
test("settlement reconciliation requires explicit source allocations and exact match",async()=>{const input={tenantId:"t1",actorId:"u1",settlementId:"set1",items:[{pos_sale_id:"s1",amount_idr:10000}]};const r=await reconcilePosSettlement(input,base());assert.equal(r.matched,true);await assert.rejects(reconcilePosSettlement({tenantId:"t1",actorId:"u1",settlementId:"set1",items:[]},base()),{code:"POS_PAYMENT_SETTLEMENT_ITEMS_INVALID"});await assert.rejects(reconcilePosSettlement(input,{...base(),reconcileSettlementAtomically:async x=>({tenantId:x.tenantId,matched:false,varianceIdr:1})}),{code:"POS_PAYMENT_SETTLEMENT_MISMATCH"});});


test("card is accepted by cart, order and tender source contracts while provider proof remains mandatory",async()=>{
 const {validatePosCart}=await import("../../src/pos-cart.mjs");
 const {createPosOrderWithFulfillment}=await import("../../src/pos-order-type.mjs");
 const cart=validatePosCart({items:[{slug:"coffee",quantity:1}],paymentMethod:"card"});
 assert.equal(cart.paymentMethod,"card");
 const order=await createPosOrderWithFulfillment({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",
  idempotencyKey:"card-order-1",paymentMethod:"card",orderType:"takeaway",items:[{slug:"coffee",quantity:1}]},{
  createPosOrderAtomically:async x=>({tenantId:x.tenantId,branchId:x.branchId,orderId:"o-card",fulfillmentId:"f-card",
   orderType:x.fulfillment.orderType,paymentStatus:"pending",fulfillmentStatus:"queued"})
 });
 assert.equal(order.paymentStatus,"pending");
});

test("card payment database expansion remains a reviewed draft, not a staging migration",async()=>{
 const draft=await readFile(new URL("../../docs/implementation/sql/POS_PAYMENT_METHODS_DRAFT.sql",import.meta.url),"utf8");
 assert.match(draft,/NOT an official migration/);
 assert.match(draft,/pos_sales_payment_method_check[\s\S]*?'card'/);
 assert.match(draft,/pos_sale_tenders_payment_method_check[\s\S]*?'card'/);
 assert.match(draft,/payment_records_method_check[\s\S]*?'card'/);
 assert.match(draft,/payment_settlements_payment_method_check[\s\S]*?'card'/);
});


test("provider replay window cannot be widened or time-shifted by client input",async()=>{
 const rawBody=JSON.stringify({order_id:"DLC-ORDER-1",transaction_id:"txn-1",transaction_status:"settlement",status_code:"200",gross_amount:"10000.00"});
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",saleId:"s1",providerId:"midtrans",eventId:"txn-1:settlement",
  timestamp:1,signature:"sig",rawBody,nowMs:1,maxSkewMs:999999999},base()),
  {code:"POS_PAYMENT_REPLAY_WINDOW_EXCEEDED"});
});


test("HMAC-SHA256 verifier validates exact provider body with server-only secret",async()=>{
 const secret="server-only-provider-secret-with-at-least-32-bytes";const rawBody='{"id":"evt-1","amount":10000}';
 const signature=createHmac("sha256",secret).update(rawBody,"utf8").digest("hex");
 const verify=createHmacSha256ProviderVerifier(secret);
 const accepted=await verify({signature:"sha256="+signature,rawBody});
 assert.equal(accepted.valid,true);assert.match(accepted.payloadHash,/^[0-9a-f]{64}$/);
 assert.equal((await verify({signature,rawBody:rawBody+" "})).valid,false);
 assert.equal((await verify({signature:"0".repeat(64),rawBody})).valid,false);
 assert.equal((await verifyHmacSha256ProviderSignature({secret:"short",signature,rawBody})).valid,false);
});
