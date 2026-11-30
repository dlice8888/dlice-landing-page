import test from "node:test";
import assert from "node:assert/strict";
import { resolvePosPaymentPolicy } from "../../src/pos-payment-policy.mjs";

const bank={source:"hq",active:true,method:"bank_transfer",bank_name:"Bank D’Lice",account_name:"PT D’Lice Indonesia",account_number:"1234567890",display_name:"D’Lice HQ"};
const qris={source:"hq",active:true,method:"qris",qr_storage_path:"hq-payment-methods/dlice-qris-static.png",display_name:"D’Lice HQ"};

for (const accountType of ["standard","reseller"]) {
 test("HQ bank transfer policy is shared across "+accountType+" tenants",async()=>{
  const policy=await resolvePosPaymentPolicy("tenant-1","bank_transfer",{resolveTenantAccountType:async()=>accountType,resolveHqPaymentInstructions:async({tenantId,paymentMethod})=>{assert.equal(tenantId,"tenant-1");assert.equal(paymentMethod,"bank_transfer");return bank;}});
  assert.equal(policy.accountType,accountType);assert.equal(policy.instructions.source,"hq");assert.equal(policy.instructions.accountNumber,"1234567890");
 });
 test("HQ static QRIS policy is shared across "+accountType+" tenants",async()=>{
  const policy=await resolvePosPaymentPolicy("tenant-1","qris",{resolveTenantAccountType:async()=>accountType,resolveHqPaymentInstructions:async()=>qris});
  assert.equal(policy.instructions.qrStoragePath,"hq-payment-methods/dlice-qris-static.png");
 });
}
test("manual payment fails closed without trusted HQ resolver",async()=>{
 await assert.rejects(()=>resolvePosPaymentPolicy("tenant-1","qris",{resolveTenantAccountType:async()=>"standard"}),{code:"POS_HQ_PAYMENT_RESOLVER_REQUIRED"});
});
test("tenant-owned payment destination is rejected",async()=>{
 await assert.rejects(()=>resolvePosPaymentPolicy("tenant-1","bank_transfer",{resolveTenantAccountType:async()=>"standard",resolveHqPaymentInstructions:async()=>({...bank,source:"tenant"})}),{code:"POS_HQ_PAYMENT_CONFIG_UNAVAILABLE"});
});
test("invalid HQ QRIS storage path is rejected",async()=>{
 await assert.rejects(()=>resolvePosPaymentPolicy("tenant-1","qris",{resolveTenantAccountType:async()=>"reseller",resolveHqPaymentInstructions:async()=>({...qris,qr_storage_path:"tenant-1/../../private.png"})}),{code:"POS_HQ_PAYMENT_CONFIG_INVALID"});
});
test("Midtrans is no longer an accepted POS payment method",async()=>{
 await assert.rejects(()=>resolvePosPaymentPolicy("tenant-1","midtrans",{resolveTenantAccountType:async()=>"standard"}),{code:"POS_PAYMENT_METHOD_INVALID"});
});
