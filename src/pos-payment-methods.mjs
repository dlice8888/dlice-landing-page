/** D02-F06: server-verified payment intents, split tender and settlement parity. */
import { resolvePosPaymentPolicy } from "./pos-payment-policy.mjs";\nimport { normalizeMidtransNotification, verifyMidtransNotificationSignature } from "./midtrans-provider.mjs";
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const req=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("POS_PAYMENT_INPUT_REQUIRED",k);return v.trim();};
const amount=(v,k)=>{if(!Number.isSafeInteger(v)||v<=0)fail("POS_PAYMENT_AMOUNT_INVALID",k);return v;};
const fn=(d,k)=>{if(typeof d?.[k]!=="function")fail("POS_PAYMENT_ADAPTER_REQUIRED",k);return d[k];};
const METHODS=new Set(["cash","qris","bank_transfer","card","midtrans","split"]);

const hex=(bytes)=>[...new Uint8Array(bytes)].map(v=>v.toString(16).padStart(2,"0")).join("");
const constantTimeHexEqual=(a,b)=>{
 if(typeof a!=="string"||typeof b!=="string"||a.length!==b.length)return false;
 let mismatch=0;for(let i=0;i<a.length;i++)mismatch|=a.charCodeAt(i)^b.charCodeAt(i);return mismatch===0;
};
/**
 * Provider-neutral HMAC-SHA256 verifier for providers whose documented webhook
 * contract signs the exact raw request body with a shared secret. Keep secret
 * server-side (Edge Function environment/secret manager); never pass it to a client.
 * Midtrans uses its dedicated SHA-512 Signature Secret Key verifier instead.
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
 if(!METHODS.has(payload.paymentMethod))fail("POS_PAYMENT_METHOD_INVALID","Payment method is unsupported");
 await resolvePosPaymentPolicy(payload.tenantId,payload.paymentMethod,deps);
 if(["card","midtrans"].includes(payload.paymentMethod)&&payload.providerId!=="midtrans")
  fail("POS_PAYMENT_PROVIDER_REQUIRED","Card/Midtrans payment must use the configured Midtrans provider.");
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
  verifiedProviderEventId:input.verifiedProviderEventId??null,manualApprovalId:input.manualApprovalId??null,
  manualApprovedBy:input.manualApprovedBy??null,reference:input.reference??null};
 if(!["cash","qris","bank_transfer","card","midtrans"].includes(payload.paymentMethod))
  fail("POS_PAYMENT_METHOD_INVALID","Tender allocation must be cash, manual reseller tender, or Midtrans; split is an aggregate sale method");
 await resolvePosPaymentPolicy(payload.tenantId,payload.paymentMethod,deps);
 if(["card","midtrans"].includes(payload.paymentMethod)&&!payload.verifiedProviderEventId)
  fail("POS_PAYMENT_PROVIDER_PROOF_REQUIRED","Midtrans tender requires a verified provider event");
 if(["qris","bank_transfer"].includes(payload.paymentMethod)){
  if(!payload.manualApprovalId||!payload.manualApprovedBy||payload.manualApprovedBy===payload.actorId)
   fail("POS_MANUAL_PAYMENT_APPROVAL_REQUIRED","Reseller manual tender requires a separate authorized approver.");
 }
 const result=await fn(deps,"recordTenderAtomically")(payload);
 if(!result?.tenderId||result.tenantId!==payload.tenantId||result.branchId!==payload.branchId||
  !["pending","paid"].includes(result.paymentStatus)||!Number.isSafeInteger(result.allocatedTotalIdr)||
  !Number.isSafeInteger(result.remainingIdr)||result.remainingIdr<0)
  fail("POS_PAYMENT_TENDER_PERSIST_FAILED","Atomic tender allocation result is invalid");
 return Object.freeze(result);
}
export async function ingestPosProviderCallback(input,deps){
 const eventId=req(input?.eventId,"eventId"),providerId=req(input?.providerId,"providerId"),timestamp=Number(input?.timestamp);
 if(!Number.isSafeInteger(timestamp))fail("POS_PAYMENT_TIMESTAMP_INVALID","Provider timestamp is invalid");
 if(providerId!=="midtrans")fail("POS_PAYMENT_PROVIDER_INVALID","Only the configured Midtrans provider may settle this payment path.");
 const now=typeof deps?.nowMs==="function"?Number(deps.nowMs()):Date.now(),maxSkew=300000;
 if(!Number.isSafeInteger(now)||Math.abs(now-timestamp)>maxSkew)
  fail("POS_PAYMENT_REPLAY_WINDOW_EXCEEDED","Provider callback is outside the five-minute replay window");
 const rawBody=input?.rawBody;
 if(typeof rawBody!=="string"||rawBody.length===0||rawBody.length>1_000_000)
  fail("POS_PAYMENT_EVENT_INVALID","Raw provider body is missing or exceeds the signed payload limit");
 const signature=req(input.signature,"signature");
 const verified=await fn(deps,"verifyProviderSignature")({providerId,eventId,timestamp,signature,rawBody});
 if(!verified||verified.valid!==true||typeof verified.payloadHash!=="string"||
  !/^[0-9a-f]{64}$/i.test(verified.payloadHash))
  fail("POS_PAYMENT_SIGNATURE_INVALID","Provider signature verification must return a valid SHA-256 payload digest");
 let event;try{event=JSON.parse(rawBody);}catch{fail("POS_PAYMENT_EVENT_INVALID","Signed provider event is not valid JSON");}
 if(event.id!==eventId||!event.saleId||!Number.isSafeInteger(event.amountIdr)||event.amountIdr<=0)
  fail("POS_PAYMENT_EVENT_INVALID","Signed provider event payload is invalid");
 const payload={tenantId:req(input.tenantId,"tenantId"),branchId:req(input.branchId,"branchId"),providerId,eventId,timestamp,
  signatureVerified:true,payloadHash:verified.payloadHash,saleId:event.saleId,amountIdr:event.amountIdr};
 const result=await fn(deps,"applyVerifiedProviderEventAtomically")(payload);
 if(!result||!["applied","duplicate"].includes(result.status)||result.eventId!==eventId)
  fail("POS_PAYMENT_EVENT_APPLY_FAILED","Provider event was not durably applied");
 return Object.freeze(result);
}
export async function reconcilePosSettlement(input,deps){
 const payload={tenantId:req(input?.tenantId,"tenantId"),actorId:req(input?.actorId,"actorId"),settlementId:req(input?.settlementId,"settlementId")};
 const result=await fn(deps,"reconcileSettlementAtomically")(payload);
 if(!result?.matched||result.varianceIdr!==0||result.tenantId!==payload.tenantId)
  fail("POS_PAYMENT_SETTLEMENT_MISMATCH","Settlement did not reconcile exactly");
 return Object.freeze(result);
}

/** Midtrans webhook path: verify SHA-512 signature, fetch authoritative status, then atomically persist event/tender/receipt. */
export async function ingestMidtransPosNotification(input,deps){
 const tenantId=req(input?.tenantId,"tenantId"),branchId=req(input?.branchId,"branchId"),saleId=req(input?.saleId,"saleId");
 const rawBody=input?.rawBody;
 if(typeof rawBody!=="string"||rawBody.length===0||rawBody.length>1_000_000)
  fail("MIDTRANS_NOTIFICATION_BODY_INVALID","Raw Midtrans notification body is missing or too large");
 let notification;try{notification=JSON.parse(rawBody);}catch{fail("MIDTRANS_NOTIFICATION_INVALID","Midtrans notification must be valid JSON");}
 const intent=await fn(deps,"resolvePaymentIntent")({tenantId,branchId,saleId});
 if(!intent||intent.tenantId!==tenantId||intent.branchId!==branchId||intent.saleId!==saleId||
  intent.status!=="pending"||!intent.providerOrderId||!Number.isSafeInteger(intent.amountIdr))
  fail("MIDTRANS_PAYMENT_INTENT_INVALID","Pending Midtrans intent could not be resolved in tenant/branch scope");
 const keys=await fn(deps,"getMidtransSignatureSecretKeys")();
 const signatureResult=await verifyMidtransNotificationSignature(notification,keys);
 if(!signatureResult.valid)fail("MIDTRANS_SIGNATURE_INVALID","Midtrans notification signature verification failed");
 const received=normalizeMidtransNotification(notification,{orderId:intent.providerOrderId,amountIdr:intent.amountIdr});
 const status=await fn(deps,"getMidtransTransactionStatus")(intent.providerOrderId);
 const authoritative=normalizeMidtransNotification(status,{orderId:intent.providerOrderId,amountIdr:intent.amountIdr});
 if(authoritative.transactionId!==received.transactionId||authoritative.amountIdr!==received.amountIdr)
  fail("MIDTRANS_STATUS_MISMATCH","Authoritative Midtrans status does not match the signed notification");
 const digest=await globalThis.crypto.subtle.digest("SHA-256",new TextEncoder().encode(rawBody));
 const payloadHash=hex(digest);
 const result=await fn(deps,"applyVerifiedProviderEventAtomically")({
  tenantId,branchId,providerId:"midtrans",eventId:authoritative.eventId,timestamp:new Date().toISOString(),
  signatureVerified:true,payloadHash,saleId,amountIdr:authoritative.amountIdr,providerOrderId:intent.providerOrderId,
  providerTransactionId:authoritative.transactionId,transactionStatus:authoritative.transactionStatus,
  statusCode:authoritative.statusCode,fraudStatus:authoritative.fraudStatus
 });
 if(!result||!["applied","duplicate","recorded"].includes(result.status)||result.eventId!==authoritative.eventId)
  fail("MIDTRANS_EVENT_APPLY_FAILED","Verified Midtrans event was not durably applied");
 return Object.freeze({...result,successful:authoritative.successful,terminal:authoritative.terminal});
}
