import test from "node:test";
import assert from "node:assert/strict";
import { createSupabasePosWorkflowAdapter } from "../../src/supabase-pos-workflow-adapter.mjs";

function clientForManualCheckout(){
 const calls=[];
 const client={
  calls,
  from(table){return {select(){return this;},eq(){return this;},maybeSingle:async()=>{
   if(table==="tenants")return {data:{account_type:"standard"},error:null};
   if(table==="branches")return {data:{id:"branch-1"},error:null};
   if(table==="pos_sales")return {data:{id:"sale-1",branch_id:"branch-1",total_idr:125000,payment_status:"pending"},error:null};
   return {data:null,error:null};
  }};},
  async rpc(name,args){calls.push({name,args});if(name==="erp_create_pos_sale_idempotent")return {data:{sale_id:"sale-1",transaction_code:"DLC-20261130-00001"},error:null};return {data:{ok:true},error:null};}
 };
 return client;
}
const base={tenantId:"tenant-1",branchId:"branch-1",actorId:"cashier-1",shiftId:"shift-1",idempotencyKey:"manual-checkout-1",items:[{slug:"es-buah",quantity:"1",modifiers:[],substitutions:[]}],discountIdr:0};

test("bank transfer checkout returns only centrally resolved HQ instructions and remains pending",async()=>{
 const client=clientForManualCheckout();
 const adapter=createSupabasePosWorkflowAdapter(client,{resolveHqPaymentInstructions:async({tenantId,paymentMethod})=>{
  assert.equal(tenantId,"tenant-1");assert.equal(paymentMethod,"bank_transfer");
  return {source:"hq",active:true,method:"bank_transfer",bank_name:"Bank D’Lice",account_name:"PT D’Lice Indonesia",account_number:"1234567890"};
 }});
 const result=await adapter.checkoutPosCartAtomically({...base,paymentMethod:"bank_transfer"});
 assert.equal(result.paymentStatus,"pending");
 assert.equal(result.manualPaymentInstructions.source,"hq");
 assert.equal(result.manualPaymentInstructions.accountNumber,"1234567890");
 assert.equal(client.calls.filter(x=>x.name==="pos_record_tender_atomic").length,0);
});

test("QRIS checkout fails closed when HQ configuration resolver is absent",async()=>{
 const client=clientForManualCheckout();
 const adapter=createSupabasePosWorkflowAdapter(client);
 await assert.rejects(()=>adapter.checkoutPosCartAtomically({...base,paymentMethod:"qris"}),{code:"POS_HQ_PAYMENT_RESOLVER_REQUIRED"});
 assert.equal(client.calls.length,0,"sale creation must not happen without HQ payment configuration");
});

test("manual tender cannot be posted without recorded HQ approval",async()=>{
 const adapter=createSupabasePosWorkflowAdapter(clientForManualCheckout());
 await assert.rejects(()=>adapter.recordTenderAtomically({...base,saleId:"sale-1",paymentMethod:"qris",amountIdr:125000}),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
});

test("Midtrans cannot be selected at POS checkout",async()=>{
 const adapter=createSupabasePosWorkflowAdapter(clientForManualCheckout());
 await assert.rejects(()=>adapter.checkoutPosCartAtomically({...base,paymentMethod:"midtrans"}),{code:"POS_PAYMENT_METHOD_DISABLED"});
 assert.equal(adapter!==null,true);
});
