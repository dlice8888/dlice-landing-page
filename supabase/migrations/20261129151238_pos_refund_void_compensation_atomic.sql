-- POS refunds, unpaid-sale void and compensation, plus partial-refund recognition.
alter table public.refund_records
 add column if not exists tenant_id uuid references public.tenants(id) on delete restrict,
 add column if not exists idempotency_key text,
 add column if not exists payload_fingerprint text;
 uuid references public.tenants(id) on delete restrict;
create index if not exists refund_records_tenant_branch_created_idx
 on public.refund_records(tenant_id,branch_id,requested_at desc);
create unique index if not exists refund_records_tenant_idempotency_uidx
 on public.refund_records(tenant_id,idempotency_key) where tenant_id is not null and idempotency_key is not null;
create unique index if not exists finance_journal_pos_refund_source_uidx
 on public.finance_journal_entries(source_type,source_id) where source_type='pos_refund';

create table if not exists public.pos_refund_items (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 refund_id uuid not null references public.refund_records(id) on delete restrict,
 sale_item_id uuid not null references public.pos_sale_items(id) on delete restrict,
 quantity integer not null check(quantity>0),
 amount_idr bigint not null check(amount_idr>0),
 created_at timestamptz not null default now(),
 unique(refund_id,sale_item_id)
);
create index if not exists pos_refund_items_tenant_sale_item_idx on public.pos_refund_items(tenant_id,sale_item_id);
create index if not exists pos_refund_items_branch_created_idx on public.pos_refund_items(branch_id,created_at desc);

create table if not exists public.pos_refund_process_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 refund_id uuid not null references public.refund_records(id) on delete restrict,
 idempotency_key text not null,
 payload_fingerprint text not null check(payload_fingerprint ~ '^[0-9a-f]{64}$'),
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_refund_process_requests_refund_idx on public.pos_refund_process_requests(refund_id);

create table if not exists public.pos_sale_void_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 idempotency_key text not null,
 reason text not null check(length(btrim(reason)) between 8 and 500),
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key),
 unique(sale_id)
);
create index if not exists pos_sale_void_requests_branch_created_idx on public.pos_sale_void_requests(branch_id,created_at desc);

alter table public.pos_refund_items enable row level security;
alter table public.pos_refund_process_requests enable row level security;
alter table public.pos_sale_void_requests enable row level security;
drop policy if exists pos_refund_items_deny_direct_client_access on public.pos_refund_items;
create policy pos_refund_items_deny_direct_client_access on public.pos_refund_items for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_refund_process_requests_deny_direct_client_access on public.pos_refund_process_requests;
create policy pos_refund_process_requests_deny_direct_client_access on public.pos_refund_process_requests for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_sale_void_requests_deny_direct_client_access on public.pos_sale_void_requests;
create policy pos_sale_void_requests_deny_direct_client_access on public.pos_sale_void_requests for all to anon,authenticated using(false) with check(false);
revoke all on public.pos_refund_items,public.pos_refund_process_requests,public.pos_sale_void_requests from public,anon,authenticated;
grant all on public.pos_refund_items,public.pos_refund_process_requests,public.pos_sale_void_requests to service_role;

-- Payment recognition remains immutable after first successful payment, but allows
-- the derived paid -> partially_refunded -> refunded lifecycle.
create or replace function public.set_pos_sale_payment_recognition()
returns trigger
language plpgsql
set search_path=''
as $$
declare v_timezone text;v_cutoff time;v_policy_version integer;
begin
 select b.timezone,coalesce(p.cutoff_time,time '00:00'),coalesce(p.policy_version,1)
 into v_timezone,v_cutoff,v_policy_version
 from public.branches b left join public.branch_business_day_policies p
  on p.tenant_id=b.tenant_id and p.branch_id=b.id
 where b.id=new.branch_id;
 if v_timezone is null then raise exception using errcode='23503',message='POS_SALE_BRANCH_TIMEZONE_REQUIRED';end if;
 if tg_op='INSERT' and new.payment_status='refunded' then
  raise exception using errcode='23514',message='POS_SALE_REFUND_REQUIRES_PAID_SOURCE';
 elsif tg_op='UPDATE' and old.payment_status in ('paid','partially_refunded','refunded') then
  if new.branch_id is distinct from old.branch_id then raise exception using errcode='42501',message='POS_SALE_PAID_BRANCH_IMMUTABLE';end if;
  if new.paid_at is distinct from old.paid_at or new.paid_at_source is distinct from old.paid_at_source
    or new.business_date is distinct from old.business_date
    or new.business_day_cutoff is distinct from old.business_day_cutoff
    or new.business_day_policy_version is distinct from old.business_day_policy_version then
   raise exception using errcode='42501',message='POS_SALE_PAYMENT_RECOGNITION_IMMUTABLE';
  end if;
  if old.payment_status='refunded' and new.payment_status<>'refunded' then
   raise exception using errcode='23514',message='POS_SALE_REFUND_CANNOT_REOPEN_PAYMENT';
  elsif new.payment_status not in ('paid','partially_refunded','refunded') then
   raise exception using errcode='23514',message='POS_SALE_PAID_STATUS_TERMINAL';
  end if;
  new.paid_at:=old.paid_at;new.paid_at_source:=old.paid_at_source;new.business_date:=old.business_date;
  new.business_day_cutoff:=old.business_day_cutoff;new.business_day_policy_version:=old.business_day_policy_version;
 elsif new.payment_status='paid' then
  new.paid_at:=now();new.paid_at_source:='payment_transition';
  new.business_day_cutoff:=v_cutoff;new.business_day_policy_version:=v_policy_version;
  new.business_date:=(new.paid_at at time zone v_timezone-v_cutoff)::date;
 else
  new.paid_at:=null;new.paid_at_source:=null;new.business_date:=null;
  new.business_day_cutoff:=null;new.business_day_policy_version:=null;
 end if;
 return new;
end $$;

create or replace function public.pos_request_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,
 p_idempotency_key text,p_amount_idr bigint,p_reason text,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_amount_idr is null or p_amount_idr<=0 or p_reason is null or length(btrim(p_reason)) not between 8 and 500
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100 then
  raise exception using errcode='22023',message='POS_REFUND_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'amount',p_amount_idr,'reason',btrim(p_reason),'items',p_items)::text,'sha256'),'hex');
 select * into v_existing from public.refund_records where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_REFUND_IDEMPOTENCY_MISMATCH';end if;
  select id into v_approval_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_sale_item_id:=nullif(v_item->>'sale_item_id','')::uuid;
  v_qty:=nullif(v_item->>'quantity','')::integer;
  v_line_amount:=nullif(v_item->>'amount_idr','')::bigint;
  if v_sale_item_id is null or v_qty is null or v_qty<=0 or v_line_amount is null or v_line_amount<=0 then
   raise exception using errcode='22023',message='POS_REFUND_ITEM_INVALID';
  end if;
  select quantity into v_sold_qty from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;
  select coalesce(sum(ri.quantity),0)::integer into v_refunded_qty
   from public.pos_refund_items ri join public.refund_records rr on rr.id=ri.refund_id
   where ri.sale_item_id=v_sale_item_id and rr.status in ('requested','approved','processed');
  if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;
 end loop;
 if v_sum<>p_amount_idr or p_amount_idr>v_sale.total_idr then raise exception using errcode='23514',message='POS_REFUND_ITEM_TOTAL_MISMATCH';end if;
 insert into public.refund_records(refund_code,order_id,payment_record_id,pos_sale_id,branch_id,tenant_id,amount_idr,reason,status,requested_by,idempotency_key,payload_fingerprint)
 values('DLC-RF-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  null,null,p_sale_id,p_branch_id,p_tenant_id,p_amount_idr,btrim(p_reason),'requested',p_actor_user_id,btrim(p_idempotency_key),v_fp)
 returning * into v_refund;
 for v_item in select value from jsonb_array_elements(p_items) loop
  insert into public.pos_refund_items(tenant_id,branch_id,refund_id,sale_item_id,quantity,amount_idr)
  values(p_tenant_id,p_branch_id,v_refund.id,(v_item->>'sale_item_id')::uuid,(v_item->>'quantity')::integer,(v_item->>'amount_idr')::bigint);
 end loop;
 select id into v_approval_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_requested','refund_record',v_refund.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'amount_idr',p_amount_idr,'approval_id',v_approval_id));
 return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);
end $$;
revoke all on function public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb) from public,anon,authenticated;
grant execute on function public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb) to service_role;

create or replace function public.pos_decide_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_refund_id uuid,
 p_decision text,p_reason text,p_expected_version integer
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_refund public.refund_records%rowtype; v_approval public.executive_approval_requests%rowtype;
 v_claim jsonb; v_decision jsonb; v_normalized text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_REFUND_DECISION_INVALID';
 end if;
 select * into v_refund from public.refund_records where id=p_refund_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found or v_refund.status<>'requested' then raise exception using errcode='23514',message='POS_REFUND_NOT_REQUESTED';end if;
 select * into v_approval from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=p_refund_id
  order by created_at desc limit 1 for update;
 if not found then raise exception using errcode='P0002',message='POS_REFUND_APPROVAL_NOT_FOUND';end if;
 if p_expected_version is not null and v_approval.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 v_claim:=public.claim_approval(p_actor_user_id,p_tenant_id,array[p_branch_id],v_approval.id,v_approval.version);
 v_normalized:=case when p_decision in ('approve','approved') then 'approve' else 'reject' end;
 v_decision:=public.decide_approval(p_actor_user_id,p_tenant_id,array[p_branch_id],v_approval.id,v_normalized,btrim(p_reason),(v_claim->>'version')::integer);
 select * into v_refund from public.refund_records where id=p_refund_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_'||v_normalized,'refund_record',p_refund_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'approval_id',v_approval.id,'approval_version',v_decision->>'version'));
 return jsonb_build_object('refundId',p_refund_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_refund.status,'approvalId',v_approval.id);
end $$;
revoke all on function public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer) to service_role;

create or replace function public.pos_process_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_refund_id uuid,
 p_idempotency_key text,p_provider_reference text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_provider_reference is null or length(btrim(p_provider_reference)) not between 1 and 180 then
  raise exception using errcode='22023',message='POS_REFUND_PROCESS_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'refund_id',p_refund_id,'provider_reference',btrim(p_provider_reference))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_refund_process_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_REFUND_PROCESS_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 select * into v_refund from public.refund_records where id=p_refund_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found or v_refund.status<>'approved' then raise exception using errcode='23514',message='POS_REFUND_NOT_APPROVED';end if;
 if v_refund.requested_by=p_actor_user_id or v_refund.reviewed_by=p_actor_user_id then
  raise exception using errcode='42501',message='POS_REFUND_PROCESSOR_SEPARATION_OF_DUTIES';
 end if;
 update public.refund_records set status='processed',processed_by=p_actor_user_id,external_reference=btrim(p_provider_reference),processed_at=now()
  where id=p_refund_id and status='approved';
 select * into v_sale from public.pos_sales where id=v_refund.pos_sale_id and branch_id=p_branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_REFUND_SALE_NOT_FOUND';end if;
 select coalesce(sum(amount_idr),0)::bigint into v_refunded from public.refund_records
  where pos_sale_id=v_sale.id and status='processed';
 update public.pos_sales set payment_status=case when v_refunded>=v_sale.total_idr then 'refunded' else 'partially_refunded' end
  where id=v_sale.id and payment_status in ('paid','partially_refunded');
 v_credit_account:=case v_sale.payment_method when 'cash' then 'Cash on Hand' when 'bank_transfer' then 'Bank Clearing'
  when 'qris' then 'QRIS Clearing' else 'Midtrans Clearing' end;
 insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
 values(left('POSREFUND-'||v_refund.refund_code,60),p_branch_id,'pos_refund',p_refund_id,current_date,'Sales Returns',v_credit_account,
  v_refund.amount_idr,'POS refund '||v_refund.refund_code,'posted',p_actor_user_id)
 on conflict do nothing;
 v_response:=jsonb_build_object('refundId',p_refund_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','processed',
  'processedAmountIdr',v_refund.amount_idr,'salePaymentStatus',case when v_refunded>=v_sale.total_idr then 'refunded' else 'partially_refunded' end);
 insert into public.pos_refund_process_requests(tenant_id,refund_id,idempotency_key,payload_fingerprint,response)
 values(p_tenant_id,p_refund_id,btrim(p_idempotency_key),v_fp,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_processed','refund_record',p_refund_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_sale.id,'amount_idr',v_refund.amount_idr,'provider_reference',btrim(p_provider_reference)));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $$;
revoke all on function public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

create or replace function public.pos_void_sale_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,
 p_idempotency_key text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_existing public.pos_sale_void_requests%rowtype;
 v_movement public.stock_movements%rowtype; v_ticket public.kitchen_tickets%rowtype;
 v_response jsonb; v_restored integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_SALE_VOID_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_sale_void_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.sale_id<>p_sale_id or v_existing.reason<>btrim(p_reason) then raise exception using errcode='23505',message='POS_SALE_VOID_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status<>'pending' then raise exception using errcode='23514',message='POS_SALE_NOT_VOIDABLE';end if;
 if exists(select 1 from public.pos_sale_tenders where sale_id=p_sale_id) then raise exception using errcode='23514',message='POS_SALE_HAS_TENDER';end if;
 if exists(select 1 from public.pos_payment_intents where sale_id=p_sale_id and status='pending') then
  raise exception using errcode='55000',message='POS_MIDTRANS_CANCEL_PROVIDER_REQUIRED';
 end if;
 if exists(select 1 from public.pos_manual_payment_submissions s left join public.pos_manual_payment_decisions d on d.submission_id=s.id
  where s.sale_id=p_sale_id and (d.id is null or d.decision='approved')) then
  raise exception using errcode='55000',message='POS_MANUAL_PAYMENT_SUBMISSION_MUST_BE_RESOLVED';
 end if;
 if exists(select 1 from public.kitchen_tickets where pos_sale_id=p_sale_id and status not in ('queued','accepted','cancelled')) then
  raise exception using errcode='55000',message='POS_KITCHEN_TICKET_ALREADY_IN_PRODUCTION';
 end if;
 for v_movement in select * from public.stock_movements where reference_type='pos_sale' and reference_id=p_sale_id and movement_type='issue' for update loop
  update public.branch_inventory set on_hand=on_hand+v_movement.quantity,updated_at=now()
   where branch_id=v_movement.branch_id and inventory_item_id=v_movement.inventory_item_id;
  if not found then raise exception using errcode='23503',message='POS_VOID_INVENTORY_BALANCE_NOT_FOUND';end if;
  insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
  values(v_movement.branch_id,v_movement.inventory_item_id,'adjustment_in',v_movement.quantity,'pos_sale_void',p_sale_id,
   'Reversal of issue movement '||v_movement.id::text||' for voided sale '||v_sale.transaction_code,p_actor_user_id);
  v_restored:=v_restored+1;
 end loop;
 for v_ticket in select * from public.kitchen_tickets where pos_sale_id=p_sale_id and status in ('queued','accepted') for update loop
  update public.kitchen_tickets set status='cancelled',cancelled_at=now(),version=version+1,updated_at=now() where id=v_ticket.id;
  insert into public.kitchen_ticket_events(tenant_id,branch_id,ticket_id,actor_user_id,old_status,new_status,expected_version,source_event_id,notes)
  values(p_tenant_id,p_branch_id,v_ticket.id,p_actor_user_id,v_ticket.status,'cancelled',v_ticket.version,
   'pos-void:'||p_sale_id::text||':'||v_ticket.id::text,btrim(p_reason)) on conflict do nothing;
 end loop;
 update public.pos_sales set payment_status='voided' where id=p_sale_id and branch_id=p_branch_id;
 update public.pos_payment_intents set status='cancelled',updated_at=now() where sale_id=p_sale_id and status in ('failed','expired');
 v_response:=jsonb_build_object('saleId',p_sale_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','voided','restoredStockMovements',v_restored);
 insert into public.pos_sale_void_requests(tenant_id,branch_id,sale_id,idempotency_key,reason,actor_user_id,response)
 values(p_tenant_id,p_branch_id,p_sale_id,btrim(p_idempotency_key),btrim(p_reason),p_actor_user_id,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_sale_voided','pos_sale',p_sale_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'reason',btrim(p_reason),'restored_stock_movements',v_restored));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $$;
revoke all on function public.pos_void_sale_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_void_sale_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;
