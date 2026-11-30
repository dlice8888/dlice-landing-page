import test from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { applyMidtransNotification } from "../../src/midtrans-pos-webhook.mjs";

const secret="midtrans-signature-secret-for-test";
const makeBody=(overrides={})=>{
 const n={order_id:"DLC-ORDER-1",transaction_id:"txn-1",transaction_status:"settlement",
  status_code:"200",gross_amount:"125000.00",fraud_status:"accept",currency:"IDR",...overrides};
 n.signature_key=createHash("sha512").update(n.order_id+n.status_code+n.gross_amount+secret).digest("hex");
 return JSON.stringify(n);
};
const intent={providerId:"midtrans",providerOrderId:"DLC-ORDER-1",tenantId:"tenant-a",branchId:"branch-a",saleId:"sale-a",amountIdr:125000};
const deps=(resultStatus="applied")=>({
 findPaymentIntent:async orderId=>orderId===intent.providerOrderId?intent:null,
 applyVerifiedProviderEventAtomically:async payload=>({eventId:payload.eventId,status:resultStatus,tenantId:payload.tenantId,branchId:payload.branchId})
});

test("verified Midtrans settlement maps server-owned intent scope and exact signed payload hash",async()=>{
 const rawBody=makeBody();let captured;
 const d=deps();d.applyVerifiedProviderEventAtomically=async payload=>{captured=payload;return {eventId:payload.eventId,status:"applied"};};
 const result=await applyMidtransNotification(rawBody,[secret],d);
 assert.equal(result.eventId,"txn-1:settlement");
 assert.equal(result.status,"applied");
 assert.equal(captured.tenantId,"tenant-a");
 assert.equal(captured.branchId,"branch-a");
 assert.equal(captured.saleId,"sale-a");
 assert.equal(captured.providerOrderId,"DLC-ORDER-1");
 assert.equal(captured.providerTransactionId,"txn-1");
 assert.equal(captured.transactionStatus,"settlement");
 assert.equal(captured.statusCode,"200");
 assert.equal(captured.fraudStatus,"accept");
 assert.equal(captured.payloadHash,createHash("sha256").update(rawBody).digest("hex"));
 assert.equal(captured.signatureVerified,true);
});

test("invalid signature never reaches payment-intent lookup or atomic RPC",async()=>{
 const n=JSON.parse(makeBody());n.signature_key="f".repeat(128);const rawBody=JSON.stringify(n);
 let lookedUp=false,applied=false;
 await assert.rejects(applyMidtransNotification(rawBody,[secret],{
  findPaymentIntent:async()=>{lookedUp=true;return intent;},
  applyVerifiedProviderEventAtomically:async()=>{applied=true;return {status:"applied"};}
 }),{code:"MIDTRANS_SIGNATURE_INVALID"});
 assert.equal(lookedUp,false);assert.equal(applied,false);
});

test("unknown provider order and amount mismatch fail closed",async()=>{
 await assert.rejects(applyMidtransNotification(makeBody(),[secret],{
  findPaymentIntent:async()=>null,applyVerifiedProviderEventAtomically:async()=>({status:"applied"})
 }),{code:"POS_PAYMENT_INTENT_NOT_FOUND"});
 const wrong={...intent,amountIdr:125001};
 await assert.rejects(applyMidtransNotification(makeBody(),[secret],{
  findPaymentIntent:async()=>wrong,applyVerifiedProviderEventAtomically:async()=>({status:"applied"})
 }),{code:"MIDTRANS_AMOUNT_MISMATCH"});
});

test("duplicate and non-final pending provider events are durable successful acknowledgements",async()=>{
 for(const status of ["duplicate","recorded"]){
  const result=await applyMidtransNotification(makeBody({transaction_status:status==="recorded"?"pending":"settlement",
   signature_key:undefined}),[secret],deps(status)).catch(async error=>{
    if(error.code!=="MIDTRANS_SIGNATURE_INVALID")throw error;
    return null;
  });
  if(status==="duplicate")assert.equal(result?.status,"duplicate");
  else assert.equal(result,null,"pending event requires a valid signature and is tested below");
 }
 const pending=JSON.parse(makeBody({transaction_status:"pending"}));
 pending.signature_key=createHash("sha512").update(pending.order_id+pending.status_code+pending.gross_amount+secret).digest("hex");
 const result=await applyMidtransNotification(JSON.stringify(pending),[secret],deps("recorded"));
 assert.equal(result.status,"recorded");
});

test("missing Signature Secret Key and malformed body fail closed",async()=>{
 await assert.rejects(applyMidtransNotification("{}",[],deps()),{code:"MIDTRANS_SIGNATURE_SECRET_NOT_CONFIGURED"});
 await assert.rejects(applyMidtransNotification("{", [secret], deps()),{code:"MIDTRANS_WEBHOOK_BODY_INVALID"});
});
