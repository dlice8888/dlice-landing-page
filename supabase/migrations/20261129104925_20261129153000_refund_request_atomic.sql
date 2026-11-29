begin;

alter table public.pos_sales drop constraint if exists pos_sales_payment_status_check;
alter table public.pos_sales add constraint pos_sales_payment_status_check
 check(payment_status in ('paid','pending','partially_refunded','refunded','voided'));

alter table public.refund_records
  add column if not exists idempotency_key text,
  add column if not exists payload_fingerprint text;

-- Preserve the original refund ceiling guard and extend final-record immutability
-- to the new idempotency identity fields.
create or replace function public.erp_guard_refund_amount()
returns trigger language plpgsql set search_path=''
as $fn$
declare
 v_order_id uuid;
 v_source_branch_id uuid;
 v_paid_total bigint;
 v_already_refunded bigint;
 v_sale_total bigint;
begin
 if tg_op='UPDATE' and old.status in ('processed','rejected') then
  if new.status<>old.status or new.amount_idr<>old.amount_idr or new.reason<>old.reason
   or new.payment_record_id is distinct from old.payment_record_id
   or new.pos_sale_id is distinct from old.pos_sale_id
   or new.order_id is distinct from old.order_id
   or new.branch_id is distinct from old.branch_id
   or new.requested_by<>old.requested_by
   or new.reviewed_by is distinct from old.reviewed_by
   or new.processed_by is distinct from old.processed_by
   or new.external_reference is distinct from old.external_reference
   or new.idempotency_key is distinct from old.idempotency_key
   or new.payload_fingerprint is distinct from old.payload_fingerprint then
   raise exception 'final_refund_status_immutable';
  end if;
  return new;
 end if;
 if tg_op='INSERT' and new.status<>'requested' then
  raise exception 'refund_initial_status_must_be_requested';
 end if;
 if new.status not in ('requested','approved','processed') then return new;end if;
 if new.status='processed' and tg_op<>'UPDATE' then
  raise exception 'refund_approval_required';
 end if;
 if tg_op='UPDATE' and new.status='processed' then
  if old.status<>'approved' then raise exception 'refund_approval_required';end if;
  if new.reviewed_by is null or new.processed_by is null or new.processed_by=new.requested_by
    or new.processed_by=new.reviewed_by
    or nullif(btrim(new.external_reference),'') is null then
   raise exception 'refund_processor_separation_of_duties_or_provider_reference_required';
  end if;
 end if;

 if new.pos_sale_id is not null and (new.order_id is not null or new.payment_record_id is not null) then
  raise exception 'refund_source_ambiguous';
 end if;
 if new.payment_record_id is not null then
  select p.order_id,o.branch_id into v_order_id,v_source_branch_id
  from public.payment_records p join public.orders o on o.id=p.order_id
  where p.id=new.payment_record_id and p.status in ('paid','refunded') for update of p,o;
  if not found or (new.order_id is not null and new.order_id is distinct from v_order_id) then
   raise exception 'refund_payment_record_not_paid_or_order_mismatch';
  end if;
 elsif new.order_id is not null then
  select o.branch_id into v_source_branch_id from public.orders o where o.id=new.order_id for update;
  if not found then raise exception 'refund_order_not_found';end if;
  v_order_id:=new.order_id;
 end if;
 if v_order_id is not null and new.branch_id is distinct from v_source_branch_id then
  raise exception 'refund_source_branch_mismatch';
 end if;

 if v_order_id is not null then
  perform 1 from public.orders where id=v_order_id for update;
  select coalesce(sum(p.amount_idr),0)::bigint into v_paid_total
   from public.payment_records p where p.order_id=v_order_id and p.status in ('paid','refunded');
  select coalesce(sum(r.amount_idr),0)::bigint into v_already_refunded
   from public.refund_records r where r.order_id=v_order_id
    and r.status in ('requested','approved','processed') and r.id is distinct from new.id;
  if v_paid_total<=0 or new.amount_idr>v_paid_total-v_already_refunded then
   raise exception 'refund_exceeds_remaining_balance';
  end if;
 elsif new.pos_sale_id is not null then
  perform 1 from public.pos_sales where id=new.pos_sale_id for update;
  select total_idr,branch_id into v_sale_total,v_source_branch_id from public.pos_sales where id=new.pos_sale_id
   and payment_status in ('paid','partially_refunded');
  if new.branch_id is distinct from v_source_branch_id then raise exception 'refund_source_branch_mismatch';end if;
  select coalesce(sum(r.amount_idr),0)::bigint into v_already_refunded
   from public.refund_records r where r.pos_sale_id=new.pos_sale_id
    and r.status in ('requested','approved','processed') and r.id is distinct from new.id;
  if v_sale_total is null or new.amount_idr>v_sale_total-v_already_refunded then
   raise exception 'refund_exceeds_remaining_balance';
  end if;
 else
  raise exception 'refund_source_required';
 end if;
 return new;
end $fn$;

create unique index if not exists refund_records_request_idempotency_idx
  on public.refund_records(branch_id,requested_by,idempotency_key)
  where idempotency_key is not null;

create or replace function public.erp_create_refund_request_atomic(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_actor_user_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_amount_idr bigint,
  p_reason text,
  p_idempotency_key text
) returns jsonb
language plpgsql security invoker set search_path=''
as $fn$
declare
  v_order_id uuid;
  v_payment_id uuid;
  v_pos_sale_id uuid;
  v_source_amount bigint;
  v_source_branch uuid;
  v_remaining bigint;
  v_payment_remaining bigint;
  v_order_remaining bigint;
  v_refund public.refund_records%rowtype;
  v_fingerprint text;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='REFUND_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null
    or p_source_id is null or p_source_type is null or p_source_type not in ('order','payment_record','pos_sale')
    or p_amount_idr is null or p_amount_idr<=0
    or length(btrim(coalesce(p_reason,'')))<8 or length(p_reason)>500
    or p_idempotency_key is null or length(btrim(p_idempotency_key))<8
    or length(p_idempotency_key)>120 then
    raise exception using errcode='22023',message='REFUND_REQUEST_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='REFUND_BRANCH_SCOPE_DENIED';
  end if;

  if p_source_type='order' then
    select o.id,o.branch_id into v_order_id,v_source_branch
    from public.orders o
    join public.branches b on b.id=o.branch_id and b.tenant_id=p_tenant_id
    where o.id=p_source_id and o.branch_id=p_branch_id
      and o.payment_status in ('paid','partially_refunded')
    for update of o;
    if not found then raise exception using errcode='P0002',message='REFUND_PAID_ORDER_NOT_FOUND';end if;
    select coalesce(sum(p.amount_idr),0)::bigint into v_source_amount
    from public.payment_records p where p.order_id=v_order_id and p.status in ('paid','refunded');
  elsif p_source_type='payment_record' then
    select p.id,p.order_id,p.amount_idr,o.branch_id
      into v_payment_id,v_order_id,v_source_amount,v_source_branch
    from public.payment_records p
    join public.orders o on o.id=p.order_id
    join public.branches b on b.id=o.branch_id and b.tenant_id=p_tenant_id
    where p.id=p_source_id and o.branch_id=p_branch_id
      and p.status in ('paid','refunded') and o.payment_status in ('paid','partially_refunded')
    for update of p,o;
    if not found then raise exception using errcode='P0002',message='REFUND_PAID_PAYMENT_NOT_FOUND';end if;
  else
    select s.id,s.branch_id,s.total_idr into v_pos_sale_id,v_source_branch,v_source_amount
    from public.pos_sales s
    join public.branches b on b.id=s.branch_id and b.tenant_id=p_tenant_id
    where s.id=p_source_id and s.branch_id=p_branch_id
      and s.payment_status in ('paid','partially_refunded')
    for update of s;
    if not found then raise exception using errcode='P0002',message='REFUND_PAID_POS_SALE_NOT_FOUND';end if;
  end if;
  if v_source_branch is distinct from p_branch_id then
    raise exception using errcode='42501',message='REFUND_SOURCE_BRANCH_MISMATCH';
  end if;
  if coalesce(v_source_amount,0)<=0 then
    raise exception using errcode='55000',message='REFUND_PAID_AMOUNT_REQUIRED';
  end if;

  v_fingerprint:=encode(extensions.digest(jsonb_build_object(
    'tenant_id',p_tenant_id,'branch_id',p_branch_id,'source_type',p_source_type,
    'source_id',p_source_id,'amount_idr',p_amount_idr,'reason',btrim(p_reason)
  )::text,'sha256'),'hex');
  perform pg_advisory_xact_lock(hashtextextended(
    p_branch_id::text||':'||p_actor_user_id::text||':'||p_idempotency_key,0
  ));
  select * into v_refund from public.refund_records
  where branch_id=p_branch_id and requested_by=p_actor_user_id
    and idempotency_key=p_idempotency_key
  for update;
  if found then
    if v_refund.payload_fingerprint is distinct from v_fingerprint then
      raise exception using errcode='23505',message='REFUND_IDEMPOTENCY_PAYLOAD_MISMATCH';
    end if;
    if v_order_id is not null and v_payment_id is not null then
      select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_payment_remaining
      from public.refund_records r where r.payment_record_id=v_payment_id
       and r.status in ('requested','approved','processed');
      select greatest(coalesce(sum(p.amount_idr),0)-coalesce((
       select sum(r.amount_idr) from public.refund_records r
       where r.order_id=v_order_id and r.status in ('requested','approved','processed')
      ),0),0)::bigint into v_order_remaining
      from public.payment_records p where p.order_id=v_order_id and p.status in ('paid','refunded');
      v_remaining:=least(v_payment_remaining,v_order_remaining);
    elsif v_order_id is not null then
      select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
      from public.refund_records r where r.order_id=v_order_id
       and r.status in ('requested','approved','processed');
    else
      select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
      from public.refund_records r where r.pos_sale_id=v_pos_sale_id
       and r.status in ('requested','approved','processed');
    end if;
    return jsonb_build_object('refund',to_jsonb(v_refund),'remainingRefundableIdr',v_remaining,'idempotentReplay',true);
  end if;

  if v_order_id is not null and v_payment_id is not null then
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_payment_remaining
    from public.refund_records r where r.payment_record_id=v_payment_id
     and r.status in ('requested','approved','processed');
    select greatest(coalesce(sum(p.amount_idr),0)-coalesce((
      select sum(r.amount_idr) from public.refund_records r
      where r.order_id=v_order_id and r.status in ('requested','approved','processed')
    ),0),0)::bigint into v_order_remaining
    from public.payment_records p where p.order_id=v_order_id and p.status in ('paid','refunded');
    v_remaining:=least(v_payment_remaining,v_order_remaining);
  elsif v_order_id is not null then
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
    from public.refund_records r where r.order_id=v_order_id
     and r.status in ('requested','approved','processed');
  else
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
    from public.refund_records r where r.pos_sale_id=v_pos_sale_id
     and r.status in ('requested','approved','processed');
  end if;
  if p_amount_idr>v_remaining then
    raise exception using errcode='23514',message='REFUND_AMOUNT_EXCEEDS_REMAINING_BALANCE';
  end if;

  insert into public.refund_records(
    refund_code,order_id,payment_record_id,pos_sale_id,branch_id,amount_idr,
    reason,status,requested_by,idempotency_key,payload_fingerprint
  ) values (
    'RFD-'||to_char(now() at time zone 'UTC','YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
    v_order_id,case when p_source_type='payment_record' then v_payment_id else null end,
    v_pos_sale_id,p_branch_id,p_amount_idr,btrim(p_reason),'requested',p_actor_user_id,
    p_idempotency_key,v_fingerprint
  ) returning * into v_refund;

  if v_order_id is not null and v_payment_id is not null then
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_payment_remaining
    from public.refund_records r where r.payment_record_id=v_payment_id
     and r.status in ('requested','approved','processed');
    select greatest(coalesce(sum(p.amount_idr),0)-coalesce((
      select sum(r.amount_idr) from public.refund_records r
      where r.order_id=v_order_id and r.status in ('requested','approved','processed')
    ),0),0)::bigint into v_order_remaining
    from public.payment_records p where p.order_id=v_order_id and p.status in ('paid','refunded');
    v_remaining:=least(v_payment_remaining,v_order_remaining);
  elsif v_order_id is not null then
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
    from public.refund_records r where r.order_id=v_order_id
     and r.status in ('requested','approved','processed');
  else
    select greatest(v_source_amount-coalesce(sum(r.amount_idr),0),0)::bigint into v_remaining
    from public.refund_records r where r.pos_sale_id=v_pos_sale_id
     and r.status in ('requested','approved','processed');
  end if;
  return jsonb_build_object('refund',to_jsonb(v_refund),'remainingRefundableIdr',v_remaining,'idempotentReplay',false);
end $fn$;

revoke all on function public.erp_create_refund_request_atomic(uuid,uuid,uuid,text,uuid,bigint,text,text)
  from public,anon,authenticated;
grant execute on function public.erp_create_refund_request_atomic(uuid,uuid,uuid,text,uuid,bigint,text,text)
  to service_role;

commit;
