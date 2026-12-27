const required=(value,name)=>{
  if(typeof value!=="string"||!value.trim())throw Object.assign(new Error(name+" is required"),{code:"PROCUREMENT_SETTLEMENT_INPUT_REQUIRED"});
  return value.trim();
};
export function createSupabaseProcurementSettlementAdapter(client){
  if(typeof client?.functions?.invoke!=="function")throw Object.assign(new Error("Authenticated Supabase Edge Function client required"),{code:"PROCUREMENT_SETTLEMENT_EDGE_CLIENT_REQUIRED"});
  return Object.freeze({
    reconcileSupplierPaymentWithProof:async input=>{
      if(!(input?.proof instanceof Blob))throw Object.assign(new Error("Settlement proof file is required"),{code:"PROCUREMENT_SETTLEMENT_PROOF_REQUIRED"});
      const amount=Number(input.confirmedAmountIdr);
      if(!Number.isSafeInteger(amount)||amount<=0)throw Object.assign(new Error("Confirmed settlement amount must be a positive integer"),{code:"PROCUREMENT_SETTLEMENT_AMOUNT_INVALID"});
      const form=new FormData();
      form.set("payment_id",required(input.paymentId,"paymentId"));
      form.set("idempotency_key",required(input.idempotencyKey,"idempotencyKey"));
      form.set("confirmed_amount_idr",String(amount));
      form.set("confirmed_provider_reference",required(input.confirmedProviderReference,"confirmedProviderReference"));
      form.set("proof",input.proof,input.fileName||"settlement-proof");
      const response=await client.functions.invoke("procurement-settlement-byte-verify",{body:form});
      if(response?.error){
        const error=new Error(response.error.message||"Supplier settlement proof verification failed");
        error.code=response.error.code||"PROCUREMENT_SETTLEMENT_VERIFY_FAILED";
        throw error;
      }
      if(!response?.data?.ok||!response.data.settlement||!response.data.evidence?.sha256)
        throw Object.assign(new Error("Supplier settlement verification response is incomplete"),{code:"PROCUREMENT_SETTLEMENT_VERIFY_FAILED"});
      return response.data;
    },
  });
}
