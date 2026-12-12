import test from "node:test";
import assert from "node:assert/strict";
import { createSupabaseProcurementSettlementAdapter } from "../../src/supabase-procurement-settlement-adapter.mjs";

test("supplier settlement proof uses authenticated Edge multipart upload, not browser RPC",async()=>{
  const calls=[];
  const adapter=createSupabaseProcurementSettlementAdapter({
    functions:{invoke:async(name,options)=>{
      calls.push({name,body:options.body});
      return {data:{ok:true,settlement:{status:"reconciled"},evidence:{sha256:"a".repeat(64)}},error:null};
    }},
    rpc:async()=>{throw new Error("browser RPC must not be used");},
  });
  const proof=new Blob(["%PDF-1.7 bank statement"],{type:"application/pdf"});
  const result=await adapter.reconcileSupplierPaymentWithProof({
    paymentId:"payment-1",idempotencyKey:"settlement_20261212",
    confirmedAmountIdr:125000,confirmedProviderReference:"BANK-REF-125",
    proof,fileName:"bank-advice.pdf",
  });
  assert.equal(result.settlement.status,"reconciled");
  assert.equal(calls.length,1);
  assert.equal(calls[0].name,"procurement-settlement-byte-verify");
  assert.equal(calls[0].body.get("payment_id"),"payment-1");
  assert.equal(calls[0].body.get("idempotency_key"),"settlement_20261212");
  assert.equal(calls[0].body.get("confirmed_amount_idr"),"125000");
  assert.equal(calls[0].body.get("confirmed_provider_reference"),"BANK-REF-125");
  assert.equal(calls[0].body.get("proof").type,"application/pdf");
  assert.equal(calls[0].body.has("tenant_id"),false);
  assert.equal(calls[0].body.has("actor_user_id"),false);
});

test("supplier settlement adapter rejects missing proof and invalid amount",async()=>{
  const adapter=createSupabaseProcurementSettlementAdapter({functions:{invoke:async()=>({data:null,error:null})}});
  await assert.rejects(()=>adapter.reconcileSupplierPaymentWithProof({
    paymentId:"p",idempotencyKey:"settlement_20261212",confirmedAmountIdr:100,
    confirmedProviderReference:"ref",
  }),{code:"PROCUREMENT_SETTLEMENT_PROOF_REQUIRED"});
  await assert.rejects(()=>adapter.reconcileSupplierPaymentWithProof({
    paymentId:"p",idempotencyKey:"settlement_20261212",confirmedAmountIdr:0,
    confirmedProviderReference:"ref",proof:new Blob(["x"]),
  }),{code:"PROCUREMENT_SETTLEMENT_AMOUNT_INVALID"});
});

test("supplier settlement adapter preserves Edge authorization failures",async()=>{
  const adapter=createSupabaseProcurementSettlementAdapter({
    functions:{invoke:async()=>({data:null,error:{code:"42501",message:"forbidden"}})},
  });
  await assert.rejects(()=>adapter.reconcileSupplierPaymentWithProof({
    paymentId:"p",idempotencyKey:"settlement_20261212",confirmedAmountIdr:100,
    confirmedProviderReference:"ref",proof:new Blob(["%PDF-1.7"]),
  }),{code:"42501"});
});
