/** Atomic Supabase RPC adapters for D02-F01..F13 POS and Order workflows. */
import { resolvePosPaymentPolicy } from "./pos-payment-policy.mjs";
const required=(v,k)=>{if(typeof v!=="string"||!v.trim())throw Object.assign(new Error(k+" is required"),{code:"POS_RPC_INPUT_REQUIRED"});return v.trim();};
const rpcClient=client=>{if(typeof client?.rpc!=="function")throw Object.assign(new Error("Supabase RPC client required"),{code:"POS_RPC_CLIENT_REQUIRED"});return client;};
const unwrap=(r,code)=>{if(r?.error){const e=new Error(r.error.message||"POS workflow RPC failed");e.code=r.error.code||code;throw e;}return r?.data??null;};
export function createSupabasePosWorkflowAdapter(client,options={}){
 const db=rpcClient(client),verify=options.verifyProviderSignature;
 const call=async(name,args,code)=>unwrap(await db.rpc(name,args),code);
 const invoke=async(name,body,code)=>{
  if(typeof db.functions?.invoke!=="function")throw Object.assign(new Error("Supabase Edge Function client required"),{code:"POS_EDGE_FUNCTION_CLIENT_REQUIRED"});
  const result=await db.functions.invoke(name,{body});
  if(result?.error){const e=new Error(result.error.message||"POS Edge Function failed");e.code=result.error.code||code;throw e;}
  return result?.data??null;
 };
 return Object.freeze({
  resolveTenantAccountType:async tenantId=>{
   const {data,error}=await db.from("tenants").select("account_type").eq("id",required(tenantId,"tenantId")).maybeSingle();
   if(error||!["standard","reseller"].includes(data?.account_type))throw Object.assign(new Error("Tenant account type is unavailable or unsupported; payment is denied"),{code:"POS_ACCOUNT_TYPE_LOOKUP_FAILED"});
   return data.account_type;
  },
  openShiftAtomically:i=>call("pos_open_shift_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_opening_cash_idr:i.openingCashIdr},"POS_SHIFT_OPEN_RPC_FAILED"),
  closeShiftAtomically:i=>call("pos_close_shift_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_shift_id:required(i.shiftId,"shiftId"),p_counted_cash_idr:i.countedCashIdr,p_reason:required(i.reason,"reason")},"POS_SHIFT_CLOSE_RPC_FAILED"),
  checkoutPosCartAtomically:async i=>{
   const tenantId=required(i.tenantId,"tenantId"),branchId=required(i.branchId,"branchId"),actorId=required(i.actorId,"actorId");
   const shiftId=required(i.shiftId,"shiftId"),idempotencyKey=required(i.idempotencyKey,"idempotencyKey");
   if(!["cash","bank_transfer","qris"].includes(i.paymentMethod))throw Object.assign(new Error("POS supports cash, HQ bank transfer, and HQ static QRIS only."),{code:"POS_PAYMENT_METHOD_DISABLED"});
   const {data:branch,error:branchError}=await db.from("branches").select("id").eq("id",branchId).eq("tenant_id",tenantId).maybeSingle();
   if(branchError||!branch)throw Object.assign(new Error("POS branch is outside tenant scope"),{code:"POS_BRANCH_SCOPE_DENIED"});
   if(i.paymentMethod==="split"||i.tenders?.length)throw Object.assign(new Error("Split tender requires verified provider events and the atomic tender allocation workflow."),{code:"POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED"});
   let manualPaymentPolicy=null;
   if(["bank_transfer","qris"].includes(i.paymentMethod)) manualPaymentPolicy=await resolvePosPaymentPolicy(tenantId,i.paymentMethod,{
    resolveTenantAccountType:async id=>{const {data,error}=await db.from("tenants").select("account_type").eq("id",id).maybeSingle();if(error||!["standard","reseller"].includes(data?.account_type))throw Object.assign(new Error("Tenant account type is unavailable or unsupported; payment is denied"),{code:"POS_ACCOUNT_TYPE_LOOKUP_FAILED"});return data.account_type;},
    resolveHqPaymentInstructions:options.resolveHqPaymentInstructions
   });
   const pItems=i.items.map(x=>({slug:x.slug,quantity:String(x.quantity),modifiers:x.modifiers,substitutions:x.substitutions}));
   const sale=await call("erp_create_pos_sale_idempotent",{p_branch_id:branchId,p_shift_id:shiftId,p_items:pItems,p_payment_method:i.paymentMethod,p_discount_idr:i.discountIdr,p_customer_reference:i.customerReference,p_notes:i.notes,p_actor_user_id:actorId,p_idempotency_key:idempotencyKey},"POS_CART_CHECKOUT_RPC_FAILED");
   const saleId=required(sale?.sale_id??sale?.saleId,"sale_id");
   const {data:row,error:readError}=await db.from("pos_sales").select("id,branch_id,total_idr,payment_status").eq("id",saleId).eq("branch_id",branchId).maybeSingle();
   if(readError||!row)throw Object.assign(new Error("Created sale could not be verified in branch scope"),{code:"POS_CART_SALE_READBACK_FAILED"});
   let paymentIntent=null,tender=null;
   if(i.paymentMethod==="cash"){
    tender=await call("pos_record_tender_atomic",{p_tenant_id:tenantId,p_branch_id:branchId,p_actor_user_id:actorId,p_sale_id:saleId,
     p_idempotency_key:idempotencyKey.slice(0,110)+"-tender",p_payment_method:"cash",p_amount_idr:Number(row.total_idr),
     p_provider_event_id:null,p_manual_approval_id:null,p_manual_approved_by:null,p_reference:null},"POS_TENDER_RPC_FAILED");
   }
   if(i.paymentMethod==="midtrans"){
    const paymentKey=idempotencyKey.slice(0,108)+"-payment";
    paymentIntent=await call("pos_create_payment_intent_atomic",{p_tenant_id:tenantId,p_branch_id:branchId,p_actor_user_id:actorId,p_sale_id:saleId,p_idempotency_key:paymentKey,p_payment_method:"midtrans",p_provider_id:"midtrans"},"POS_PAYMENT_INTENT_RPC_FAILED");
    const snap=await invoke("pos-midtrans-payment",{tenant_id:tenantId,branch_id:branchId,sale_id:saleId,idempotency_key:paymentKey},"POS_MIDTRANS_SNAP_FUNCTION_FAILED");
    paymentIntent={...paymentIntent,snap:snap?.snap??null,clientKey:snap?.clientKey??null};
   }
   const paymentStatus=tender?.paymentStatus??row.payment_status;
   let receiptId=null,receiptImmutable=false;
   if(paymentStatus==="paid"){
    const receipt=await call("erp_get_pos_receipt",{p_branch_id:branchId,p_sale_id:saleId,p_actor_user_id:actorId},"POS_CART_RECEIPT_RPC_FAILED");
    receiptId=receipt?.receipt_id??null;receiptImmutable=Boolean(receiptId&&receipt?.snapshot&&receipt?.receipt_version);
   }
   return {tenantId,branchId,saleId,totalIdr:Number(row.total_idr),paymentStatus,
    receiptId,receiptImmutable,paymentIntent,tender,manualPaymentInstructions:manualPaymentPolicy?.instructions??null,
    transactionCode:sale?.transaction_code??null,idempotentReplay:sale?.idempotent_replay===true};
  },
  createPosOrderAtomically:async i=>{
   if(i.paymentMethod==="split"||Array.isArray(i.tenders)&&i.tenders.length)throw Object.assign(new Error("Split tender requires verified provider events and the atomic tender allocation workflow."),{code:"POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED"});
   const tenantId=required(i.tenantId,"tenantId");
   if(!["cash","bank_transfer","qris"].includes(i.paymentMethod))throw Object.assign(new Error("POS supports cash, HQ bank transfer, and HQ static QRIS only."),{code:"POS_PAYMENT_METHOD_DISABLED"});
   let manualPaymentPolicy=null;
   if(["bank_transfer","qris"].includes(i.paymentMethod)) manualPaymentPolicy=await resolvePosPaymentPolicy(tenantId,i.paymentMethod,{
    resolveTenantAccountType:async id=>{const {data,error}=await db.from("tenants").select("account_type").eq("id",id).maybeSingle();if(error||!["standard","reseller"].includes(data?.account_type))throw Object.assign(new Error("Tenant account type is unavailable or unsupported; payment is denied"),{code:"POS_ACCOUNT_TYPE_LOOKUP_FAILED"});return data.account_type;},
    resolveHqPaymentInstructions:options.resolveHqPaymentInstructions
   });
   const result=await call("pos_create_order_with_fulfillment_atomic",{
    p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),
    p_actor_user_id:required(i.actorId,"actorId"),p_shift_id:required(i.shiftId,"shiftId"),
    p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_fulfillment:{
     order_type:i.fulfillment.orderType,table_code:i.fulfillment.tableId??null,pickup_at:i.fulfillment.pickupAt??null,
     delivery_address:i.fulfillment.deliveryAddress??null,delivery_area_id:i.fulfillment.deliveryAreaId??null
    },p_items:i.items,
    p_payment_method:required(i.paymentMethod,"paymentMethod"),p_discount_idr:i.discountIdr??0,
    p_customer_reference:i.customerReference??null,p_notes:i.notes??null,p_tenders:i.tenders??null
   },"POS_ORDER_CREATE_RPC_FAILED");
   const saleId=required(result?.sale_id,"sale_id");
   let paymentIntent=null,tender=null;
   if(i.paymentMethod==="cash"){
    tender=await call("pos_record_tender_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),
     p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:saleId,p_idempotency_key:required(i.idempotencyKey,"idempotencyKey").slice(0,110)+"-tender",
     p_payment_method:"cash",p_amount_idr:Number(result?.total_idr),p_provider_event_id:null,p_manual_approval_id:null,p_manual_approved_by:null,p_reference:null},"POS_TENDER_RPC_FAILED");
   }
   if(i.paymentMethod==="midtrans"){
    const paymentKey=required(i.idempotencyKey,"idempotencyKey").slice(0,108)+"-payment";
    paymentIntent=await call("pos_create_payment_intent_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:saleId,p_idempotency_key:paymentKey,p_payment_method:"midtrans",p_provider_id:"midtrans"},"POS_PAYMENT_INTENT_RPC_FAILED");
    const snap=await invoke("pos-midtrans-payment",{tenant_id:i.tenantId,branch_id:i.branchId,sale_id:saleId,idempotency_key:paymentKey},"POS_MIDTRANS_SNAP_FUNCTION_FAILED");
    paymentIntent={...paymentIntent,snap:snap?.snap??null,clientKey:snap?.clientKey??null};
   }
   return {tenantId:i.tenantId,branchId:i.branchId,orderId:result?.order_id,fulfillmentId:result?.fulfillment_id,
    orderType:result?.order_type,paymentStatus:result?.payment_status,fulfillmentStatus:result?.fulfillment_status,
    saleId,transactionCode:result?.transaction_code,totalIdr:result?.total_idr,paymentIntent,tender,
    manualPaymentInstructions:manualPaymentPolicy?.instructions??null,idempotentReplay:result?.idempotent_replay===true};
  },
  createMidtransSnapTransaction:i=>invoke("pos-midtrans-payment",{tenant_id:required(i.tenantId,"tenantId"),branch_id:required(i.branchId,"branchId"),sale_id:required(i.saleId,"saleId"),idempotency_key:required(i.idempotencyKey,"idempotencyKey")},"POS_MIDTRANS_SNAP_FUNCTION_FAILED"),
  createPaymentIntentAtomically:i=>call("pos_create_payment_intent_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:required(i.saleId,"saleId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_payment_method:i.paymentMethod,p_provider_id:i.providerId},"POS_PAYMENT_INTENT_RPC_FAILED"),
  recordTenderAtomically:i=>{
   if(["bank_transfer","qris"].includes(i.paymentMethod)&&(!i.manualApprovalId||!i.manualApprovedBy))throw Object.assign(new Error("Manual bank transfer/QRIS tender requires a recorded HQ approval."),{code:"POS_MANUAL_PAYMENT_APPROVAL_REQUIRED"});
   return call("pos_record_tender_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:required(i.saleId,"saleId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_payment_method:i.paymentMethod,p_amount_idr:i.amountIdr,p_provider_event_id:i.verifiedProviderEventId,p_manual_approval_id:i.manualApprovalId,p_manual_approved_by:i.manualApprovedBy,p_reference:i.reference},"POS_TENDER_RPC_FAILED");
  },
  verifyProviderSignature:async i=>{if(typeof verify!=="function")throw Object.assign(new Error("Provider signature verifier is not configured"),{code:"POS_PROVIDER_VERIFIER_REQUIRED"});return verify(i);},
  resolvePaymentIntent:async i=>{
   const {data,error}=await db.from("pos_payment_intents").select("id,tenant_id,branch_id,sale_id,provider_order_id,amount_idr,status")
    .eq("tenant_id",required(i.tenantId,"tenantId")).eq("branch_id",required(i.branchId,"branchId")).eq("sale_id",required(i.saleId,"saleId")).maybeSingle();
   if(error||!data)throw Object.assign(new Error("Midtrans payment intent was not found"),{code:"POS_PAYMENT_INTENT_NOT_FOUND"});
   return {intentId:data.id,tenantId:data.tenant_id,branchId:data.branch_id,saleId:data.sale_id,providerOrderId:data.provider_order_id,amountIdr:Number(data.amount_idr),status:data.status};
  },
  submitManualPaymentAtomically:i=>call("pos_submit_manual_payment_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:required(i.saleId,"saleId"),p_payment_method:i.paymentMethod,p_amount_idr:i.amountIdr,p_reference:required(i.reference,"reference"),p_proof_storage_path:required(i.proofStoragePath,"proofStoragePath"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey")},"POS_MANUAL_PAYMENT_SUBMIT_RPC_FAILED"),
  decideManualPaymentAtomically:i=>call("pos_decide_manual_payment_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_submission_id:required(i.submissionId,"submissionId"),p_decision:i.decision,p_reason:required(i.reason,"reason")},"POS_MANUAL_PAYMENT_DECISION_RPC_FAILED"),
  applyVerifiedProviderEventAtomically:i=>call("pos_apply_provider_event_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_provider_id:required(i.providerId,"providerId"),p_event_id:required(i.eventId,"eventId"),p_timestamp:i.timestamp,p_signature_verified:i.signatureVerified,p_payload_hash:i.payloadHash,p_sale_id:required(i.saleId,"saleId"),p_amount_idr:i.amountIdr,p_provider_order_id:required(i.providerOrderId,"providerOrderId"),p_provider_transaction_id:required(i.providerTransactionId,"providerTransactionId"),p_transaction_status:required(i.transactionStatus,"transactionStatus"),p_status_code:required(i.statusCode,"statusCode"),p_fraud_status:i.fraudStatus??null},"POS_PROVIDER_EVENT_RPC_FAILED"),
  reconcileSettlementAtomically:i=>call("pos_reconcile_settlement_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_actor_user_id:required(i.actorId,"actorId"),p_settlement_id:required(i.settlementId,"settlementId"),p_items:i.items},"POS_SETTLEMENT_RPC_FAILED"),
  requestRefundAtomically:i=>call("pos_request_refund_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:required(i.saleId,"saleId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_amount_idr:i.amountIdr,p_reason:required(i.reason,"reason"),p_items:i.items},"POS_REFUND_REQUEST_RPC_FAILED"),
  decideRefundAtomically:i=>call("pos_decide_refund_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_refund_id:required(i.refundId,"refundId"),p_decision:i.decision,p_reason:required(i.reason,"reason"),p_expected_version:i.expectedVersion},"POS_REFUND_DECISION_RPC_FAILED"),
  processRefundAndCompensationsAtomically:i=>call("pos_process_refund_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_refund_id:required(i.refundId,"refundId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_provider_reference:required(i.providerReference,"providerReference")},"POS_REFUND_PROCESS_RPC_FAILED"),
  voidUnpaidSaleAtomically:i=>call("pos_void_sale_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_sale_id:required(i.saleId,"saleId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_reason:required(i.reason,"reason")},"POS_SALE_VOID_RPC_FAILED"),
  recordCashMovementAtomically:i=>call("pos_record_cash_movement_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_shift_id:required(i.shiftId,"shiftId"),p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_movement_type:i.movementType,p_amount_idr:i.amountIdr,p_reason:required(i.reason,"reason")},"POS_CASH_MOVEMENT_RPC_FAILED"),
  reconcileCashDrawerAtomically:i=>call("pos_reconcile_cash_drawer_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_shift_id:required(i.shiftId,"shiftId"),p_counted_cash_idr:i.countedCashIdr,p_reason:required(i.reason,"reason")},"POS_CASH_RECONCILIATION_RPC_FAILED"),
  transitionOrderStateAtomically:i=>call("pos_transition_order_state_atomic",{p_tenant_id:required(i.tenantId,"tenantId"),p_branch_id:required(i.branchId,"branchId"),p_actor_user_id:required(i.actorId,"actorId"),p_order_id:required(i.orderId,"orderId"),p_domain:i.domain,p_next_status:i.nextStatus,p_expected_version:i.expectedVersion,p_idempotency_key:required(i.idempotencyKey,"idempotencyKey"),p_payment_evidence_type:i.paymentEvidenceType,p_handover_acknowledgement:i.handoverAcknowledgement,p_reason:i.reason},"ORDER_STATE_RPC_FAILED"),
 });
}
