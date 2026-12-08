import test from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createHmac} from "node:crypto";
import {createPosPaymentIntent,recordPosTender,ingestPosProviderCallback,reconcilePosSettlement,verifyHmacSha256ProviderSignature,createHmacSha256ProviderVerifier} from "../../src/pos-payment-methods.mjs";
import {assertPosPaymentMethodAllowed,resolvePosPaymentPolicy} from "../../src/pos-payment-policy.mjs";
const scope={tenantId:"t1",branchId:"b1",actorId:"u1",saleId:"s1",idempotencyKey:"payment-key"};
const base=(accountType="standard")=>({nowMs:()=>1000000,resolveTenantAccountType:async()=>accountType,createPaymentIntentAtomically:async x=>({intentId:"i1",tenantId:x.tenantId,branchId:x.branchId,amountIdr:10000,status:"pending"}),
 recordTenderAtomically:async x=>({tenderId:"t1",tenantId:x.tenantId,branchId:x.branchId,paymentStatus:"paid",allocatedTotalIdr:x.amountIdr,remainingIdr:0}),
 verifyProviderSignature:async({rawBody})=>({valid:true,payloadHash:"a".repeat(64)}),
 applyVerifiedProviderEventAtomically:async x=>({status:"applied",eventId:x.eventId,paymentStatus:"paid"}),
 reconcileSettlementAtomically:async x=>({tenantId:x.tenantId,matched:true,varianceIdr:0})});
test("payment intent is created by server with source sale amount",async()=>{const r=await createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},base("standard"));assert.equal(r.amountIdr,10000);});
test("record tender rejects split as an individual tender method",async()=>{await assert.rejects(recordPosTender({...scope,paymentMethod:"split",amountIdr:100,verifiedProviderEventId:"evt1"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});});
test("split tender record uses server atomic allocation result",async()=>{const r=await recordPosTender({...scope,paymentMethod:"cash",amountIdr:6000},base());assert.equal(r.paymentStatus,"paid");});
test("rejects unsupported methods and keeps Midtrans intents separate from tender allocation",async()=>{
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"crypto"},base()),{code:"POS_PAYMENT_METHOD_INVALID"});
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"bank_transfer"},base("reseller")),{code:"POS_PAYMENT_METHOD_INVALID"});
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"other-provider"},base()),{code:"POS_PAYMENT_PROVIDER_REQUIRED"});
 const intent=await createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},base());
 assert.equal(intent.status,"pending");
 await assert.rejects(recordPosTender({...scope,paymentMethod:"qris",amountIdr:10000},base("reseller")),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
 await assert.rejects(recordPosTender({...scope,paymentMethod:"midtrans",amountIdr:10000},base()),{code:"POS_PAYMENT_METHOD_INVALID"});
});
test("provider callback verifies signature, replay window and exact event identity",async()=>{
 const rawBody=JSON.stringify({id:"evt1",saleId:"s1",amountIdr:10000});
 const r=await ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",timestamp:1000000,signature:"sig",rawBody},base());
 assert.equal(r.status,"applied");
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",timestamp:1,signature:"sig",rawBody,nowMs:1000000},base()),{code:"POS_PAYMENT_REPLAY_WINDOW_EXCEEDED"});
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt2",timestamp:1000000,signature:"sig",rawBody,nowMs:1000000},base()),{code:"POS_PAYMENT_EVENT_INVALID"});
});
test("provider signature verifier must return a SHA-256 digest and receives exact raw bytes",async()=>{
 const rawBody=' { "id":"evt1","saleId":"s1","amountIdr":10000 } ';
 let seen="";
 const deps={...base(),verifyProviderSignature:async({rawBody:received})=>{seen=received;return {valid:true,payloadHash:"b".repeat(64)};}};
 await ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",timestamp:1000000,signature:"sig",rawBody},deps);
 assert.equal(seen,rawBody,"signature verification must receive the exact untrimmed body");
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",timestamp:1000000,signature:"sig",rawBody}, {...base(),verifyProviderSignature:async()=>true}),{code:"POS_PAYMENT_SIGNATURE_INVALID"});
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",timestamp:1000000,signature:"sig",rawBody}, {...base(),verifyProviderSignature:async()=>({valid:true,payloadHash:"sha256:abc"})}),{code:"POS_PAYMENT_SIGNATURE_INVALID"});
});
test("settlement reconciliation requires exact match",async()=>{const r=await reconcilePosSettlement({tenantId:"t1",actorId:"u1",settlementId:"set1"},base());assert.equal(r.matched,true);await assert.rejects(reconcilePosSettlement({tenantId:"t1",actorId:"u1",settlementId:"set1"},{...base(),reconcileSettlementAtomically:async x=>({tenantId:x.tenantId,matched:false,varianceIdr:1})}),{code:"POS_PAYMENT_SETTLEMENT_MISMATCH"});});


test("Midtrans is accepted by cart and order source contracts",async()=>{
 const {validatePosCart}=await import("../../src/pos-cart.mjs");
 const {createPosOrderWithFulfillment}=await import("../../src/pos-order-type.mjs");
 const cart=validatePosCart({items:[{slug:"coffee",quantity:1}],paymentMethod:"midtrans"});
 assert.equal(cart.paymentMethod,"midtrans");
 const order=await createPosOrderWithFulfillment({tenantId:"t1",branchId:"b1",actorId:"u1",shiftId:"sh1",
  idempotencyKey:"midtrans-order-1",paymentMethod:"midtrans",orderType:"takeaway",items:[{slug:"coffee",quantity:1}]},{
  createPosOrderAtomically:async x=>({tenantId:x.tenantId,branchId:x.branchId,orderId:"o-card",fulfillmentId:"f-card",
   orderType:x.fulfillment.orderType,paymentStatus:"pending",fulfillmentStatus:"queued"})
 });
 assert.equal(order.paymentStatus,"pending");
});

test("Midtrans payment intent and webhook database migration is official and server-gated",async()=>{
 const migration=await readFile(new URL("../../supabase/migrations/20261129145201_pos_payment_intent_midtrans_event_atomic.sql",import.meta.url),"utf8");
 const settlement=await readFile(new URL("../../supabase/migrations/20261129150921_pos_midtrans_settlement_finance_reconciliation.sql",import.meta.url),"utf8");
 assert.match(migration,/create table if not exists public\.pos_payment_intents/);
 assert.match(migration,/create table if not exists public\.pos_provider_events/);
 assert.match(migration,/create or replace function public\.pos_create_payment_intent_atomic/);
 assert.match(migration,/create or replace function public\.pos_apply_provider_event_atomic/);
 assert.match(migration,/p_provider_id<>'midtrans'/);
 assert.match(settlement,/create or replace function public\.pos_reconcile_settlement_atomic/);
 assert.match(settlement,/pos_midtrans_settlement/);
});


test("provider replay window cannot be widened or time-shifted by client input",async()=>{
 const rawBody=JSON.stringify({id:"evt1",saleId:"s1",amountIdr:10000});
 await assert.rejects(ingestPosProviderCallback({tenantId:"t1",branchId:"b1",providerId:"midtrans",eventId:"evt1",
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

test("standard accounts allow cash and Midtrans but deny manual bank transfer and static QRIS",async()=>{
 assert.equal(assertPosPaymentMethodAllowed("standard","cash"),true);
 assert.equal(assertPosPaymentMethodAllowed("standard","midtrans"),true);
 assert.throws(()=>assertPosPaymentMethodAllowed("standard","bank_transfer"),{code:"POS_MANUAL_PAYMENT_RESELLER_ONLY"});
 assert.throws(()=>assertPosPaymentMethodAllowed("standard","qris"),{code:"POS_MANUAL_PAYMENT_RESELLER_ONLY"});
});
test("Reseller accounts may use manual bank transfer and static QRIS",()=>{
 assert.equal(assertPosPaymentMethodAllowed("reseller","bank_transfer"),true);
 assert.equal(assertPosPaymentMethodAllowed("reseller","qris"),true);
});
test("unknown account type and absent trusted resolver fail closed",async()=>{
 assert.throws(()=>assertPosPaymentMethodAllowed("unknown","cash"),{code:"POS_ACCOUNT_TYPE_UNRESOLVED"});
 await assert.rejects(resolvePosPaymentPolicy("t1","cash",{}),{code:"POS_ACCOUNT_TYPE_RESOLVER_REQUIRED"});
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},{createPaymentIntentAtomically:async()=>({})}),{code:"POS_ACCOUNT_TYPE_RESOLVER_REQUIRED"});
});
test("manual reseller tender requires independent approval and cannot self-approve",async()=>{
 const reseller=base("reseller");
 await assert.rejects(recordPosTender({...scope,paymentMethod:"bank_transfer",amountIdr:10000},reseller),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
 await assert.rejects(recordPosTender({...scope,paymentMethod:"qris",amountIdr:10000,manualApprovalId:"approval-1",manualApprovedBy:"u1"},reseller),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
 const result=await recordPosTender({...scope,paymentMethod:"qris",amountIdr:10000,manualApprovalId:"approval-1",manualApprovedBy:"approver-2"},reseller);
 assert.equal(result.paymentStatus,"paid");
});
test("Midtrans is the only configured non-cash provider for standard accounts",async()=>{
 await assert.rejects(createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"other-provider"},base()),{code:"POS_PAYMENT_PROVIDER_REQUIRED"});
 const result=await createPosPaymentIntent({...scope,paymentMethod:"midtrans",providerId:"midtrans"},base());
 assert.equal(result.status,"pending");
});

test("manual reseller settlement requires approved proof-backed tender and posts clearing to Finance",async()=>{
 const settlement=await readFile(new URL("../../supabase/migrations/20261129165134_pos_unified_manual_midtrans_settlement_reconciliation.sql",import.meta.url),"utf8");
 const authGuard=await readFile(new URL("../../supabase/migrations/20261129165214_pos_settlement_actor_authorization_null_guard.sql",import.meta.url),"utf8");
 assert.match(settlement,/POS_MANUAL_SETTLEMENT_RESELLER_ONLY/);
 assert.match(settlement,/POS_MANUAL_SETTLEMENT_REQUIRES_APPROVED_TENDER/);
 assert.match(settlement,/pos_manual_payment_submissions/);
 assert.match(settlement,/pos_manual_payment_decisions/);
 assert.match(settlement,/pos_manual_settlement/);
 assert.match(settlement,/Bank Clearing/);
 assert.match(settlement,/QRIS Clearing/);
 assert.match(settlement,/pos_midtrans_settlement/);
 assert.match(settlement,/POS_SETTLEMENT_SALE_HAS_NO_VERIFIED_MIDTRANS_EVENT/);
 assert.match(authGuard,/coalesce\(v_role,''\) not in/i);
});

test("ERP Finance settlement UI binds tenant and Edge API routes POS matches through guarded RPC",async()=>{
 const ui=await readFile(new URL("../../erp.html",import.meta.url),"utf8");
 const edge=await readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
 assert.match(ui,/tenant_id:activeBranch\(\)\?\.tenant_id/);
 assert.match(ui,/<option value="midtrans">Midtrans<\/option>/);
 assert.match(edge,/pos_reconcile_settlement_atomic/);
 assert.match(edge,/p_tenant_id:settlement\.tenant_id/);
 assert.match(edge,/POS_MANUAL_SETTLEMENT_REQUIRES_APPROVED_TENDER/);
 assert.match(edge,/tenant\.account_type!=="reseller"/);
});

test("cash checkout atomically records cash tender, immutable receipt, Finance journal and KDS scope",async()=>{
 const cash=await readFile(new URL("../../supabase/migrations/20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql",import.meta.url),"utf8");
 const kds=await readFile(new URL("../../supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql",import.meta.url),"utf8");
 assert.match(cash,/pos_record_tender_atomic/);
 assert.match(cash,/p_payment_method=>'cash'/);
 assert.match(kds,/kitchen_ticket_items\(tenant_id,branch_id,kitchen_ticket_id,pos_sale_item_id/);
 assert.match(kds,/kitchen_ticket_items\(tenant_id,branch_id,kitchen_ticket_id,order_item_id/);
});
