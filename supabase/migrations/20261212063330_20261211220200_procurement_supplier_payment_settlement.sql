begin;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='procurement_ap_postings_tenant_id_id_key'
      and conrelid='public.procurement_ap_postings'::regclass
  ) then
    alter table public.procurement_ap_postings
      add constraint procurement_ap_postings_tenant_id_id_key unique(tenant_id,id);
  end if;
end $$;

create table if not exists public.procurement_supplier_payments(
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  invoice_id uuid not null,
  ap_posting_id uuid not null,
  payment_method text not null check(payment_method in ('bank_transfer','qris')),
  amount_idr bigint not null check(amount_idr>0),
  provider_reference text not null check(length(btrim(provider_reference)) between 1 and 180),
  status text not null default 'executed' check(status in ('executed','reversed','void')),
  idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 160),
  executed_by uuid not null references auth.users(id) on delete restrict,
  executed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  foreign key(tenant_id,invoice_id) references public.procurement_supplier_invoices(tenant_id,id) on delete restrict,
  foreign key(tenant_id,ap_posting_id) references public.procurement_ap_postings(tenant_id,id) on delete restrict,
  unique(tenant_id,id),
  unique(tenant_id,idempotency_key),
  unique(tenant_id,invoice_id)
);

create table if not exists public.procurement_supplier_payment_settlements(
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  payment_id uuid not null,
  invoice_id uuid not null,
  settled_amount_idr bigint not null check(settled_amount_idr>0),
  provider_reference text not null check(length(btrim(provider_reference)) between 1 and 180),
  evidence_sha256 text not null check(evidence_sha256 ~ '^[0-9a-f]{64}$'),
  status text not null default 'reconciled' check(status in ('reconciled','exception')),
  reconciled_by uuid not null references auth.users(id) on delete restrict,
  reconciled_at timestamptz not null default now(),
  idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 160),
  foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  foreign key(tenant_id,payment_id) references public.procurement_supplier_payments(tenant_id,id) on delete restrict,
  foreign key(tenant_id,invoice_id) references public.procurement_supplier_invoices(tenant_id,id) on delete restrict,
  unique(tenant_id,id),
  unique(tenant_id,payment_id),
  unique(tenant_id,idempotency_key)
);

alter table public.procurement_supplier_payments enable row level security;
alter table public.procurement_supplier_payment_settlements enable row level security;

do $$
declare t text;
begin
  foreach t in array array['procurement_supplier_payments','procurement_supplier_payment_settlements'] loop
    execute format('drop policy if exists service_role_only on public.%I',t);
    execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    execute format('grant select,insert,update,delete on public.%I to service_role',t);
  end loop;
end $$;

create or replace function public.prevent_procurement_supplier_payment_mutation()
returns trigger language plpgsql set search_path=''
as $$
begin
  raise exception using errcode='42501',message='PROCUREMENT_SUPPLIER_PAYMENT_RECORD_IMMUTABLE';
end $$;

drop trigger if exists procurement_supplier_payments_immutable on public.procurement_supplier_payments;
create trigger procurement_supplier_payments_immutable
before update or delete on public.procurement_supplier_payments
for each row execute function public.prevent_procurement_supplier_payment_mutation();

drop trigger if exists procurement_supplier_payment_settlements_immutable on public.procurement_supplier_payment_settlements;
create trigger procurement_supplier_payment_settlements_immutable
before update or delete on public.procurement_supplier_payment_settlements
for each row execute function public.prevent_procurement_supplier_payment_mutation();

revoke all on function public.prevent_procurement_supplier_payment_mutation() from public,anon,authenticated,service_role;

create or replace function public.procurement_record_supplier_payment(
 p_invoice_id uuid,p_ap_posting_id uuid,p_payment_method text,p_amount_idr bigint,
 p_provider_reference text,p_idempotency_key text,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_payment public.procurement_supplier_payments%rowtype;
begin
  if p_invoice_id is null or p_ap_posting_id is null or p_actor_user_id is null
     or p_payment_method not in ('bank_transfer','qris')
     or p_amount_idr is null or p_amount_idr<=0
     or length(btrim(coalesce(p_provider_reference,''))) not between 1 and 180
     or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 160 then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_PAYMENT_INPUT';
  end if;

  select * into v_invoice
  from public.procurement_supplier_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status<>'posted' then
    raise exception using errcode='23514',message='POSTED_SUPPLIER_INVOICE_REQUIRED';
  end if;
  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_invoice.tenant_id and id=p_ap_posting_id
    and invoice_id=v_invoice.id and status='posted' for update;
  if not found or v_posting.branch_id<>v_invoice.branch_id
     or v_posting.amount_idr<>v_invoice.total_idr then
    raise exception using errcode='23514',message='POSTED_TENANT_AP_JOURNAL_REQUIRED';
  end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_PAYMENT_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    where ba.branch_id=v_invoice.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then raise exception using errcode='42501',message='SUPPLIER_PAYMENT_BRANCH_ASSIGNMENT_REQUIRED'; end if;
  if v_posting.prepared_by=p_actor_user_id or v_posting.posted_by=p_actor_user_id
     or v_invoice.approved_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_PAYMENT_EXECUTOR_REQUIRED';
  end if;
  if p_amount_idr<>v_invoice.total_idr then
    raise exception using errcode='23514',message='SUPPLIER_PAYMENT_AMOUNT_MISMATCH';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_invoice.tenant_id::text||':'||btrim(p_idempotency_key),0));
  select * into v_payment
  from public.procurement_supplier_payments
  where tenant_id=v_invoice.tenant_id and idempotency_key=btrim(p_idempotency_key)
  for update;
  if found then
    if v_payment.invoice_id<>v_invoice.id or v_payment.ap_posting_id<>v_posting.id
       or v_payment.payment_method<>p_payment_method or v_payment.amount_idr<>p_amount_idr
       or v_payment.provider_reference<>btrim(p_provider_reference)
       or v_payment.executed_by<>p_actor_user_id then
      raise exception using errcode='23505',message='SUPPLIER_PAYMENT_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('payment_id',v_payment.id,'status',v_payment.status,
      'provider_reference',v_payment.provider_reference,'created',false);
  end if;

  insert into public.procurement_supplier_payments(
    tenant_id,branch_id,invoice_id,ap_posting_id,payment_method,amount_idr,
    provider_reference,idempotency_key,executed_by
  ) values(
    v_invoice.tenant_id,v_invoice.branch_id,v_invoice.id,v_posting.id,p_payment_method,p_amount_idr,
    btrim(p_provider_reference),btrim(p_idempotency_key),p_actor_user_id
  ) returning * into v_payment;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.supplier_payment.executed',
    'procurement_supplier_payment',v_payment.id::text,
    jsonb_build_object('tenant_id',v_invoice.tenant_id,'branch_id',v_invoice.branch_id,
      'invoice_id',v_invoice.id,'ap_posting_id',v_posting.id,'amount_idr',p_amount_idr,
      'payment_method',p_payment_method,'provider_reference',btrim(p_provider_reference),
      'idempotency_key',btrim(p_idempotency_key)));
  return jsonb_build_object('payment_id',v_payment.id,'status',v_payment.status,
    'provider_reference',v_payment.provider_reference,'created',true);
end $$;
revoke all on function public.procurement_record_supplier_payment(uuid,uuid,text,bigint,text,text,uuid) from public,anon,authenticated;
grant execute on function public.procurement_record_supplier_payment(uuid,uuid,text,bigint,text,text,uuid) to service_role;

create or replace function public.procurement_reconcile_supplier_payment(
 p_payment_id uuid,p_evidence_sha256 text,p_idempotency_key text,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v_payment public.procurement_supplier_payments%rowtype;
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_settlement public.procurement_supplier_payment_settlements%rowtype;
begin
  if p_payment_id is null or p_actor_user_id is null
     or p_evidence_sha256 !~ '^[0-9a-f]{64}$'
     or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 160 then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_SETTLEMENT_INPUT';
  end if;
  select * into v_payment
  from public.procurement_supplier_payments where id=p_payment_id for update;
  if not found or v_payment.status<>'executed' then
    raise exception using errcode='23514',message='EXECUTED_SUPPLIER_PAYMENT_REQUIRED';
  end if;
  select * into v_invoice
  from public.procurement_supplier_invoices
  where tenant_id=v_payment.tenant_id and id=v_payment.invoice_id
  for share;
  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_payment.tenant_id and id=v_payment.ap_posting_id
    and status='posted' for share;
  if not found or v_invoice.status<>'posted'
     or v_posting.branch_id<>v_payment.branch_id
     or v_posting.amount_idr<>v_payment.amount_idr
     or v_posting.amount_idr<>v_invoice.total_idr then
    raise exception using errcode='23514',message='SUPPLIER_PAYMENT_AP_SCOPE_MISMATCH';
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
       or v_settlement.reconciled_by<>p_actor_user_id then
      raise exception using errcode='23505',message='SUPPLIER_SETTLEMENT_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
      'invoice_status','paid','created',false);
  end if;

  insert into public.procurement_supplier_payment_settlements(
    tenant_id,branch_id,payment_id,invoice_id,settled_amount_idr,
    provider_reference,evidence_sha256,status,reconciled_by,idempotency_key
  ) values(
    v_payment.tenant_id,v_payment.branch_id,v_payment.id,v_invoice.id,
    v_payment.amount_idr,v_payment.provider_reference,p_evidence_sha256,
    'reconciled',p_actor_user_id,btrim(p_idempotency_key)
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
      'provider_reference',v_payment.provider_reference,'evidence_sha256',p_evidence_sha256,
      'idempotency_key',btrim(p_idempotency_key)));
  return jsonb_build_object('settlement_id',v_settlement.id,'status',v_settlement.status,
    'invoice_status','paid','created',true);
end $$;
revoke all on function public.procurement_reconcile_supplier_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.procurement_reconcile_supplier_payment(uuid,text,text,uuid) to service_role;

commit;
