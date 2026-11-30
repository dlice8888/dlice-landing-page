import test from "node:test";
import assert from "node:assert/strict";
import { createSupabasePosWorkflowAdapter } from "../../src/supabase-pos-workflow-adapter.mjs";
function fake(){
 const calls=[];
 const db={
  calls,
  from(table){
   return {
    select(){return this;},
    eq(){return this;},
    maybeSingle:async()=>{
     if(table==="tenants")return {data:{account_type:"standard"},error:null};
     if(table==="branches")return {data:{id:"b1"},error:null};
     return {data:{id:"s1",branch_id:"b1",total_idr:125000,payment_status:"pending"},error:null};
    }
   };
  },
  async rpc(name,args){
   calls.push({name,args});
   if(name==="erp_create_pos_sale_idempotent")return {data:{sale_id:"s1",transaction_code:"DLC-20261130-00001"},error:null};
   return {data:{ok:true},error:null};
  }
 };
 return db;
}
const base={tenantId:"t1",branchId:"b1",actorId:"cashier-1",shiftId:"shift-1",idempotencyKey:"manual-1",items:[{slug:"es-buah",quantity:"1",modifiers:[],substitutions:[]}],paymentMethod:"bank_transfer",discountIdr:0};
test("manual checkout returns centrally managed HQ instructions and stays pending",async()=>{
 const db=fake();
 const adapter=createSupabasePosWorkflowAdapter(db,{resolveHqPaymentInstructions:async({tenantId,paymentMethod})=>{
  assert.equal(tenantId,"t1");assert.equal(paymentMethod,"bank_transfer");
  return {source:"hq",active:true,method:"bank_transfer",bank_name:"Bank D’Lice",account_name:"PT D’Lice Indonesia",account_number:"1234567890"};
 }});
 const result=await adapter.checkoutPosCartAtomically(base);
 assert.equal(result.paymentStatus,"pending");assert.equal(result.manualPaymentInstructions.source,"hq");
 assert.equal(result.manualPaymentInstructions.accountNumber,"1234567890");
 assert.equal(db.calls.some(x=>x.name==="pos_record_tender_atomic"),false);
 assert.equal(db.calls.some(x=>x.name==="erp_get_pos_receipt"),false);
});
test("missing HQ instructions prevents sale creation",async()=>{
 const db=fake(),adapter=createSupabasePosWorkflowAdapter(db);
 await assert.rejects(()=>adapter.checkoutPosCartAtomically({...base,paymentMethod:"qris"}),{code:"POS_HQ_PAYMENT_RESOLVER_REQUIRED"});
 assert.equal(db.calls.length,0);
});
test("manual tender requires HQ approval metadata",async()=>{
 const db=fake(),adapter=createSupabasePosWorkflowAdapter(db);
 await assert.rejects(()=>adapter.recordTenderAtomically({...base,saleId:"s1",amountIdr:125000}),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
 assert.equal(db.calls.length,0);
});
test("manual approval decisions accept only approved/rejected",async()=>{
 const db=fake(),adapter=createSupabasePosWorkflowAdapter(db);
 await assert.rejects(()=>adapter.decideManualPaymentAtomically({tenantId:"t1",branchId:"b1",actorId:"hq-1",submissionId:"sub-1",decision:"paid",reason:"bad"}),{code:"POS_MANUAL_PAYMENT_DECISION_INVALID"});
 assert.equal(db.calls.length,0);
});
test("Midtrans cannot be selected at POS checkout",async()=>{
 const db=fake(),adapter=createSupabasePosWorkflowAdapter(db);
 await assert.rejects(()=>adapter.checkoutPosCartAtomically({...base,paymentMethod:"midtrans"}),{code:"POS_PAYMENT_METHOD_DISABLED"});
 assert.equal(db.calls.length,0);
});
