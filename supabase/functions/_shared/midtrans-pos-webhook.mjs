import { normalizeMidtransNotification, verifyMidtransNotificationSignature } from "./midtrans-provider.mjs";

const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const required=(value,name)=>{if(typeof value!=="string"||!value.trim())fail("MIDTRANS_WEBHOOK_INPUT_INVALID",name);return value.trim();};
const sha256=async value=>{
 const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value));
 return [...new Uint8Array(digest)].map(v=>v.toString(16).padStart(2,"0")).join("");
};

/**
 * Verify a raw Midtrans notification, resolve its server-owned payment intent,
 * then persist the provider event through the service-role-only atomic RPC.
 * The caller must never derive sale/tenant/branch IDs from the public payload.
 */
export async function applyMidtransNotification(rawBody,signatureSecretKeys,deps){
 if(typeof rawBody!=="string"||!rawBody.length||rawBody.length>1_000_000)
  fail("MIDTRANS_WEBHOOK_BODY_INVALID","Signed notification body is missing or too large");
 if(!Array.isArray(signatureSecretKeys)||!signatureSecretKeys.some(k=>typeof k==="string"&&k.length>=16))
  fail("MIDTRANS_SIGNATURE_SECRET_NOT_CONFIGURED","Midtrans Signature Secret Key is not configured");
 let notification;
 try{notification=JSON.parse(rawBody);}catch{fail("MIDTRANS_WEBHOOK_BODY_INVALID","Notification body is not valid JSON");}
 let normalized;
 try{normalized=normalizeMidtransNotification(notification);}catch(error){fail(error?.code||"MIDTRANS_NOTIFICATION_INVALID",error?.message||"Notification is invalid");}
 const verification=await verifyMidtransNotificationSignature(notification,signatureSecretKeys);
 if(verification?.valid!==true)fail("MIDTRANS_SIGNATURE_INVALID","Midtrans notification signature is invalid");
 if(typeof deps?.findPaymentIntent!=="function"||typeof deps?.applyVerifiedProviderEventAtomically!=="function")
  fail("MIDTRANS_WEBHOOK_ADAPTER_REQUIRED","Payment-intent lookup and atomic provider-event adapters are required");
 const intent=await deps.findPaymentIntent(normalized.orderId);
 if(!intent||intent.providerId!=="midtrans")fail("POS_PAYMENT_INTENT_NOT_FOUND","No Midtrans payment intent matches this provider order");
 const verified=normalizeMidtransNotification(notification,{orderId:required(intent.providerOrderId,"providerOrderId"),amountIdr:intent.amountIdr});
 const payloadHash=await sha256(rawBody);
 const payload={
  tenantId:required(intent.tenantId,"tenantId"),branchId:required(intent.branchId,"branchId"),
  providerId:"midtrans",eventId:verified.eventId,timestamp:new Date().toISOString(),
  signatureVerified:true,payloadHash,saleId:required(intent.saleId,"saleId"),amountIdr:verified.amountIdr,
  providerOrderId:verified.orderId,providerTransactionId:verified.transactionId,
  transactionStatus:verified.transactionStatus,statusCode:verified.statusCode,fraudStatus:verified.fraudStatus
 };
 const result=await deps.applyVerifiedProviderEventAtomically(payload);
 if(!result||!["applied","duplicate","recorded"].includes(result.status)||result.eventId!==verified.eventId)
  fail("POS_PAYMENT_EVENT_APPLY_FAILED","Atomic provider event result is invalid");
 return Object.freeze({provider:"midtrans",eventId:verified.eventId,status:result.status,result});
}
