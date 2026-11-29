-- POS payment core: account-aware checkout gate + Midtrans intent/event ledger.
alter table public.pos_sales drop constraint if exists pos_sales_payment_method_check;
alter table public.pos_sales add constraint pos_sales_payment_method_check
  check (payment_method = any (array['cash','bank_transfer','qris','midtrans','split']::text[]));
alter table public.pos_sale_tenders drop constraint if exists pos_sale_tenders_payment_method_check;
alter table public.pos_sale_tenders add constraint pos_sale_tenders_payment_method_check
  check (payment_method = any (array['cash','bank_transfer','qris','midtrans']::text[]));

create or replace function public.enforce_pos_tenant_payment_policy()
returns trigger
language plpgsql
set search_path = ''
as $$
declare v_tenant_id uuid; v_account_type text;
begin
  select b.tenant_id, t.account_type into v_tenant_id, v_account_type
  from public.branches b join public.tenants t on t.id=b.tenant_id
  where b.id=new.branch_id;
  if v_tenant_id is null or v_account_type is null then
    raise exception using errcode='23503',message='POS_TENANT_PAYMENT_POLICY_UNRESOLVED';
  end if;
  if not public.pos_actor_can_access_branch(new.cashier_user_id,v_tenant_id,new.branch_id) then
    raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
  end if;
  if new.payment_method not in ('cash','midtrans','bank_transfer','qris') then
    raise exception using errcode='22023',message='POS_PAYMENT_METHOD_INVALID';
  end if;
  if new.payment_method in ('bank_transfer','qris') and v_account_type <> 'reseller' then
    raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_RESELLER_ONLY';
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
$$;
revoke all on function public.enforce_pos_tenant_payment_policy() from public,anon,authenticated,service_role;
drop trigger if exists a_pos_sales_tenant_payment_policy on public.pos_sales;
create trigger a_pos_sales_tenant_payment_policy
before insert on public.pos_sales
for each row execute function public.enforce_pos_tenant_payment_policy();

-- The underlying atomic sale routine must accept Midtrans. The trigger above
-- decides pending vs paid and enforces the account-type policy on every insert.
do $$
declare v_def text; v_old text; v_new text;
begin
  select pg_get_functiondef('public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure) into v_def;
  v_old := $old$if p_payment_method not in ('cash','bank_transfer','qris') then raise exception 'invalid_payment_method'; end if;$old$;
  v_new := $new$if p_payment_method not in ('cash','bank_transfer','qris','midtrans') then raise exception 'invalid_payment_method'; end if;$new$;
  if position(v_old in v_def)=0 then raise exception 'POS_CREATE_SALE_METHOD_GUARD_NOT_FOUND'; end if;
  execute replace(v_def,v_old,v_new);
end $$;

-- Permit only the new, account-aware non-cash methods through the authoritative
-- order/fulfillment RPC. Tender allocations remain a separate verified operation.
do $$
declare v_def text; v_old text; v_new text; v_decl text;
begin
  select pg_get_functiondef('public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure) into v_def;
  v_decl := 'v_branch public.branches%rowtype;';
  if position(v_decl in v_def)=0 then raise exception 'POS_ORDER_BRANCH_DECLARATION_NOT_FOUND'; end if;
  v_def := replace(v_def,v_decl,v_decl || E'\n v_account_type text;');
  v_old := $old$ -- Until signed provider events, verified tender allocation and settlement RPCs are deployed,
 -- only cash checkout is allowed. Never create a paid sale from an unverified non-cash tender.
 if p_payment_method<>'cash' then
  raise exception using errcode='42501',message='POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED';
 end if;
 if p_tenders is not null and jsonb_typeof(p_tenders)='array' and jsonb_array_length(p_tenders)>0 then
  raise exception using errcode='42501',message='POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED';
 end if;$old$;
  v_new := $new$ select t.account_type into v_account_type from public.tenants t where t.id=p_tenant_id;
 if not found then raise exception using errcode='23503',message='POS_TENANT_NOT_FOUND'; end if;
 if p_payment_method not in ('cash','midtrans','bank_transfer','qris') then
  raise exception using errcode='22023',message='POS_PAYMENT_METHOD_INVALID';
 end if;
 if p_payment_method in ('bank_transfer','qris') and v_account_type <> 'reseller' then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_RESELLER_ONLY';
 end if;
 if p_payment_method <> 'cash' and p_tenders is not null
    and jsonb_typeof(p_tenders)='array' and jsonb_array_length(p_tenders)>0 then
  raise exception using errcode='42501',message='POS_SPLIT_TENDER_PROVIDER_VERIFICATION_REQUIRED';
 end if;$new$;
  if position(v_old in v_def)=0 then raise exception 'POS_ORDER_PAYMENT_GUARD_NOT_FOUND'; end if;
  execute replace(v_def,v_old,v_new);
end $$;

create table if not exists public.pos_payment_intents (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null references public.branches(id) on delete restrict,
  sale_id uuid not null references public.pos_sales(id) on delete restrict,
  provider_id text not null check (provider_id='midtrans'),
  provider_order_id text not null unique,
  amount_idr bigint not null check (amount_idr > 0),
  currency text not null default 'IDR' check (currency='IDR'),
  status text not null default 'pending' check (status in ('pending','paid','failed','expired','cancelled','refunded')),
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id,idempotency_key),
  unique (sale_id)
);
create index if not exists pos_payment_intents_tenant_status_created_idx
  on public.pos_payment_intents(tenant_id,status,created_at desc);
create index if not exists pos_payment_intents_branch_created_idx
  on public.pos_payment_intents(branch_id,created_at desc);

create table if not exists public.pos_provider_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null references public.branches(id) on delete restrict,
  sale_id uuid not null references public.pos_sales(id) on delete restrict,
  payment_intent_id uuid not null references public.pos_payment_intents(id) on delete restrict,
  provider_id text not null check (provider_id='midtrans'),
  provider_event_id text not null,
  provider_transaction_id text,
  payload_hash text not null check (payload_hash ~ '^[0-9a-f]{64}$'),
  signature_verified boolean not null check (signature_verified),
  amount_idr bigint not null check (amount_idr > 0),
  currency text not null check (currency='IDR'),
  transaction_status text not null,
  status_code text not null,
  fraud_status text,
  applied boolean not null default false,
  received_at timestamptz not null default now(),
  applied_at timestamptz,
  unique(provider_id,provider_event_id)
);
create index if not exists pos_provider_events_tenant_sale_idx
  on public.pos_provider_events(tenant_id,sale_id,received_at desc);
create index if not exists pos_provider_events_intent_idx
  on public.pos_provider_events(payment_intent_id,received_at desc);

alter table public.pos_payment_intents enable row level security;
alter table public.pos_provider_events enable row level security;
drop policy if exists pos_payment_intents_deny_direct_client_access on public.pos_payment_intents;
create policy pos_payment_intents_deny_direct_client_access on public.pos_payment_intents
  for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_provider_events_deny_direct_client_access on public.pos_provider_events;
create policy pos_provider_events_deny_direct_client_access on public.pos_provider_events
  for all to anon,authenticated using(false) with check(false);
revoke all on public.pos_payment_intents,public.pos_provider_events from public,anon,authenticated;
grant all on public.pos_payment_intents,public.pos_provider_events to service_role;

create or replace function public.pos_create_payment_intent_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,
 p_idempotency_key text,p_payment_method text,p_provider_id text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_intent public.pos_payment_intents%rowtype;
 v_order_id text; v_fingerprint text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method<>'midtrans' or p_provider_id<>'midtrans' then raise exception using errcode='22023',message='POS_PAYMENT_PROVIDER_INVALID';end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then raise exception using errcode='22023',message='POS_PAYMENT_IDEMPOTENCY_INVALID';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
 join public.tenants t on t.id=b.tenant_id
 where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id
  and s.payment_method='midtrans' and s.payment_status='pending' for update of s;
 if not found then raise exception using errcode='P0002',message='POS_PENDING_MIDTRANS_SALE_NOT_FOUND';end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'method',p_payment_method,'provider',p_provider_id)::text,'sha256'),'hex');
 select * into v_intent from public.pos_payment_intents where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_intent.sale_id<>p_sale_id or v_intent.amount_idr<>v_sale.total_idr then raise exception using errcode='23505',message='POS_PAYMENT_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('intentId',v_intent.id,'tenantId',v_intent.tenant_id,'branchId',v_intent.branch_id,'saleId',v_intent.sale_id,
   'providerOrderId',v_intent.provider_order_id,'amountIdr',v_intent.amount_idr,'status',v_intent.status,'idempotentReplay',true);
 end if;
 if exists(select 1 from public.pos_payment_intents where sale_id=p_sale_id) then raise exception using errcode='23505',message='POS_PAYMENT_INTENT_ALREADY_EXISTS';end if;
 v_order_id:='DLC-'||replace(p_sale_id::text,'-','');
 insert into public.pos_payment_intents(tenant_id,branch_id,sale_id,provider_id,provider_order_id,amount_idr,idempotency_key,created_by)
 values(p_tenant_id,p_branch_id,p_sale_id,'midtrans',v_order_id,v_sale.total_idr,p_idempotency_key,p_actor_user_id)
 returning * into v_intent;
 return jsonb_build_object('intentId',v_intent.id,'tenantId',v_intent.tenant_id,'branchId',v_intent.branch_id,'saleId',v_intent.sale_id,
  'providerOrderId',v_intent.provider_order_id,'amountIdr',v_intent.amount_idr,'status',v_intent.status,'idempotentReplay',false);
end $$;
revoke all on function public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text) to service_role;

create or replace function public.pos_apply_provider_event_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_provider_id text,p_event_id text,p_timestamp text,
 p_signature_verified boolean,p_payload_hash text,p_sale_id uuid,p_amount_idr bigint,
 p_provider_order_id text,p_provider_transaction_id text,p_transaction_status text,p_status_code text,p_fraud_status text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_intent public.pos_payment_intents%rowtype; v_sale public.pos_sales%rowtype;
 v_event public.pos_provider_events%rowtype; v_existing_hash text; v_sequence smallint;
 v_paid boolean; v_branch_tenant uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_provider_id<>'midtrans' or p_signature_verified is distinct from true
  or p_payload_hash !~ '^[0-9a-f]{64}$' or p_event_id is null or length(p_event_id)>180
  or p_provider_order_id is null or p_provider_transaction_id is null
  or p_amount_idr is null or p_amount_idr<=0 then
  raise exception using errcode='22023',message='POS_PROVIDER_EVENT_INVALID';
 end if;
 select tenant_id into v_branch_tenant from public.branches where id=p_branch_id;
 if v_branch_tenant is distinct from p_tenant_id then raise exception using errcode='42501',message='POS_PROVIDER_EVENT_TENANT_SCOPE_DENIED';end if;
 perform pg_advisory_xact_lock(hashtextextended('midtrans:'||p_event_id,0));
 select * into v_event from public.pos_provider_events where provider_id='midtrans' and provider_event_id=p_event_id for update;
 if found then
  if v_event.payload_hash<>p_payload_hash then raise exception using errcode='23505',message='POS_PROVIDER_EVENT_REPLAY_HASH_MISMATCH';end if;
  return jsonb_build_object('status','duplicate','eventId',p_event_id,'saleId',v_event.sale_id);
 end if;
 select * into v_intent from public.pos_payment_intents
 where tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id
  and provider_order_id=p_provider_order_id and provider_id='midtrans' for update;
 if not found then raise exception using errcode='P0002',message='POS_PAYMENT_INTENT_NOT_FOUND';end if;
 if v_intent.amount_idr<>p_amount_idr then raise exception using errcode='23514',message='POS_PROVIDER_AMOUNT_MISMATCH';end if;
 select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
 if not found or v_sale.total_idr<>p_amount_idr then raise exception using errcode='23514',message='POS_SALE_AMOUNT_MISMATCH';end if;
 v_paid:=p_status_code='200' and lower(p_transaction_status) in ('settlement','capture')
  and (p_fraud_status is null or lower(p_fraud_status)='accept');
 insert into public.pos_provider_events(tenant_id,branch_id,sale_id,payment_intent_id,provider_id,provider_event_id,
  provider_transaction_id,payload_hash,signature_verified,amount_idr,currency,transaction_status,status_code,fraud_status,applied,applied_at)
 values(p_tenant_id,p_branch_id,p_sale_id,v_intent.id,'midtrans',p_event_id,p_provider_transaction_id,p_payload_hash,true,
  p_amount_idr,'IDR',lower(p_transaction_status),p_status_code,lower(p_fraud_status),v_paid,case when v_paid then now() else null end)
 returning * into v_event;
 if v_paid then
  if v_sale.payment_status not in ('pending','paid') then raise exception using errcode='23514',message='POS_SALE_NOT_PAYABLE';end if;
  if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
  insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
  values(p_sale_id,p_branch_id,v_sequence,'midtrans',p_amount_idr,left(p_provider_transaction_id,120),v_sale.cashier_user_id);
  update public.pos_payment_intents set status='paid',updated_at=now() where id=v_intent.id;
  if not exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id) then
   insert into public.pos_sale_receipts(sale_id,branch_id,receipt_version,snapshot,created_by)
   values(p_sale_id,p_branch_id,1,jsonb_build_object('sale',to_jsonb(v_sale),
    'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb) from public.pos_sale_items i where i.sale_id=p_sale_id),
    'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb) from public.pos_sale_tenders t where t.sale_id=p_sale_id),
    'provider',jsonb_build_object('id','midtrans','transaction_id',p_provider_transaction_id,'event_id',p_event_id,'payload_hash',p_payload_hash)),
    v_sale.cashier_user_id);
  end if;
  insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
  values('POSPAY-'||left(v_sale.transaction_code,45),p_branch_id,'pos_sale_payment',p_sale_id,current_date,'Midtrans Clearing','Sales Revenue',p_amount_idr,
   'Midtrans payment for '||v_sale.transaction_code,'posted',v_sale.cashier_user_id)
  on conflict do nothing;
 end else
  if lower(p_transaction_status) in ('deny','cancel','expire','failure') then
   update public.pos_payment_intents set status=case when lower(p_transaction_status)='expire' then 'expired' else 'failed' end,updated_at=now()
   where id=v_intent.id and status='pending';
  end if;
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(null,'midtrans_provider_event_applied','pos_provider_event',v_event.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'provider_event_id',p_event_id,
   'transaction_status',p_transaction_status,'status_code',p_status_code,'amount_idr',p_amount_idr,'applied',v_paid,'payload_hash',p_payload_hash));
 return jsonb_build_object('status',case when v_paid then 'applied' else 'recorded' end,'eventId',p_event_id,'saleId',p_sale_id,'paymentStatus',case when v_paid then 'paid' else 'pending' end);
end $$;
revoke all on function public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text) to service_role;

create unique index if not exists finance_journal_pos_payment_source_uidx
 on public.finance_journal_entries(source_type,source_id) where source_type='pos_sale_payment';
