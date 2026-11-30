const fail=(code,message)=>{throw Object.assign(new Error(message),{code});};
const ACCOUNT_TYPES=new Set(["standard","reseller"]);
const METHODS=new Set(["cash","bank_transfer","qris"]);
const text=(v,k)=>{if(typeof v!=="string"||!v.trim())fail("POS_HQ_PAYMENT_CONFIG_INVALID",k+" is required");return v.trim();};
function normalize(config,method){
 if(!config||config.source!=="hq"||config.active!==true||config.method!==method)fail("POS_HQ_PAYMENT_CONFIG_UNAVAILABLE","Only active HQ-owned payment instructions are accepted.");
 const base={source:"hq",method,displayName:text(config.display_name??"D’Lice HQ","display_name"),instructions:typeof config.instructions==="string"?config.instructions.trim():""};
 if(method==="bank_transfer"){
  const accountNumber=text(config.account_number,"account_number");
  if(!/^[0-9 -]{5,32}$/.test(accountNumber))fail("POS_HQ_PAYMENT_CONFIG_INVALID","Invalid HQ bank account number.");
  return Object.freeze({...base,bankName:text(config.bank_name,"bank_name"),accountName:text(config.account_name,"account_name"),accountNumber});
 }
 const qrStoragePath=text(config.qr_storage_path,"qr_storage_path");
 if(!/^hq-payment-methods\/[A-Za-z0-9._/-]+$/.test(qrStoragePath)||qrStoragePath.split("/").includes(".."))fail("POS_HQ_PAYMENT_CONFIG_INVALID","QRIS asset must be stored in the HQ payment asset namespace.");
 return Object.freeze({...base,qrStoragePath});
}
export async function resolvePosPaymentPolicy(tenantId,paymentMethod,deps){
 if(typeof tenantId!=="string"||!tenantId.trim())fail("POS_PAYMENT_INPUT_REQUIRED","tenantId is required.");
 if(!METHODS.has(paymentMethod))fail("POS_PAYMENT_METHOD_DISABLED","Only cash, HQ bank transfer and HQ static QRIS are supported.");
 if(typeof deps?.resolveTenantAccountType!=="function")fail("POS_ACCOUNT_TYPE_RESOLVER_REQUIRED","Trusted tenant resolver is required.");
 const accountType=await deps.resolveTenantAccountType(tenantId);
 if(!ACCOUNT_TYPES.has(accountType))fail("POS_ACCOUNT_TYPE_UNRESOLVED","Tenant account type is missing or unsupported.");
 if(paymentMethod==="cash")return Object.freeze({tenantId,accountType,paymentMethod,instructions:null});
 if(typeof deps.resolveHqPaymentInstructions!=="function")fail("POS_HQ_PAYMENT_RESOLVER_REQUIRED","Trusted HQ payment configuration resolver is required.");
 const instructions=normalize(await deps.resolveHqPaymentInstructions({tenantId,paymentMethod}),paymentMethod);
 return Object.freeze({tenantId,accountType,paymentMethod,instructions});
}
