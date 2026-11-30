/** D02-F06: server-verified payment intents, split tender and settlement parity. */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const req=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("POS_PAYMENT_INPUT_REQUIRED",k);return v.trim();};
const amount=(v,k)=>{if(!Number.isSafeInteger(v)||v<=0)fail("POS_PAYMENT_AMOUNT_INVALID",k);return v;};
const fn=(d,k)=>{if(typeof d?.[k]!=="function")fail("POS_PAYMENT_ADAPTER_REQUIRED",k);return d[k];};
const METHODS=new Set(["cash","qris","bank_transfer","card","split","midtrans"]);

const hex=(bytes)=>[...new Uint8Array(bytes)].map(v=>v.toString(16).padStart(2,"0")).join("");
const constantTimeHexEqual=(a,b)=>{
 if(typeof a!=="string"||typeof b!=="string"||a.length!==b.length)return false;
 let mismatch=0;for(let i=0;i<a.length;i++)mismatch|=a.charCodeAt(i)^b.charCodeAt(i);return mismatch===0;
};
/**
 * Provider-neutral HMAC-SHA256 verifier for providers whose documented webhook
 * contract signs the exact raw request body with a shared secret. Keep secret
 * server-side (Edge Function environment/secret manager); never pass it to a client.
 * Providers using a different signature scheme must supply a separate verifier.
 */
export async function verifyHmacSha256ProviderSignature({secret,signature,rawBody}){
 const keyBytes=secret instanceof Uint8Array?secret:new TextEncoder().encode(typeof secret==="string"?secret:"");
 if(keyBytes.byteLength<32||typeof rawBody!=="string"||typeof signature!=="string")
  return {valid:false,payloadHash:null};
 const supplied=signature.trim().replace(/^sha256=/i,"").toLowerCase();
 if(!/^[0-9a-f]{64}$/.test(supplied))return {valid:false,payloadHash:null};
 const encoder=new TextEncoder(),cryptoApi=globalThis.crypto;
 if(!cryptoApi?.subtle)return {valid:false,payloadHash:null};
 const key=await cryptoApi.subtle.importKey("raw",keyBytes,{name:"HMAC",hash:"SHA-256"},false,["sign"]);
 const mac=await cryptoApi.subtle.sign("HMAC",key,encoder.encode(rawBody));
 const bodyDigest=await cryptoApi.subtle.digest("SHA-256",encoder.encode(rawBody));
 return {valid:constantTimeHexEqual(hex(mac),supplied),payloadHash:hex(bodyDigest)};
}
export const createHmacSha256ProviderVerifier=(secret)=>async({signature,rawBody})=>
 verifyHmacSha256ProviderSignature({secret,signature,rawBody});
export async function createPosPaymentIntent(input,deps){
 const payload={tenantId:req(input?.tenantId,"tenantId"),branchId:req(input?.branchId,"branchId"),actorId:req(input?.actorId,"actorId"),
  saleId:req(input?.saleId,"saleId"),idempotencyKey:req(input?.idempotencyKey,"idempotencyKey"),paymentMethod:input.paymentMethod,providerId:input.providerId??null};
 if(!METHODS.has(payload.paymentMethod)||payload.paymentMethod!=="midtrans")
  fail("POS_PAYMENT_METHOD_INVALID","The current payment-intent RPC supports only the Midtrans provider method");
 if(payload.providerId!=="midtrans")
  fail("POS_PAYMENT_PROVIDER_REQUIRED","Midtrans payment intent requires providerId=midtrans");
 const result=await fn(deps,"createPaymentIntentAtomically")(payload);
 if(!result?.intentId||result.tenantId!==payload.tenantId||result.branchId!==payload.branchId||
  result.status!=="pending"||!Number.isSafeInteger(result.amountIdr)||result.amountIdr<=0)
  fail("POS_PAYMENT_INTENT_INVALID","Payment intent must be server-priced and pending");
 return Object.freeze(result);
}
export async function recordPosTender(input,deps){
 const payload={tenantId:req(input?.tenantId,"tenantId"),branchId:req(input?.branchId,"branchId"),actorId:req(input?.actorId,"actorId"),
  saleId:req(input?.saleId,"saleId"),idempotencyKey:req(input?.idempotencyKey,"idempotencyKey"),
  paymentMethod:input.paymentMethod,amountIdr:amount(input.amountIdr,"amountIdr"),
  manualApprovalId:input.manualApprovalId??null,manualApprovedBy:input.manualApprovedBy??null,
  reference:input.reference??null};
 if(!["cash","qris","bank_transfer"].includes(payload.paymentMethod))
  fail("POS_PAYMENT_METHOD_INVALID","This tender RPC accepts cash and approved manual QRIS/bank-transfer tenders; provider events use the provider-event RPC");
 if(payload.paymentMethod==="cash"&&(payload.manualApprovalId||payload.manualApprovedBy))
  fail("POS_TENDER_MANUAL_APPROVAL_UNEXPECTED","Cash tender cannot carry a manual approval");
 if(payload.paymentMethod!=="cash"&&(!payload.manualApprovalId||!payload.manualApprovedBy))
  fail("POS_MANUAL_PAYMENT_APPROVAL_REQUIRED","Manual QRIS/bank-transfer tender requires an independently approved submission");
 const result=await fn(deps,"recordTenderAtomically")(payload);
 if(!result?.tenderId||result.tenantId!==payload.tenantId||result.branchId!==payload.branchId||
  !["pending","paid"].includes(result.paymentStatus)||!Number.isSafeInteger(result.allocatedTotalIdr)||
  !Number.isSafeInteger(result.remainingIdr)||result.remainingIdr<0)
  fail("POS_PAYMENT_TENDER_PERSIST_FAILED","Atomic tender allocation result is invalid");
 return Object.freeze(result);
}
export async function ingestPosProviderCallback(input,deps){
 const eventId=req(input?.eventId,"eventId"),providerId=req(input?.providerId,"providerId"),timestamp=Number(input?.timestamp);
 if(providerId!=="midtrans")fail("POS_PROVIDER_UNSUPPORTED","The current durable provider-event RPC is scoped to Midtrans");
 if(!Number.isSafeInteger(timestamp))fail("POS_PAYMENT_TIMESTAMP_INVALID","Provider receipt timestamp is invalid");
 // Replay-window time is server-owned. The provider event ID and payload hash provide durable replay protection.
 const now=typeof deps?.nowMs==="function"?Number(deps.nowMs()):Date.now(),maxSkew=300000;
 if(!Number.isSafeInteger(now)||Math.abs(now-timestamp)>maxSkew)
  fail("POS_PAYMENT_REPLAY_WINDOW_EXCEEDED","Provider callback is outside the five-minute replay window");
 // Preserve the exact byte-for-byte body used by the provider's signature scheme.
 const rawBody=input?.rawBody;
 if(typeof rawBody!=="string"||rawBody.length===0||rawBody.length>1_000_000)
  fail("POS_PAYMENT_EVENT_INVALID","Raw provider body is missing or exceeds the signed payload limit");
 const signature=req(input.signature,"signature");
 const verified=await fn(deps,"verifyProviderSignature")({providerId,eventId,timestamp,signature,rawBody});
 if(!verified||verified.valid!==true||typeof verified.payloadHash!=="string"||
  !/^[0-9a-f]{64}$/i.test(verified.payloadHash))
  fail("POS_PAYMENT_SIGNATURE_INVALID","Provider signature verification must return a valid SHA-256 payload digest");
 let event;try{event=JSON.parse(rawBody);}catch{fail("POS_PAYMENT_EVENT_INVALID","Signed provider event is not valid JSON");}
 const providerOrderId=event.order_id??event.orderId;
 const providerTransactionId=event.transaction_id??event.transactionId;
 const transactionStatus=event.transaction_status??event.transactionStatus;
 const statusCode=event.status_code??event.statusCode;
 const fraudStatus=event.fraud_status??event.fraudStatus??null;
 const grossAmount=event.gross_amount??event.amountIdr;
 const amountIdr=typeof grossAmount==="string"&&/^\d+(?:\.0{1,2})?$/.test(grossAmount)?Number(grossAmount):Number(grossAmount);
 const saleId=req(input.saleId??event.saleId,"saleId");
 const canonicalEventId=providerTransactionId&&transactionStatus?String(providerTransactionId)+":"+String(transactionStatus):event.id;
 if(!providerOrderId||!providerTransactionId||!transactionStatus||!statusCode||
  !Number.isSafeInteger(amountIdr)||amountIdr<=0||canonicalEventId!==eventId||
  (event.currency!=null&&event.currency!=="IDR"))
  fail("POS_PAYMENT_EVENT_INVALID","Signed Midtrans notification is missing a valid order, transaction, status, currency or amount");
 const payload={tenantId:req(input.tenantId,"tenantId"),branchId:req(input.branchId,"branchId"),providerId,eventId,timestamp:String(timestamp),
  signatureVerified:true,payloadHash:verified.payloadHash,saleId,amountIdr,
  providerOrderId:String(providerOrderId),providerTransactionId:String(providerTransactionId),
  transactionStatus:String(transactionStatus).toLowerCase(),statusCode:String(statusCode),
  fraudStatus:fraudStatus==null?null:String(fraudStatus).toLowerCase()};
 const result=await fn(deps,"applyVerifiedProviderEventAtomically")(payload);
 if(!result||!["applied","duplicate","recorded"].includes(result.status)||result.eventId!==eventId)
  fail("POS_PAYMENT_EVENT_APPLY_FAILED","Provider event was not durably applied");
 return Object.freeze(result);
}
export async function reconcilePosSettlement(input,deps){
 const items=input?.items;
 if(!Array.isArray(items)||items.length<1||items.length>500)
  fail("POS_PAYMENT_SETTLEMENT_ITEMS_INVALID","Settlement reconciliation requires 1–500 explicit source allocations");
 const payload={tenantId:req(input?.tenantId,"tenantId"),actorId:req(input?.actorId,"actorId"),
  settlementId:req(input?.settlementId,"settlementId"),items};
 const result=await fn(deps,"reconcileSettlementAtomically")(payload);
 if(!result?.matched||result.varianceIdr!==0||result.tenantId!==payload.tenantId)
  fail("POS_PAYMENT_SETTLEMENT_MISMATCH","Settlement did not reconcile exactly");
 return Object.freeze(result);
}
