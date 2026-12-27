begin;

-- Reconcile the private, size-bounded Storage bucket required by the byte verifier.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values(
  'dlice-supplier-invoice-proofs',
  'dlice-supplier-invoice-proofs',
  false,
  5242880,
  array['application/pdf','image/jpeg','image/png','image/webp']
)
on conflict(id) do update
set public=false,
    file_size_limit=5242880,
    allowed_mime_types=array['application/pdf','image/jpeg','image/png','image/webp'];

alter table public.procurement_supplier_payment_settlements
  add column if not exists evidence_object_path text,
  add column if not exists evidence_mime_type text,
  add column if not exists evidence_size_bytes bigint;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.procurement_supplier_payment_settlements'::regclass
      and conname='procurement_supplier_payment_settlements_evidence_object_metadata_check'
  ) then
    alter table public.procurement_supplier_payment_settlements
      add constraint procurement_supplier_payment_settlements_evidence_object_metadata_check
      check (
        (evidence_object_path is null and evidence_mime_type is null and evidence_size_bytes is null)
        or
        (evidence_object_path is not null
          and evidence_mime_type is not null
          and evidence_mime_type in ('application/pdf','image/jpeg','image/png','image/webp')
          and evidence_size_bytes is not null
          and evidence_size_bytes between 1 and 5242880
          and evidence_object_path ~ '^tenants/[0-9a-f-]{36}/branches/[0-9a-f-]{36}/settlement-proofs/[A-Za-z0-9_-]{8,120}-[0-9a-f]{64}\.(pdf|jpg|png|webp)$')
      );
  end if;
end $$;

create unique index if not exists procurement_supplier_payment_settlements_evidence_object_path_uidx
  on public.procurement_supplier_payment_settlements(evidence_object_path)
  where evidence_object_path is not null;

-- Disable the legacy hash-string-only RPC. All future settlement reconciliation
-- must pass through the authenticated byte-verification Edge Function below.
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
language plpgsql
security invoker
set search_path=''
as $function$
declare
  v_payment public.procurement_supplier_payments%rowtype;
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_settlement public.procurement_supplier_payment_settlements%rowtype;
  v_extension text;
  v_expected_path text;
  v_has_finance_membership boolean;
  v_is_owner_admin boolean;
  v_has_branch_finance_assignment boolean;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role'
     or p_payment_id is null or p_actor_user_id is null
     or p_confirmed_amount_idr is null or p_confirmed_amount_idr<=0
     or length(btrim(coalesce(p_confirmed_provider_reference,''))) not between 1 and 180
     or p_evidence_sha256 is null or p_evidence_sha256 !~ '^[0-9a-f]{64}$'
     or p_evidence_object_path is null
     or p_evidence_mime_type is null
     or p_evidence_mime_type not in ('application/pdf','image/jpeg','image/png','image/webp')
     or p_evidence_size_bytes is null or p_evidence_size_bytes not between 1 and 5242880
     or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 120
     or btrim(p_idempotency_key) !~ '^[A-Za-z0-9_-]+$' then
    raise exception using errcode='22023',message='INVALID_VERIFIED_SUPPLIER_SETTLEMENT_INPUT';
  end if;

  select * into v_payment
  from public.procurement_supplier_payments
  where id=p_payment_id
  for update;
  if not found or v_payment.status<>'executed' then
    raise exception using errcode='23514',message='EXECUTED_SUPPLIER_PAYMENT_REQUIRED';
  end if;

  select * into v_invoice
  from public.procurement_supplier_invoices
  where tenant_id=v_payment.tenant_id and id=v_payment.invoice_id
  for share;
  if not found or v_invoice.status not in ('posted','paid') then
    raise exception using errcode='23514',message='POSTED_SUPPLIER_INVOICE_REQUIRED';
  end if;

  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_payment.tenant_id and id=v_payment.ap_posting_id
    and status='posted'
  for share;
  if not found
     or v_posting.branch_id<>v_payment.branch_id
     or v_posting.amount_idr<>v_payment.amount_idr
     or v_invoice.total_idr<>v_payment.amount_idr then
    raise exception using errcode='23514',message='SUPPLIER_PAYMENT_AP_SCOPE_MISMATCH';
  end if;

  if p_confirmed_amount_idr<>v_payment.amount_idr
     or btrim(p_confirmed_provider_reference)<>v_payment.provider_reference then
    raise exception using errcode='23514',message='SUPPLIER_SETTLEMENT_PROVIDER_AMOUNT_OR_REFERENCE_MISMATCH';
  end if;

  v_extension := case p_evidence_mime_type
    when 'application/pdf' then 'pdf'
    when 'image/jpeg' then 'jpg'
    when 'image/png' then 'png'
    when 'image/webp' then 'webp'
  end;
  v_expected_path := format(
    'tenants/%s/branches/%s/settlement-proofs/%s-%s.%s',
    v_payment.tenant_id,v_payment.branch_id,btrim(p_idempotency_key),p_evidence_sha256,v_extension
  );
  if p_evidence_object_path<>v_expected_path then
    raise exception using errcode='23514',message='SUPPLIER_SETTLEMENT_EVIDENCE_OBJECT_SCOPE_MISMATCH';
  end if;

  if p_actor_user_id in (v_payment.executed_by,v_invoice.approved_by,v_posting.prepared_by,v_posting.posted_by) then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED';
  end if;

  select exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_payment.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) into v_has_finance_membership;
  if not v_has_finance_membership then
    raise exception using errcode='42501',message='SUPPLIER_SETTLEMENT_FINANCE_PERMISSION_REQUIRED';
  end if;

  select exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_payment.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) into v_is_owner_admin;

  select exists(
    select 1
    from public.branch_assignments ba
    join public.job_positions jp on jp.id=ba.job_position_id
    where ba.branch_id=v_payment.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code in ('finance_controller','finance_clerk') and jp.is_active
  ) into v_has_branch_finance_assignment;

  if not v_is_owner_admin and not v_has_branch_finance_assignment then
    raise exception using errcode='42501',message='SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED';
  end if;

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
       or v_settlement.evidence_object_path is distinct from p_evidence_object_path
       or v_settlement.evidence_mime_type is distinct from p_evidence_mime_type
       or v_settlement.evidence_size_bytes is distinct from p_evidence_size_bytes
       or v_settlement.reconciled_by<>p_actor_user_id then
      raise exception using errcode='23505',message='SUPPLIER_SETTLEMENT_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
      'invoice_status','paid','created',false,'evidence_sha256',v_settlement.evidence_sha256,
      'evidence_object_path',v_settlement.evidence_object_path);
  end if;

  if v_invoice.status<>'posted' then
    raise exception using errcode='23505',message='SUPPLIER_INVOICE_ALREADY_SETTLED';
  end if;
  if exists(
    select 1 from public.procurement_supplier_payment_settlements s
    where s.tenant_id=v_payment.tenant_id and s.payment_id=v_payment.id
  ) then
    raise exception using errcode='23505',message='SUPPLIER_PAYMENT_ALREADY_SETTLED';
  end if;

  insert into public.procurement_supplier_payment_settlements(
    tenant_id,branch_id,payment_id,invoice_id,settled_amount_idr,
    provider_reference,evidence_sha256,evidence_object_path,evidence_mime_type,
    evidence_size_bytes,status,reconciled_by,idempotency_key
  ) values(
    v_payment.tenant_id,v_payment.branch_id,v_payment.id,v_invoice.id,v_payment.amount_idr,
    v_payment.provider_reference,p_evidence_sha256,p_evidence_object_path,p_evidence_mime_type,
    p_evidence_size_bytes,'reconciled',p_actor_user_id,btrim(p_idempotency_key)
  ) returning * into v_settlement;

  update public.procurement_supplier_invoices
  set status='paid'
  where tenant_id=v_payment.tenant_id and id=v_invoice.id and status='posted';

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.supplier_payment.reconciled_verified',
    'procurement_supplier_payment_settlement',v_settlement.id::text,
    jsonb_build_object('tenant_id',v_payment.tenant_id,'branch_id',v_payment.branch_id,
      'invoice_id',v_invoice.id,'payment_id',v_payment.id,'ap_posting_id',v_payment.ap_posting_id,
      'settled_amount_idr',v_payment.amount_idr,'provider_reference',v_payment.provider_reference,
      'evidence_sha256',p_evidence_sha256,'evidence_object_path',p_evidence_object_path,
      'evidence_mime_type',p_evidence_mime_type,'evidence_size_bytes',p_evidence_size_bytes,
      'verification_method','manual_bank_statement','idempotency_key',btrim(p_idempotency_key)));

  return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
    'invoice_status','paid','created',true,'evidence_sha256',v_settlement.evidence_sha256,
    'evidence_object_path',v_settlement.evidence_object_path);
end
$function$;

revoke all on function public.procurement_reconcile_supplier_payment_verified(
  uuid,bigint,text,text,text,text,bigint,text,uuid
) from public,anon,authenticated;
grant execute on function public.procurement_reconcile_supplier_payment_verified(
  uuid,bigint,text,text,text,text,bigint,text,uuid
) to service_role;


-- Assert the intended ACL boundary in the same forward migration: the legacy
-- caller-supplied-hash RPC is disabled for every API role, while only the
-- byte-verified replacement remains callable by service_role.
DO $verify_acl$
BEGIN
  IF has_function_privilege('service_role',
       'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE')
     OR has_function_privilege('anon',
       'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE')
     OR has_function_privilege('authenticated',
       'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'PROCUREMENT_LEGACY_HASH_ONLY_RPC_MUST_REMAIN_DISABLED';
  END IF;
  IF NOT has_function_privilege('service_role',
       'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE')
     OR has_function_privilege('anon',
       'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE')
     OR has_function_privilege('authenticated',
       'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'PROCUREMENT_VERIFIED_SETTLEMENT_RPC_ACL_INVALID';
  END IF;
END
$verify_acl$;

commit;
