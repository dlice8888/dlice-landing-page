/**
 * POS payment policy: all non-cash payment instructions are owned by HQ.
 * Tenant/account metadata is resolved server-side; client input never selects a bank account or QR asset.
 */
const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
export const POS_ACCOUNT_TYPES=Object.freeze(["standard","reseller"]);
export const POS_PAYMENT_METHODS=Object.freeze(["cash","bank_transfer","qris"]);

function requiredText(value,name){
 if(typeof value!=="string"||!value.trim())fail("POS_HQ_PAYMENT_CONFIG_INVALID",name+" is required in the HQ payment configuration");
 return value.trim();
}
function normalizeHqInstructions(config,method){
 if(!config||config.source!=="hq"||config.active!==true||config.method!==method)
  fail("POS_HQ_PAYMENT_CONFIG_UNAVAILABLE","An active HQ-owned payment instruction is required; tenant-local payment destinations are not accepted.");
 const common={source:"hq",method,displayName:requiredText(config.display_name??"D’Lice Head Office", "display_name"),instructions:typeof config.instructions==="string"?config.instructions.trim():""};
 if(method==="bank_transfer"){
  const accountNumber=requiredText(config.account_number,"account_number");
  if(!/^[0-9 -]{5,32}$/.test(accountNumber))fail("POS_HQ_PAYMENT_CONFIG_INVALID","account_number format is invalid");
  return Object.freeze({...common,bankName:requiredText(config.bank_name,"bank_name"),accountName:requiredText(config.account_name,"account_name"),accountNumber});
 }
 const path=requiredText(config.qr_storage_path,"qr_storage_path");
 if(!/^hq-payment-methods\/[A-Za-z0-9._/-]+$/.test(path)||path.split("/").includes(".."))
  fail("POS_HQ_PAYMENT_CONFIG_INVALID","qr_storage_path must reference an HQ-managed QRIS asset");
 return Object.freeze({...common,qrStoragePath:path});
}
export function assertPosPaymentMethodAllowed(accountType,paymentMethod){
 if(!POS_ACCOUNT_TYPES.includes(accountType))fail("POS_ACCOUNT_TYPE_UNRESOLVED","Tenant account type is missing or unsupported; payment is denied.");
 if(!POS_PAYMENT_METHODS.includes(paymentMethod))fail("POS_PAYMENT_METHOD_INVALID","Only cash, HQ bank transfer, and HQ static QRIS are supported.");
 return true;
}
export async function resolvePosPaymentPolicy(tenantId,paymentMethod,deps){
 if(typeof tenantId!=="string"||!tenantId.trim())fail("POS_PAYMENT_INPUT_REQUIRED","tenantId");
 if(typeof deps?.resolveTenantAccountType!=="function")fail("POS_ACCOUNT_TYPE_RESOLVER_REQUIRED","Trusted tenant account type resolver is not configured.");
 const accountType=await deps.resolveTenantAccountType(tenantId);
 assertPosPaymentMethodAllowed(accountType,paymentMethod);
 if(paymentMethod==="cash")return Object.freeze({tenantId,accountType,paymentMethod,instructions:null});
 if(typeof deps.resolveHqPaymentInstructions!=="function")fail("POS_HQ_PAYMENT_RESOLVER_REQUIRED","Trusted HQ payment instruction resolver is not configured.");
 const config=await deps.resolveHqPaymentInstructions({tenantId,paymentMethod});
 return Object.freeze({tenantId,accountType,paymentMethod,instructions:normalizeHqInstructions(config,paymentMethod)});
}
