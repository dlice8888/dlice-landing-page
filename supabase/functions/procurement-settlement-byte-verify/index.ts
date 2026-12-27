import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";
import { readBoundedSettlementProof, verifySettlementProofBytes } from "./proof-validation.ts";

const BUCKET="dlice-supplier-invoice-proofs";
const MAX_REQUEST_BYTES=5*1024*1024+64*1024;
const UUID_RE=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const allowedOrigins=new Set((Deno.env.get("DLICE_ALLOWED_ORIGINS")??"")
  .split(",").map(value=>value.trim()).filter(value=>/^https:\/\/[a-z0-9.-]+(?::\d+)?$/.test(value)));
const corsHeaders=(origin:string|null)=>({
  ...(origin&&allowedOrigins.has(origin)?{"Access-Control-Allow-Origin":origin}:{}),
  "Access-Control-Allow-Headers":"authorization, apikey, content-type, x-requested-with",
  "Access-Control-Allow-Methods":"POST, OPTIONS",
  "Vary":"Origin",
});
const json=(body:unknown,status=200,origin:string|null=null)=>new Response(JSON.stringify(body),{
  status,headers:{...corsHeaders(origin),"content-type":"application/json; charset=utf-8","cache-control":"no-store"},
});
const text=(value:FormDataEntryValue|null,max:number)=>typeof value==="string"?value.trim().slice(0,max):"";
const today=()=>new Date().toISOString().slice(0,10);
async function readBoundedRequestBody(stream:ReadableStream<Uint8Array>):Promise<Uint8Array>{
  const reader=stream.getReader(),chunks:Uint8Array[]=[];let total=0;
  try{while(true){const {done,value}=await reader.read();if(done)break;total+=value.byteLength;
    if(total>MAX_REQUEST_BYTES){await reader.cancel();throw new Error("REQUEST_TOO_LARGE");}
    chunks.push(value);
  }}finally{reader.releaseLock();}
  const body=new Uint8Array(total);let offset=0;
  for(const chunk of chunks){body.set(chunk,offset);offset+=chunk.byteLength;}
  return body;
}

Deno.serve(async(request:Request)=>{
  const origin=request.headers.get("origin");
  if(origin&&!allowedOrigins.has(origin))return json({error:"ORIGIN_NOT_ALLOWED"},403,origin);
  if(request.method==="OPTIONS")return new Response(null,{status:204,headers:corsHeaders(origin)});
  if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405,origin);
  const contentLength=Number(request.headers.get("content-length")??"0");
  if(Number.isFinite(contentLength)&&contentLength>MAX_REQUEST_BYTES)return json({error:"REQUEST_TOO_LARGE"},413,origin);

  const supabaseUrl=Deno.env.get("SUPABASE_URL");
  const anonKey=Deno.env.get("SUPABASE_ANON_KEY");
  const secretKeysRaw=Deno.env.get("SUPABASE_SECRET_KEYS");
  const serviceRoleKey=secretKeysRaw?JSON.parse(secretKeysRaw)["default"]:Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!supabaseUrl||!anonKey||!serviceRoleKey)return json({error:"SERVER_CONFIGURATION_MISSING"},500,origin);

  const authorization=request.headers.get("authorization")??"";
  const tokenMatch=authorization.match(/^Bearer\s+(.+)$/i);
  if(!tokenMatch)return json({error:"AUTHENTICATION_REQUIRED"},401,origin);
  const authResponse=await fetch(`${supabaseUrl}/auth/v1/user`,{
    headers:{apikey:anonKey,authorization:`Bearer ${tokenMatch[1]}`},
  });
  if(!authResponse.ok)return json({error:"AUTHENTICATION_INVALID"},401,origin);
  const authUser:unknown=await authResponse.json();
  if(typeof authUser!=="object"||authUser===null||!("id" in authUser)||
     typeof (authUser as {id:unknown}).id!=="string"||!UUID_RE.test((authUser as {id:string}).id))
    return json({error:"AUTHENTICATION_INVALID"},401,origin);
  const actorId=(authUser as {id:string}).id;
  const admin=createClient(supabaseUrl,serviceRoleKey,{auth:{persistSession:false,autoRefreshToken:false}});

  let form:FormData;
  try{
    if(!request.body)return json({error:"INVALID_MULTIPART_FORM"},400,origin);
    const boundedBody=await readBoundedRequestBody(request.body);
    const boundedHeaders=new Headers(request.headers);
    boundedHeaders.delete("content-length");
    const requestBody=new ArrayBuffer(boundedBody.byteLength);
    new Uint8Array(requestBody).set(boundedBody);
    const boundedRequest=new Request(request.url,{method:"POST",headers:boundedHeaders,body:requestBody});
    form=await boundedRequest.formData();
  }catch(error){
    return json({error:error instanceof Error?error.message:"INVALID_MULTIPART_FORM"},413,origin);
  }
  const paymentId=text(form.get("payment_id"),64);
  const idempotencyKey=text(form.get("idempotency_key"),120);
  const confirmedAmountText=text(form.get("confirmed_amount_idr"),24);
  const confirmedAmount=Number(confirmedAmountText);
  const confirmedReference=text(form.get("confirmed_provider_reference"),180);
  const proof=form.get("proof");
  if(!UUID_RE.test(paymentId)||!/^\\d{1,15}$/.test(confirmedAmountText)||!/^[A-Za-z0-9_-]{8,120}$/.test(idempotencyKey)||
     !/^\\d{1,15}$/.test(confirmedAmountText)||!Number.isSafeInteger(confirmedAmount)||confirmedAmount<=0||
     !confirmedReference||!(proof instanceof File))
    return json({error:"INVALID_SETTLEMENT_REQUEST"},422,origin);
  if(proof.size<1||proof.size>5*1024*1024)return json({error:"SETTLEMENT_PROOF_SIZE_INVALID"},413,origin);

  // Resolve all business scope from the payment record, never from caller-supplied tenant/branch IDs.
  const {data:payment,error:paymentError}=await admin.from("procurement_supplier_payments")
    .select("id,tenant_id,branch_id,invoice_id,ap_posting_id,amount_idr,provider_reference,status,executed_by")
    .eq("id",paymentId).maybeSingle();
  if(paymentError||!payment)return json({error:"SUPPLIER_PAYMENT_NOT_FOUND"},404,origin);
  if(payment.status!=="executed")return json({error:"EXECUTED_SUPPLIER_PAYMENT_REQUIRED"},409,origin);

  const [{data:invoice,error:invoiceError},{data:posting,error:postingError},{data:memberships,error:membershipError}]=await Promise.all([
    admin.from("procurement_supplier_invoices").select("status,approved_by,total_idr")
      .eq("tenant_id",payment.tenant_id).eq("id",payment.invoice_id).maybeSingle(),
    admin.from("procurement_ap_postings").select("status,branch_id,amount_idr,prepared_by,posted_by")
      .eq("tenant_id",payment.tenant_id).eq("id",payment.ap_posting_id).maybeSingle(),
    admin.from("tenant_memberships").select("role,permissions,status")
      .eq("tenant_id",payment.tenant_id).eq("user_id",actorId),
  ]);
  if(invoiceError||postingError||membershipError)return json({error:"SETTLEMENT_AUTHORIZATION_CHECK_UNAVAILABLE"},503,origin);
  // A retry after a committed settlement sees invoice.status='paid'. Permit that
  // state through to the RPC, which only returns a replay for the exact same
  // payment, actor, evidence object and idempotency key; all other attempts fail closed.
  if(!invoice||!posting||!["posted","paid"].includes(invoice.status)||posting.status!=="posted"||
     posting.branch_id!==payment.branch_id||posting.amount_idr!==payment.amount_idr||
     invoice.total_idr!==payment.amount_idr)return json({error:"SUPPLIER_PAYMENT_AP_SCOPE_MISMATCH"},409,origin);

  const activeFinance=(memberships??[]).some((m:any)=>m.status==="active"&&
    Array.isArray(m.permissions)&&(m.permissions.includes("finance")||m.permissions.includes("*")));
  if(!activeFinance)return json({error:"SUPPLIER_SETTLEMENT_FINANCE_PERMISSION_REQUIRED"},403,origin);
  const ownerAdmin=(memberships??[]).some((m:any)=>m.status==="active"&&
    ["tenant_owner","tenant_admin"].includes(m.role));
  if(!ownerAdmin){
    const {data:assignments,error:assignmentError}=await admin.from("branch_assignments")
      .select("id,job_positions!inner(code,is_active)")
      .eq("branch_id",payment.branch_id).eq("user_id",actorId).eq("employment_status","active")
      .lte("starts_on",today()).or(`ends_on.is.null,ends_on.gte.${today()}`);
    if(assignmentError)return json({error:"SETTLEMENT_ASSIGNMENT_CHECK_UNAVAILABLE"},503,origin);
    const authorized=(assignments??[]).some((a:any)=>["finance_controller","finance_clerk"].includes(a.job_positions?.code)&&a.job_positions?.is_active===true);
    if(!authorized)return json({error:"SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED"},403,origin);
  }
  if(actorId===payment.executed_by||actorId===invoice.approved_by||
     actorId===posting.prepared_by||actorId===posting.posted_by)
    return json({error:"INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED"},403,origin);

  let bytes:Uint8Array;
  try{bytes=await readBoundedSettlementProof(proof.stream());}
  catch(error){return json({error:error instanceof Error?error.message:"SETTLEMENT_PROOF_READ_FAILED"},413,origin);}
  let verified:{sha256:string;mimeType:string;sizeBytes:number;objectPath:string};
  try{
    verified=await verifySettlementProofBytes(bytes,proof.type,payment.tenant_id,payment.branch_id,idempotencyKey);
  }catch(error){return json({error:error instanceof Error?error.message:"SETTLEMENT_PROOF_INVALID"},422,origin);}

  const storage=admin.storage.from(BUCKET);
  let uploadedHere=false;
  const upload=await storage.upload(verified.objectPath,bytes,{contentType:verified.mimeType,upsert:false});
  if(!upload.error){
    uploadedHere=true;
  }else{
    // An idempotent retry may find the exact object already uploaded. Re-download and
    // re-hash it; never accept a duplicate path whose stored bytes differ.
    const existing=await storage.download(verified.objectPath);
    if(existing.error||!existing.data)return json({error:"SETTLEMENT_PROOF_STORAGE_WRITE_FAILED"},503,origin);
    const existingBytes=new Uint8Array(await existing.data.arrayBuffer());
    let existingVerified;
    try{existingVerified=await verifySettlementProofBytes(existingBytes,existing.data.type,payment.tenant_id,payment.branch_id,idempotencyKey);}
    catch{return json({error:"SETTLEMENT_PROOF_EXISTING_OBJECT_INVALID"},409,origin);}
    if(existingVerified.sha256!==verified.sha256||existingVerified.sizeBytes!==verified.sizeBytes||
       existingVerified.mimeType!==verified.mimeType)
      return json({error:"SETTLEMENT_PROOF_OBJECT_CONFLICT"},409,origin);
  }

  const {data:settlement,error:settlementError}=await admin.rpc("procurement_reconcile_supplier_payment_verified",{
    p_payment_id:paymentId,
    p_confirmed_amount_idr:confirmedAmount,
    p_confirmed_provider_reference:confirmedReference,
    p_evidence_sha256:verified.sha256,
    p_evidence_object_path:verified.objectPath,
    p_evidence_mime_type:verified.mimeType,
    p_evidence_size_bytes:verified.sizeBytes,
    p_idempotency_key:idempotencyKey,
    p_actor_user_id:actorId,
  });
  if(settlementError||!settlement){
    const sqlState=typeof settlementError?.code==="string"?settlementError.code:"";
    // Only delete an object after a deterministic SQL rejection. A transport or
    // PostgREST failure may occur after the database committed; deleting then
    // would leave a settlement row pointing at missing evidence. Retain the
    // content-addressed object so the same idempotency key can safely retry.
    if(uploadedHere&&/^[0-9A-Z]{5}$/.test(sqlState)){
      const cleanup=await storage.remove([verified.objectPath]);
      if(cleanup.error)console.error("settlement_proof_cleanup_failed",{code:cleanup.error.name??"STORAGE_REMOVE_FAILED"});
    }else if(uploadedHere){
      console.error("settlement_proof_cleanup_deferred",{reason:"database_commit_state_unconfirmed"});
    }
    const code=settlementError?.message?.match(/SUPPLIER_[A-Z_]+|INDEPENDENT_[A-Z_]+/)?.[0]
      ??(sqlState?"SUPPLIER_SETTLEMENT_RECONCILIATION_FAILED":"SUPPLIER_SETTLEMENT_RECONCILIATION_UNCONFIRMED");
    const status=sqlState==="42501"?403:sqlState==="23505"?409:sqlState?422:503;
    return json({error:code},status,origin);
  }
  return json({
    ok:true,settlement,
    evidence:{bucket:BUCKET,object_path:verified.objectPath,mime_type:verified.mimeType,
      size_bytes:verified.sizeBytes,sha256:verified.sha256,verification_method:"manual_bank_statement"},
  },200,origin);
});
