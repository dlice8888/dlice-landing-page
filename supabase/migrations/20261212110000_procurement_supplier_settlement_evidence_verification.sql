begin;

-- Existing staging has no supplier payment/settlement rows. Fail closed rather than
-- silently blessing legacy caller-supplied hashes if this migration is applied elsewhere.
do $$
begin
  if exists(select 1 from public.procurement_supplier_payment_settlements) then
    raise exception using errcode='55000',
      message='PROCUREMENT_SETTLEMENT_LEGACY_ROWS_REQUIRE_MANUAL_REVIEW';
  end if;
end $$;

alter table public.procurement_supplier_payment_settlements
  add column evidence_bucket text not null default 'dlice-supplier-invoice-proofs',
  add column evidence_object_path text not null,
  add column evidence_mime_type text not null,
  add column evidence_size_bytes bigint not null,
  add column confirmed_amount_idr bigint not null,
  add column confirmed_provider_reference text not null,
  add column verification_method text not null default 'manual_bank_statement',
  add column evidence_verified_at timestamptz not null default now();

alter table public.procurement_supplier_payment_settlements
  alter column evidence_bucket drop default,
  add constraint procurement_supplier_settlement_evidence_bucket_check
    check(evidence_bucket='dlice-supplier-invoice-proofs'),
  add constraint procurement_supplier_settlement_evidence_mime_check
    check(evidence_mime_type in ('application/pdf','image/jpeg','image/png','image/webp')),
  add constraint procurement_supplier_settlement_evidence_size_check
    check(evidence_size_bytes between 1 and 5242880),
  add constraint procurement_supplier_settlement_confirmed_amount_check
    check(confirmed_amount_idr>0 and confirmed_amount_idr=settled_amount_idr),
  add constraint procurement_supplier_settlement_confirmed_reference_check
    check(length(btrim(confirmed_provider_reference)) between 1 and 180
      and confirmed_provider_reference=provider_reference),
  add constraint procurement_supplier_settlement_verification_method_check
    check(verification_method='manual_bank_statement');

-- The previous RPC trusted a SHA-256 string supplied by its caller. Remove even the
-- service-role grant so every new settlement must pass through the byte-verifying Edge Function.
revoke all on function public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
  from public,anon,authenticated,service_role;

create or replace function public.procurement_reconcile_supplier_payment_verified(
 p_payment_id uuid,
 p_confirmed_amount_idr bigint,
 p_confirmed_provider_reference text,
 p_evidence_sha256 text,
 p_evidence_object_path text,
 p_evidence_mime_type text,
 p_evidence_size_bytes bigint,
 p_idempotency_key text,
 p_actor_user_id uuid
) returns jsonb
language plpgsql security invoker set search_path=''
as $$
declare
  v_payment public.procurement_supplier_payments%rowtype;
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_settlement public.procurement_supplier_payment_settlements%rowtype;
  v_extension text;
  v_expected_path text;
begin
  if p_payment_id is null or p_actor_user_id is null
     or p_evidence_sha256 is null or p_evidence_sha256 !~ '^[0-9a-f]{64}$'
     or p_evidence_mime_type is null or p_evidence_mime_type not in ('application/pdf','image/jpeg','image/png','image/webp')
     or p_evidence_size_bytes is null or p_evidence_size_bytes not between 1 and 5242880
     or p_confirmed_amount_idr is null or p_confirmed_amount_idr<=0
     or length(btrim(coalesce(p_confirmed_provider_reference,''))) not between 1 and 180
     or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 120
     or btrim(p_idempotency_key) !~ '^[A-Za-z0-9_-]{8,120}$'
     or p_evidence_object_path is null then
    raise exception using errcode='22023',message='INVALID_VERIFIED_SUPPLIER_SETTLEMENT_INPUT';
  end if;

  v_extension := case p_evidence_mime_type
    when 'application/pdf' then 'pdf'
    when 'image/jpeg' then 'jpg'
    when 'image/png' then 'png'
    when 'image/webp' then 'webp'
    else null end;

  select * into v_payment
  from public.procurement_supplier_payments where id=p_payment_id for update;
  if not found or v_payment.status<>'executed' then
    raise exception using errcode='23514',message='EXECUTED_SUPPLIER_PAYMENT_REQUIRED';
  end if;

  v_expected_path := format(
    'tenants/%s/branches/%s/settlement-proofs/%s-%s.%s',
    v_payment.tenant_id,v_payment.branch_id,btrim(p_idempotency_key),p_evidence_sha256,v_extension
  );
  if p_evidence_object_path<>v_expected_path then
    raise exception using errcode='22023',message='SUPPLIER_SETTLEMENT_EVIDENCE_PATH_MISMATCH';
  end if;

  select * into v_invoice
  from public.procurement_supplier_invoices
  where tenant_id=v_payment.tenant_id and id=v_payment.invoice_id
  for share;
  if not found then raise exception using errcode='23514',message='SUPPLIER_PAYMENT_INVOICE_NOT_FOUND'; end if;
  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_payment.tenant_id and id=v_payment.ap_posting_id
    and status='posted' for share;
  if not found or v_invoice.status not in ('posted','paid')
     or v_posting.branch_id<>v_payment.branch_id
     or v_posting.amount_idr<>v_payment.amount_idr
     or v_posting.amount_idr<>v_invoice.total_idr then
    raise exception using errcode='23514',message='SUPPLIER_PAYMENT_AP_SCOPE_MISMATCH';
  end if;

  if p_confirmed_amount_idr<>v_payment.amount_idr
     or btrim(p_confirmed_provider_reference)<>v_payment.provider_reference then
    raise exception using errcode='23514',message='SUPPLIER_SETTLEMENT_BANK_EVIDENCE_MISMATCH';
  end if;

  if v_payment.executed_by=p_actor_user_id
     or v_posting.prepared_by=p_actor_user_id
     or v_posting.posted_by=p_actor_user_id
     or v_invoice.approved_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED';
  end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_payment.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_SETTLEMENT_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_payment.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    join public.job_positions jp on jp.id=ba.job_position_id
    where ba.branch_id=v_payment.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code in ('finance_controller','finance_clerk') and jp.is_active
  ) then raise exception using errcode='42501',message='SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED'; end if;

  perform pg_advisory_xact_lock(hashtextextended(v_payment.tenant_id::text||':'||btrim(p_idempotency_key),0));
  select * into v_settlement
  from public.procurement_supplier_payment_settlements
  where tenant_id=v_payment.tenant_id and idempotency_key=btrim(p_idempotency_key)
  for update;
  if found then
    if v_settlement.payment_id<>v_payment.id
       or v_settlement.invoice_id<>v_invoice.id
       or v_settlement.settled_amount_idr<>v_payment.amount_idr
       or v_settlement.provider_reference<>v_payment.provider_reference
       or v_settlement.evidence_sha256<>p_evidence_sha256
       or v_settlement.evidence_object_path<>p_evidence_object_path
       or v_settlement.evidence_mime_type<>p_evidence_mime_type
       or v_settlement.evidence_size_bytes<>p_evidence_size_bytes
       or v_settlement.confirmed_amount_idr<>p_confirmed_amount_idr
       or v_settlement.confirmed_provider_reference<>btrim(p_confirmed_provider_reference)
       or v_settlement.reconciled_by<>p_actor_user_id then
      raise exception using errcode='23505',message='SUPPLIER_SETTLEMENT_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
      'invoice_status','paid','verification_method',v_settlement.verification_method,
      'evidence_sha256',v_settlement.evidence_sha256,'created',false);
  end if;

  if v_invoice.status<>'posted' then
    raise exception using errcode='23514',message='POSTED_SUPPLIER_INVOICE_REQUIRED';
  end if;

  insert into public.procurement_supplier_payment_settlements(
    tenant_id,branch_id,payment_id,invoice_id,settled_amount_idr,
    provider_reference,evidence_sha256,status,reconciled_by,idempotency_key,
    evidence_bucket,evidence_object_path,evidence_mime_type,evidence_size_bytes,
    confirmed_amount_idr,confirmed_provider_reference,verification_method,evidence_verified_at
  ) values(
    v_payment.tenant_id,v_payment.branch_id,v_payment.id,v_invoice.id,
    v_payment.amount_idr,v_payment.provider_reference,p_evidence_sha256,
    'reconciled',p_actor_user_id,btrim(p_idempotency_key),
    'dlice-supplier-invoice-proofs',p_evidence_object_path,p_evidence_mime_type,
    p_evidence_size_bytes,p_confirmed_amount_idr,btrim(p_confirmed_provider_reference),
    'manual_bank_statement',now()
  ) returning * into v_settlement;

  update public.procurement_supplier_invoices
  set status='paid'
  where tenant_id=v_payment.tenant_id and id=v_invoice.id;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.supplier_payment.reconciled',
    'procurement_supplier_payment_settlement',v_settlement.id::text,
    jsonb_build_object('tenant_id',v_payment.tenant_id,'branch_id',v_payment.branch_id,
      'invoice_id',v_invoice.id,'payment_id',v_payment.id,'ap_posting_id',v_payment.ap_posting_id,
      'settled_amount_idr',v_settlement.settled_amount_idr,
      'provider_reference',v_payment.provider_reference,
      'confirmed_amount_idr',p_confirmed_amount_idr,
      'confirmed_provider_reference',btrim(p_confirmed_provider_reference),
      'evidence_bucket',v_settlement.evidence_bucket,
      'evidence_object_path',v_settlement.evidence_object_path,
      'evidence_mime_type',v_settlement.evidence_mime_type,
      'evidence_size_bytes',v_settlement.evidence_size_bytes,
      'evidence_sha256',p_evidence_sha256,
      'verification_method','manual_bank_statement',
      'idempotency_key',btrim(p_idempotency_key)));
  return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
    'invoice_status','paid','verification_method',v_settlement.verification_method,
    'evidence_sha256',v_settlement.evidence_sha256,'created',true);
end $$;

revoke all on function public.procurement_reconcile_supplier_payment_verified(
  uuid,bigint,text,text,text,text,bigint,text,uuid
) from public,anon,authenticated;
grant execute on function public.procurement_reconcile_supplier_payment_verified(
  uuid,bigint,text,text,text,text,bigint,text,uuid
) to service_role;

commit;
