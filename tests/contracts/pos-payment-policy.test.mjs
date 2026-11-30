import test from "node:test";
import assert from "node:assert/strict";
import { resolvePosPaymentPolicy } from "../../src/pos-payment-policy.mjs";
const bank={source:"hq",active:true,method:"bank_transfer",bank_name:"Bank D’Lice",account_name:"PT D’Lice Indonesia",account_number:"1234567890"};
const qris={source:"hq",active:true,method:"qris",qr_storage_path:"hq-payment-methods/dlice-static.png"};
for(const accountType of ["standard","reseller"]){
 test("HQ bank transfer policy applies to "+accountType,async()=>{const p=await resolvePosPaymentPolicy("t1","bank_transfer",{resolveTenantAccountType:async() => accountType,resolveHqPaymentInstructions:async()=>bank});assert.equal(p.accountType,accountType);assert.equal(p.instructions.source,"hq");assert.equal(p.instructions.accountNumber,"1234567890");});
 test("HQ static QRIS policy applies to "+accountType,async()=>{const p=await resolvePosPaymentPolicy("t1","qris",{resolveTenantAccountType:async()=>accountType,resolveHqPaymentInstructions:async()=>qris});assert.equal(p.instructions.qrStoragePath,"hq-payment-methods/dlice-static.png");});
}
test("missing HQ resolver fails closed",async()=>assert.rejects(()=>resolvePosPaymentPolicy("t1","qris",{resolveTenantAccountType:async()=>"standard"}),{code:"POS_HQ_PAYMENT_RESOLVER_REQUIRED"}));
test("tenant-owned payment destination is rejected",async()=>assert.rejects(()=>resolvePosPaymentPolicy("t1","bank_transfer",{resolveTenantAccountType:async()=>"reseller",resolveHqPaymentInstructions:async()=>({...bank,source:"tenant"})}),{code:"POS_HQ_PAYMENT_CONFIG_UNAVAILABLE"}));
test("QRIS asset outside HQ namespace is rejected",async()=>assert.rejects(()=>resolvePosPaymentPolicy("t1","qris",{resolveTenantAccountType:async()=>"standard",resolveHqPaymentInstructions:async()=>({...qris,qr_storage_path:"tenant-a/private.png"})}),{code:"POS_HQ_PAYMENT_CONFIG_INVALID"}));
test("Midtrans is not an accepted POS payment method",async()=>assert.rejects(()=>resolvePosPaymentPolicy("t1","midtrans",{resolveTenantAccountType:async()=>"standard"}),{code:"POS_PAYMENT_METHOD_DISABLED"}));
