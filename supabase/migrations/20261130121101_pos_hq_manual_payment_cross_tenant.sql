-- POS manual payments: cross-tenant HQ policy, approval and settlement.
-- Midtrans intent creation and Snap attachment are decommissioned; existing intent/event
-- tables and provider-event applier are retained for historical pending transactions/audit.

CREATE OR REPLACE FUNCTION public.enforce_pos_tenant_payment_policy()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_tenant_id uuid;
begin
  select b.tenant_id into v_tenant_id from public.branches b where b.id=new.branch_id;
  if v_tenant_id is null then
    raise exception using errcode='23503',message='POS_TENANT_PAYMENT_POLICY_UNRESOLVED';
  end if;
  if not public.pos_actor_can_access_branch(new.cashier_user_id,v_tenant_id,new.branch_id) then
    raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
  end if;
  if new.payment_method not in ('cash','bank_transfer','qris') then
    raise exception using errcode='22023',message='POS_PAYMENT_METHOD_DISABLED';
  end if;
  if new.payment_method='bank_transfer' and not exists(
    select 1 from public.payment_settings ps where ps.method='bank_transfer' and ps.is_enabled is true
  ) then
    raise exception using errcode='23514',message='POS_HQ_BANK_TRANSFER_NOT_CONFIGURED';
  end if;
  if new.payment_method='qris' and not exists(
    select 1 from public.payment_settings ps join storage.objects so
      on so.bucket_id='dlice-payment-assets' and so.name=ps.qr_storage_path
    where ps.method='dlice_qris' and ps.is_enabled is true and ps.qr_storage_path is not null
      and so.archived_at is null and so.is_delete_marker is false
  ) then
    raise exception using errcode='23514',message='POS_HQ_QRIS_NOT_CONFIGURED';
  end if;
  if new.payment_method <> 'cash' then
    new.payment_status := 'pending';
    new.paid_at := null;
    new.paid_at_source := null;
    new.business_date := null;
    new.business_day_cutoff := null;
    new.business_day_policy_version := null;
  end if;
  return new;
end;
$function$;


CREATE OR REPLACE FUNCTION public.pos_create_order_with_fulfillment_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_shift_id uuid, p_idempotency_key text, p_items jsonb, p_payment_method text, p_discount_idr bigint, p_customer_reference text, p_notes text, p_tenders jsonb, p_fulfillment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_branch public.branches%rowtype;
 v_type text;
 v_table_code text;
 v_pickup_at timestamptz;
 v_delivery_address text;
 v_delivery_area_id text;
 v_fingerprint text;
 v_existing public.pos_sale_fulfillments%rowtype;
 v_sale jsonb;
 v_sale_id uuid;
 v_fulfillment_id uuid:=gen_random_uuid();
 v_event_id uuid:=gen_random_uuid();
 v_inner_key text;
 v_payment_status text;
 v_response jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
 end if;
 if p_payment_method not in ('cash','bank_transfer','qris') then
  raise exception using errcode='22023',message='POS_PAYMENT_METHOD_DISABLED';
 end if;
 if p_payment_method <> 'cash' and p_tenders is not null
    and jsonb_typeof(p_tenders)='array' and jsonb_array_length(p_tenders)>0 then
  raise exception using errcode='42501',message='POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED';
 end if;
 if p_idempotency_key is null or length(trim(p_idempotency_key))<8 or length(p_idempotency_key)>120
  or jsonb_typeof(p_fulfillment)<>'object' then
  raise exception using errcode='22023',message='POS_FULFILLMENT_INPUT_INVALID';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id and status='active' for share;
 if not found then raise exception using errcode='23503',message='POS_BRANCH_NOT_ACTIVE';end if;
 v_type:=p_fulfillment->>'order_type';
 if v_type is null or v_type not in ('dine_in','takeaway','pickup','delivery') then
  raise exception using errcode='22023',message='POS_ORDER_TYPE_INVALID';
 end if;
 v_table_code:=nullif(left(btrim(coalesce(p_fulfillment->>'table_code','')),40),'');
 v_delivery_address:=nullif(left(btrim(coalesce(p_fulfillment->>'delivery_address','')),500),'');
 v_delivery_area_id:=nullif(left(btrim(coalesce(p_fulfillment->>'delivery_area_id','')),80),'');
 if nullif(p_fulfillment->>'pickup_at_local','') is not null then
  v_pickup_at:=(p_fulfillment->>'pickup_at_local')::timestamp without time zone at time zone v_branch.timezone;
 elsif nullif(p_fulfillment->>'pickup_at','') is not null then
  v_pickup_at:=(p_fulfillment->>'pickup_at')::timestamptz;
 end if;
 if v_pickup_at is not null and v_pickup_at<now() then
  raise exception using errcode='22023',message='POS_PICKUP_TIME_IN_PAST';
 end if;
 if (v_type='dine_in' and v_table_code is null) or (v_type<>'dine_in' and v_table_code is not null)
  or (v_type='pickup' and v_pickup_at is null) or (v_type<>'pickup' and v_pickup_at is not null)
  or (v_type='delivery' and (v_delivery_address is null or v_delivery_area_id is null))
  or (v_type<>'delivery' and (v_delivery_address is not null or v_delivery_area_id is not null)) then
  raise exception using errcode='22023',message='POS_ORDER_TYPE_DETAILS_INVALID';
 end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
  'shift_id',p_shift_id,'items',p_items,'payment_method',p_payment_method,'discount_idr',p_discount_idr,
  'customer_reference',p_customer_reference,'notes',p_notes,'tenders',p_tenders,'fulfillment',p_fulfillment)::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_actor_user_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_sale_fulfillments
 where tenant_id=p_tenant_id and actor_user_id=p_actor_user_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='POS_FULFILLMENT_IDEMPOTENCY_PAYLOAD_MISMATCH';
  end if;
  return v_existing.response||jsonb_build_object('idempotent_replay',true);
 end if;
 v_inner_key:='pos-order:'||substr(encode(extensions.digest(p_idempotency_key,'sha256'),'hex'),1,96);
 v_sale:=public.erp_create_pos_sale_idempotent(p_branch_id,p_shift_id,p_items,p_payment_method,p_discount_idr,
  p_customer_reference,p_notes,p_actor_user_id,v_inner_key);
 v_sale_id:=(v_sale->>'sale_id')::uuid;
 if p_payment_method='cash' then
  perform public.pos_record_tender_atomic(
   p_tenant_id=>p_tenant_id,p_branch_id=>p_branch_id,p_actor_user_id=>p_actor_user_id,
   p_sale_id=>v_sale_id,
   p_idempotency_key=>left('cash-'||substr(encode(extensions.digest(p_idempotency_key,'sha256'),'hex'),1,80),120),
   p_payment_method=>'cash',
   p_amount_idr=>(select total_idr from public.pos_sales where id=v_sale_id),
   p_provider_event_id=>null,p_manual_approval_id=>null,p_manual_approved_by=>null,p_reference=>null
  );
 end if;
 select payment_status into v_payment_status from public.pos_sales where id=v_sale_id and branch_id=p_branch_id for update;
 if v_payment_status is null then raise exception using errcode='P0002',message='POS_FULFILLMENT_SALE_NOT_FOUND';end if;
 v_response:=v_sale||jsonb_build_object('order_id',v_sale_id,'sale_id',v_sale_id,'fulfillment_id',v_fulfillment_id,
  'order_type',v_type,'payment_status',v_payment_status,'order_status','received','fulfillment_status','queued',
  'idempotent_replay',false);
 insert into public.pos_sale_fulfillments(id,tenant_id,branch_id,sale_id,actor_user_id,idempotency_key,payload_fingerprint,
  order_type,table_code,pickup_at,delivery_address,delivery_area_id,order_status,fulfillment_status,version,response)
 values(v_fulfillment_id,p_tenant_id,p_branch_id,v_sale_id,p_actor_user_id,p_idempotency_key,v_fingerprint,
  v_type,v_table_code,v_pickup_at,v_delivery_address,v_delivery_area_id,'received','queued',1,v_response);
 insert into public.pos_sale_fulfillment_events(id,tenant_id,branch_id,sale_id,fulfillment_id,actor_user_id,domain,
  previous_status,next_status,version,event_type,metadata)
 values(v_event_id,p_tenant_id,p_branch_id,v_sale_id,v_fulfillment_id,p_actor_user_id,'order',null,'received',1,'created',
  jsonb_build_object('order_type',v_type,'table_code',v_table_code,'pickup_at',v_pickup_at,'delivery_area_id',v_delivery_area_id));
 insert into public.pos_sale_fulfillment_events(tenant_id,branch_id,sale_id,fulfillment_id,actor_user_id,domain,
  previous_status,next_status,version,event_type,metadata)
 values(p_tenant_id,p_branch_id,v_sale_id,v_fulfillment_id,p_actor_user_id,'fulfillment',null,'queued',1,'created','{}'::jsonb);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_order_fulfillment_created','pos_sale_fulfillment',v_fulfillment_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_sale_id,'order_type',v_type));
 return v_response;
end;
$function$;


CREATE OR REPLACE FUNCTION public.pos_submit_manual_payment_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_sale_id uuid, p_payment_method text, p_amount_idr bigint, p_reference text, p_proof_storage_path text, p_idempotency_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_sale public.pos_sales%rowtype; v_existing public.pos_manual_payment_submissions%rowtype; v_fp text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method is null or p_payment_method not in ('bank_transfer','qris') or p_amount_idr is null or p_amount_idr<=0
  or p_reference is null or length(btrim(p_reference)) not between 1 and 120
  or p_proof_storage_path is null or length(btrim(p_proof_storage_path)) not between 1 and 500
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_INPUT_INVALID';
 end if;
 if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not exists(select 1 from storage.objects o where o.bucket_id='dlice-payment-proofs'
   and o.name=btrim(p_proof_storage_path) and o.archived_at is null and o.is_delete_marker=false) then
  raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_PROOF_NOT_FOUND';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status<>'pending' or v_sale.payment_method<>p_payment_method then
  raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_SALE_NOT_PENDING';
 end if;
 if p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_AMOUNT_MISMATCH';end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'method',p_payment_method,'amount',p_amount_idr,'reference',btrim(p_reference),'proof',btrim(p_proof_storage_path))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_manual_payment_submissions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('submissionId',v_existing.id,'tenantId',v_existing.tenant_id,'branchId',v_existing.branch_id,'saleId',v_existing.sale_id,'status','pending','idempotentReplay',true);
 end if;
 insert into public.pos_manual_payment_submissions(tenant_id,branch_id,sale_id,payment_method,amount_idr,external_reference,proof_storage_path,submitted_by,idempotency_key,payload_fingerprint)
 values(p_tenant_id,p_branch_id,p_sale_id,p_payment_method,p_amount_idr,btrim(p_reference),btrim(p_proof_storage_path),p_actor_user_id,btrim(p_idempotency_key),v_fp)
 returning * into v_existing;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_submitted','pos_manual_payment_submission',v_existing.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'method',p_payment_method,'amount_idr',p_amount_idr));
 return jsonb_build_object('submissionId',v_existing.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',p_sale_id,'status','pending','idempotentReplay',false);
end $function$;


CREATE OR REPLACE FUNCTION public.pos_record_tender_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_sale_id uuid, p_idempotency_key text, p_payment_method text, p_amount_idr bigint, p_provider_event_id text, p_manual_approval_id uuid, p_manual_approved_by uuid, p_reference text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_sale public.pos_sales%rowtype; v_submission public.pos_manual_payment_submissions%rowtype;
 v_decision public.pos_manual_payment_decisions%rowtype; v_existing public.pos_tender_idempotency_requests%rowtype;
 v_total bigint; v_fp text; v_tender_id uuid; v_sequence smallint; v_response jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method is null or p_payment_method not in ('cash','bank_transfer','qris') or p_amount_idr is null or p_amount_idr<=0
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_TENDER_INPUT_INVALID';
 end if;
 if p_provider_event_id is not null then raise exception using errcode='22023',message='POS_TENDER_PROVIDER_EVENT_USE_PROVIDER_RPC';end if;
 if p_payment_method='cash' then
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
   raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
  end if;
 else
  -- Manual bank-transfer/QRIS approval is a global HQ action, not a tenant membership action.
  -- Revalidate the approving identity here as defense in depth before allocating its tender.
  if p_manual_approval_id is null or p_manual_approved_by is distinct from p_actor_user_id then
   raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVAL_REQUIRED';
  end if;
  if not exists(
    select 1 from public.admin_profiles ap join auth.users u on u.id=ap.user_id
    where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active is true
      and u.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) and not exists(
    select 1 from public.branch_assignments ba
    join public.job_positions jp on jp.id=ba.job_position_id
    join public.admin_profiles ap on ap.user_id=ba.user_id
    where ba.user_id=p_actor_user_id and ba.employment_status='active'
      and ba.starts_on<=current_date and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.is_head_office is true and jp.is_active is true
      and jp.default_permissions @> '["finance"]'::jsonb
      and ap.is_active is true and ap.permissions ? 'finance'
  ) then
   raise exception using errcode='42501',message='POS_TENDER_HQ_AUTHORITY_REQUIRED';
  end if;
 end if;
 select * into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found then raise exception using errcode='P0002',message='POS_SALE_NOT_FOUND';end if;
 if v_sale.payment_method<>p_payment_method then raise exception using errcode='23514',message='POS_TENDER_METHOD_MISMATCH';end if;
 if p_payment_method in ('bank_transfer','qris') then
  if p_manual_approval_id is null or p_manual_approved_by is null then
   raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVAL_REQUIRED';
  end if;
  select * into v_submission from public.pos_manual_payment_submissions
   where id=p_manual_approval_id and tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';end if;
  select * into v_decision from public.pos_manual_payment_decisions
   where submission_id=v_submission.id and tenant_id=p_tenant_id and branch_id=p_branch_id and decision='approved';
  if not found or v_decision.approver_user_id is distinct from p_manual_approved_by
   or v_decision.approver_user_id=v_submission.submitted_by or v_submission.payment_method<>p_payment_method
   or v_submission.amount_idr<>p_amount_idr then
   raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVAL_INVALID';
  end if;
 elsif p_manual_approval_id is not null or p_manual_approved_by is not null then
  raise exception using errcode='22023',message='POS_UNEXPECTED_MANUAL_APPROVAL';
 end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'method',p_payment_method,'amount',p_amount_idr,'manual_approval_id',p_manual_approval_id,'reference',p_reference)::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_tender_idempotency_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_TENDER_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 if v_sale.payment_status not in ('pending','paid') then raise exception using errcode='23514',message='POS_SALE_NOT_TENDERABLE';end if;
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total+p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';end if;
 select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
 returning id into v_tender_id;
 if v_sale.payment_status='pending' then
  update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
 end if;
 select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id;
 if not exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id) then
  insert into public.pos_sale_receipts(sale_id,branch_id,receipt_version,snapshot,created_by)
  values(p_sale_id,p_branch_id,1,jsonb_build_object('sale',to_jsonb(v_sale),
   'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) from public.pos_sale_items i where i.sale_id=p_sale_id),
   'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb) from public.pos_sale_tenders t where t.sale_id=p_sale_id)),
   p_actor_user_id);
 end if;
 insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
 values('POSPAY-'||left(v_sale.transaction_code,45),p_branch_id,'pos_sale_payment',p_sale_id,current_date,
  case p_payment_method when 'cash' then 'Cash on Hand' when 'bank_transfer' then 'Bank Clearing' else 'QRIS Clearing' end,
  'Sales Revenue',v_sale.total_idr,'POS payment for '||v_sale.transaction_code,'posted',p_actor_user_id)
 on conflict do nothing;
 v_response:=jsonb_build_object('tenderId',v_tender_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',p_sale_id,
  'paymentStatus',v_sale.payment_status,'allocatedTotalIdr',v_sale.total_idr,'remainingIdr',0);
 insert into public.pos_tender_idempotency_requests(tenant_id,sale_id,idempotency_key,payload_fingerprint,response)
 values(p_tenant_id,p_sale_id,btrim(p_idempotency_key),v_fp,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_tender_recorded','pos_sale_tender',v_tender_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'method',p_payment_method,'amount_idr',p_amount_idr));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $function$;


CREATE OR REPLACE FUNCTION public.pos_decide_manual_payment_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_submission_id uuid, p_decision text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_submission public.pos_manual_payment_submissions%rowtype;
 v_role text;
 v_decision public.pos_manual_payment_decisions%rowtype;
 v_tender jsonb;
 v_receipt_id uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision is null or p_decision not in ('approved','rejected')
  or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_DECISION_INVALID';
 end if;
 select * into v_submission from public.pos_manual_payment_submissions
 where id=p_submission_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found then
  raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';
 end if;
 if v_submission.submitted_by=p_actor_user_id then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED';
 end if;
 if exists(select 1 from public.admin_profiles ap join auth.users u on u.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active is true
    and u.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  v_role:='platform_owner';
 elsif exists(select 1 from public.branch_assignments ba join public.job_positions jp on jp.id=ba.job_position_id
   where ba.user_id=p_actor_user_id and ba.employment_status='active' and ba.starts_on<=current_date
    and (ba.ends_on is null or ba.ends_on>=current_date) and jp.is_head_office is true and jp.is_active is true
    and jp.default_permissions @> '["finance"]'::jsonb
    and exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id
      and ap.is_active is true and ap.permissions ? 'finance')) then
  v_role:='hq_finance';
 else
  v_role:=null;
 end if;
 if v_role is null then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_HQ_AUTHORITY_REQUIRED';
 end if;
 if exists(select 1 from public.pos_manual_payment_decisions where submission_id=p_submission_id) then
  raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_ALREADY_DECIDED';
 end if;
 insert into public.pos_manual_payment_decisions(tenant_id,branch_id,submission_id,decision,approver_user_id,reason)
 values(p_tenant_id,p_branch_id,p_submission_id,p_decision,p_actor_user_id,btrim(p_reason))
 returning * into v_decision;

 if p_decision='approved' then
  v_tender:=public.pos_record_tender_atomic(
   p_tenant_id=>p_tenant_id,p_branch_id=>p_branch_id,p_actor_user_id=>p_actor_user_id,
   p_sale_id=>v_submission.sale_id,p_idempotency_key=>left('manual-'||v_submission.id::text,120),
   p_payment_method=>v_submission.payment_method,p_amount_idr=>v_submission.amount_idr,
   p_provider_event_id=>null,p_manual_approval_id=>v_submission.id,
   p_manual_approved_by=>p_actor_user_id,p_reference=>v_submission.external_reference
  );
  select id into v_receipt_id from public.pos_sale_receipts
   where sale_id=v_submission.sale_id and branch_id=p_branch_id;
  if v_tender is null or v_tender->>'paymentStatus'<>'paid' or v_receipt_id is null then
   raise exception using errcode='23514',message='POS_MANUAL_PAYMENT_APPROVAL_FINALIZATION_FAILED';
  end if;
 end if;

 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_'||p_decision,'pos_manual_payment_submission',p_submission_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_submission.sale_id,
   'reason',btrim(p_reason),'submitter',v_submission.submitted_by,'approver_role',v_role,
   'decision_id',v_decision.id,'tender_id',v_tender->>'tenderId','receipt_id',v_receipt_id));
 return jsonb_build_object('submissionId',p_submission_id,'decisionId',v_decision.id,
  'tenantId',p_tenant_id,'branchId',p_branch_id,'saleId',v_submission.sale_id,
  'status',p_decision,'paymentStatus',case when p_decision='approved' then 'paid' else 'pending' end,
  'tenderId',v_tender->>'tenderId','receiptId',v_receipt_id,'approverUserId',p_actor_user_id);
end $function$;


CREATE OR REPLACE FUNCTION public.pos_reconcile_settlement_atomic(p_tenant_id uuid, p_actor_user_id uuid, p_settlement_id uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_settlement public.payment_settlements%rowtype;
 v_item jsonb; v_sale_id uuid; v_amount bigint; v_actual bigint; v_branch_id uuid;
 v_role text; v_result jsonb; v_variance bigint; v_total bigint:=0;
 v_sale_method text; v_source_type text; v_clearing_account text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>500 then
  raise exception using errcode='22023',message='POS_SETTLEMENT_ITEMS_INVALID';
 end if;
 if not exists(select 1 from public.admin_profiles ap join auth.users u on u.id=ap.user_id
    where ap.user_id=p_actor_user_id and ap.is_active is true and ap.role='owner'
      and u.raw_app_meta_data->'platform_owner'='true'::jsonb)
  and not exists(select 1 from public.branch_assignments ba join public.job_positions jp on jp.id=ba.job_position_id
    where ba.user_id=p_actor_user_id and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date) and jp.is_head_office is true and jp.is_active is true
      and jp.default_permissions @> '["finance"]'::jsonb
      and exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id
        and ap.is_active is true and ap.permissions ? 'finance')) then
  raise exception using errcode='42501',message='POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED';
 end if;
 select * into v_settlement from public.payment_settlements
  where id=p_settlement_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='POS_SETTLEMENT_NOT_FOUND'; end if;
 if v_settlement.payment_method not in ('midtrans','bank_transfer','qris')
  or v_settlement.status not in ('pending','disputed') then
  raise exception using errcode='23514',message='POS_SETTLEMENT_NOT_MATCHABLE';
 end if;
 if v_settlement.payment_method='midtrans' then
  v_source_type:='pos_midtrans_settlement';
  v_clearing_account:='Midtrans Clearing';
 else
  v_source_type:='pos_manual_settlement';
  v_clearing_account:=case v_settlement.payment_method
   when 'bank_transfer' then 'Bank Clearing' else 'QRIS Clearing' end;
 end if;
 if v_settlement.net_amount_idr is null
  or v_settlement.net_amount_idr<>v_settlement.gross_amount_idr-v_settlement.fee_amount_idr
  or v_settlement.received_amount_idr is null
  or v_settlement.received_amount_idr<>v_settlement.net_amount_idr then
  v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
  update public.payment_settlements set status='disputed',reconciled_by=p_actor_user_id,reconciled_at=now()
   where id=p_settlement_id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'pos_payment_settlement_disputed','payment_settlement',p_settlement_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'method',v_settlement.payment_method,
    'gross_amount_idr',v_settlement.gross_amount_idr,'net_amount_idr',v_settlement.net_amount_idr,
    'received_amount_idr',v_settlement.received_amount_idr,'variance_idr',v_variance));
  return jsonb_build_object('matched',false,'varianceIdr',v_variance,'tenantId',p_tenant_id,
   'settlementId',p_settlement_id,'status','disputed');
 end if;
 if exists(select 1 from public.payment_settlement_items where settlement_id=p_settlement_id) then
  raise exception using errcode='23505',message='POS_SETTLEMENT_ALREADY_HAS_MATCHED_ITEMS';
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_sale_id:=nullif(v_item->>'pos_sale_id','')::uuid;
  v_amount:=nullif(v_item->>'amount_idr','')::bigint;
  if v_sale_id is null or v_amount is null or v_amount<=0 then
   raise exception using errcode='22023',message='POS_SETTLEMENT_ITEM_INVALID';
  end if;
  select s.total_idr,s.branch_id,s.payment_method into v_actual,v_branch_id,v_sale_method
   from public.pos_sales s join public.branches b on b.id=s.branch_id
   where s.id=v_sale_id and b.tenant_id=p_tenant_id and s.payment_status='paid'
   for update of s for share of b;
  if not found or v_actual<>v_amount or v_sale_method<>v_settlement.payment_method then
   raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_AMOUNT_OR_METHOD_OR_TENANT_MISMATCH';
  end if;
  if v_settlement.payment_method='midtrans' then
   if not exists(select 1 from public.pos_sale_tenders t
     where t.sale_id=v_sale_id and t.branch_id=v_branch_id and t.payment_method='midtrans' and t.amount_idr=v_amount)
    or not exists(select 1 from public.pos_provider_events e where e.sale_id=v_sale_id and e.tenant_id=p_tenant_id
     and e.applied=true and e.amount_idr=v_amount and lower(e.transaction_status) in ('settlement','capture')) then
    raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_HAS_NO_VERIFIED_MIDTRANS_EVENT';
   end if;
  else
   if not exists(select 1 from public.pos_sale_tenders t
     where t.sale_id=v_sale_id and t.branch_id=v_branch_id and t.payment_method=v_settlement.payment_method and t.amount_idr=v_amount)
    or not exists(
     select 1 from public.pos_manual_payment_submissions s
     join public.pos_manual_payment_decisions d on d.submission_id=s.id
     where s.tenant_id=p_tenant_id and s.branch_id=v_branch_id and s.sale_id=v_sale_id
      and s.payment_method=v_settlement.payment_method and s.amount_idr=v_amount and d.decision='approved'
      and d.tenant_id=p_tenant_id and d.branch_id=v_branch_id and d.approver_user_id<>s.submitted_by
    ) then
    raise exception using errcode='23514',message='POS_MANUAL_SETTLEMENT_REQUIRES_APPROVED_TENDER';
   end if;
  end if;
  v_total:=v_total+v_amount;
 end loop;
 if v_total<>v_settlement.gross_amount_idr then
  raise exception using errcode='23514',message='POS_SETTLEMENT_GROSS_TOTAL_MISMATCH';
 end if;
 v_result:=public.erp_match_payment_settlement(p_settlement_id,p_items,p_actor_user_id);
 select * into v_settlement from public.payment_settlements where id=p_settlement_id for update;
 if v_settlement.status='matched' then
  insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
  values(left(case when v_source_type='pos_midtrans_settlement' then 'MTRX-' else 'MANUAL-' end||v_settlement.settlement_code||'-NET',60),
   null,v_source_type,p_settlement_id,v_settlement.settlement_date,'Bank Account',v_clearing_account,
   v_settlement.net_amount_idr,'Payment settlement net receipt '||v_settlement.settlement_code,'posted',p_actor_user_id)
  on conflict(entry_code) do nothing;
  if v_settlement.fee_amount_idr>0 then
   insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
   values(left(case when v_source_type='pos_midtrans_settlement' then 'MTRX-' else 'MANUAL-' end||v_settlement.settlement_code||'-FEE',60),
    null,v_source_type,p_settlement_id,v_settlement.settlement_date,'Payment Processing Fees',v_clearing_account,
    v_settlement.fee_amount_idr,'Payment processing fee '||v_settlement.settlement_code,'posted',p_actor_user_id)
   on conflict(entry_code) do nothing;
  end if;
 end if;
 v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_payment_settlement_reconciled','payment_settlement',p_settlement_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'method',v_settlement.payment_method,'status',v_settlement.status,
   'gross_amount_idr',v_settlement.gross_amount_idr,'fee_amount_idr',v_settlement.fee_amount_idr,
   'net_amount_idr',v_settlement.net_amount_idr,'received_amount_idr',v_settlement.received_amount_idr,
   'variance_idr',v_variance,'match_result',v_result));
 return jsonb_build_object('matched',v_settlement.status='matched','varianceIdr',v_variance,
  'tenantId',p_tenant_id,'settlementId',p_settlement_id,'status',v_settlement.status,
  'grossMatchedIdr',v_settlement.gross_amount_idr,'paymentMethod',v_settlement.payment_method);
end $function$;


CREATE OR REPLACE FUNCTION public.pos_create_settlement_atomic(
 p_tenant_id uuid,
 p_actor_user_id uuid,
 p_settlement_code text,
 p_payment_method text,
 p_settlement_date date,
 p_gross_amount_idr bigint,
 p_fee_amount_idr bigint,
 p_received_amount_idr bigint,
 p_provider_reference text DEFAULT NULL,
 p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
 v_tenant_status text;
 v_settlement public.payment_settlements%rowtype;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION USING errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 END IF;
 IF p_tenant_id IS NULL OR p_actor_user_id IS NULL
  OR p_settlement_code IS NULL OR length(btrim(p_settlement_code)) NOT BETWEEN 1 AND 60
  OR p_payment_method IS NULL OR p_payment_method NOT IN ('bank_transfer','qris')
  OR p_settlement_date IS NULL
  OR p_gross_amount_idr IS NULL OR p_gross_amount_idr<=0
  OR p_fee_amount_idr IS NULL OR p_fee_amount_idr<0 OR p_fee_amount_idr>p_gross_amount_idr
  OR p_received_amount_idr IS NULL OR p_received_amount_idr<0 THEN
  RAISE EXCEPTION USING errcode='22023',message='POS_SETTLEMENT_CREATE_INPUT_INVALID';
 END IF;
 SELECT status INTO v_tenant_status FROM public.tenants WHERE id=p_tenant_id FOR SHARE;
 IF NOT FOUND OR v_tenant_status NOT IN ('active','trial') THEN
  RAISE EXCEPTION USING errcode='23503',message='POS_SETTLEMENT_TENANT_NOT_ACTIVE';
 END IF;
 IF NOT EXISTS(
  SELECT 1 FROM public.admin_profiles ap JOIN auth.users u ON u.id=ap.user_id
  WHERE ap.user_id=p_actor_user_id AND ap.is_active IS TRUE AND ap.role='owner'
   AND u.raw_app_meta_data->'platform_owner'='true'::jsonb
 ) AND NOT EXISTS(
  SELECT 1 FROM public.branch_assignments ba
  JOIN public.job_positions jp ON jp.id=ba.job_position_id
  JOIN public.admin_profiles ap ON ap.user_id=ba.user_id
  WHERE ba.user_id=p_actor_user_id AND ba.employment_status='active'
   AND ba.starts_on<=current_date AND (ba.ends_on IS NULL OR ba.ends_on>=current_date)
   AND jp.is_head_office IS TRUE AND jp.is_active IS TRUE
   AND jp.default_permissions @> '["finance"]'::jsonb
   AND ap.is_active IS TRUE AND ap.permissions ? 'finance'
 ) THEN
  RAISE EXCEPTION USING errcode='42501',message='POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED';
 END IF;
 INSERT INTO public.payment_settlements(
  tenant_id,settlement_code,payment_method,provider_reference,settlement_date,
  gross_amount_idr,fee_amount_idr,net_amount_idr,received_amount_idr,status,notes
 ) VALUES(
  p_tenant_id,btrim(p_settlement_code),p_payment_method,nullif(btrim(coalesce(p_provider_reference,'')),''),
  p_settlement_date,p_gross_amount_idr,p_fee_amount_idr,p_gross_amount_idr-p_fee_amount_idr,
  p_received_amount_idr,'pending',nullif(btrim(coalesce(p_notes,'')),'')
 ) RETURNING * INTO v_settlement;
 INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 VALUES(p_actor_user_id,'hq_pos_settlement_created','payment_settlement',v_settlement.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'settlement_code',v_settlement.settlement_code,
   'payment_method',p_payment_method,'settlement_date',p_settlement_date,
   'gross_amount_idr',p_gross_amount_idr,'fee_amount_idr',p_fee_amount_idr,
   'net_amount_idr',v_settlement.net_amount_idr,'received_amount_idr',p_received_amount_idr));
 RETURN jsonb_build_object('ok',true,'settlement',to_jsonb(v_settlement));
END
$function$;

REVOKE ALL ON FUNCTION public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)
 TO service_role;

drop function public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text);
drop function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text);
