begin;

-- Atomic cancellation foundation. Paid cancellations create a normal Finance refund request;
-- no payment is marked refunded until the provider-confirmed refund processor commits.
alter table public.orders
  add column if not exists state_version integer not null default 1;

create table if not exists public.order_cancellation_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  order_id uuid not null references public.orders(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  reason text not null check (length(btrim(reason)) between 4 and 500),
  expected_version integer not null check (expected_version > 0),
  resulting_version integer not null check (resulting_version > expected_version),
  idempotency_key text not null check (length(idempotency_key) between 8 and 120),
  payload_fingerprint text not null,
  refund_record_id uuid references public.refund_records(id) on delete restrict,
  reservations_released integer not null default 0 check (reservations_released >= 0),
  result jsonb not null,
  created_at timestamptz not null default now(),
  foreign key (tenant_id, branch_id) references public.branches(tenant_id,id) on delete restrict,
  unique (tenant_id, actor_user_id, idempotency_key)
);
create index if not exists order_cancellation_requests_order_idx
  on public.order_cancellation_requests(tenant_id,order_id,created_at desc);

alter table public.order_cancellation_requests enable row level security;
alter table public.order_cancellation_requests force row level security;
drop policy if exists service_role_only on public.order_cancellation_requests;
create policy service_role_only on public.order_cancellation_requests
  for all to service_role using (true) with check (true);
revoke all on public.order_cancellation_requests from public,anon,authenticated;
grant select,insert on public.order_cancellation_requests to service_role;

create or replace function public.cancel_order_with_compensations(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_order_id uuid,
  p_actor_user_id uuid,
  p_tracking_token text,
  p_reason text,
  p_idempotency_key text,
  p_expected_version integer
) returns jsonb
language plpgsql security invoker set search_path=''
as $fn$
declare
  v_order public.orders%rowtype;
  v_payment public.payment_records%rowtype;
  v_existing public.order_cancellation_requests%rowtype;
  v_fingerprint text;
  v_refund_id uuid;
  v_released integer := 0;
  v_result jsonb;
  v_new_version integer;
  v_token_ok boolean := false;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_branch_id is null or p_order_id is null
    or p_actor_user_id is null or p_expected_version is null or p_expected_version < 1
    or p_idempotency_key is null or length(btrim(p_idempotency_key)) < 8
    or length(p_idempotency_key) > 120 or length(btrim(coalesce(p_reason,''))) < 4
    or length(p_reason) > 500 then
    raise exception using errcode='22023',message='ORDER_CANCEL_INPUT_INVALID';
  end if;

  v_fingerprint := encode(extensions.digest(jsonb_build_object(
    'tenant_id',p_tenant_id,'branch_id',p_branch_id,'order_id',p_order_id,
    'expected_version',p_expected_version,'reason',btrim(p_reason)
  )::text,'sha256'),'hex');

  perform pg_advisory_xact_lock(hashtextextended(
    p_tenant_id::text||':'||p_actor_user_id::text||':'||p_idempotency_key,0
  ));
  select * into v_existing
  from public.order_cancellation_requests
  where tenant_id=p_tenant_id and actor_user_id=p_actor_user_id
    and idempotency_key=p_idempotency_key
  for update;
  if found then
    if v_existing.payload_fingerprint <> v_fingerprint then
      raise exception using errcode='23505',message='ORDER_CANCEL_IDEMPOTENCY_PAYLOAD_MISMATCH';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;

  select o.* into v_order
  from public.orders o
  join public.branches b on b.id=o.branch_id and b.tenant_id=p_tenant_id
  where o.id=p_order_id and o.branch_id=p_branch_id
  for update of o;
  if not found then
    raise exception using errcode='P0002',message='ORDER_CANCEL_ORDER_NOT_FOUND';
  end if;
  if v_order.state_version <> p_expected_version then
    raise exception using errcode='40001',message='ORDER_CANCEL_STALE_VERSION';
  end if;

  if p_tracking_token is not null then
    v_token_ok := v_order.tracking_token_hash =
      encode(extensions.digest(p_tracking_token,'sha256'),'hex');
  end if;
  if not v_token_ok and not public.pos_actor_can_access_branch(
    p_actor_user_id,p_tenant_id,p_branch_id
  ) then
    raise exception using errcode='42501',message='ORDER_CANCEL_BRANCH_SCOPE_DENIED';
  end if;
  if v_order.operational_status in ('completed','cancelled')
    or v_order.fulfillment_status in ('fulfilled','dispatched') then
    raise exception using errcode='55000',message='ORDER_CANCELLATION_NOT_ALLOWED';
  end if;

  -- A guest tracking token cannot create a Finance refund request. Paid cancellation
  -- must be initiated by an authenticated, branch-authorized staff member.
  if v_order.payment_status='paid' then
    select p.* into v_payment
    from public.payment_records p
    where p.order_id=p_order_id and p.status='paid'
    order by p.created_at desc,p.id desc
    limit 1 for update;
    if not found then
      raise exception using errcode='55000',message='ORDER_CANCEL_PAID_PAYMENT_RECORD_REQUIRED';
    end if;
    insert into public.refund_records(
      refund_code,order_id,payment_record_id,branch_id,amount_idr,reason,status,requested_by
    ) values (
      'RFD-'||to_char(now() at time zone 'UTC','YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
      p_order_id,v_payment.id,p_branch_id,v_payment.amount_idr,
      'Order cancellation: '||btrim(p_reason),'requested',p_actor_user_id
    ) returning id into v_refund_id;
  elsif v_order.payment_status in ('partially_refunded','refunded') then
    raise exception using errcode='55000',message='ORDER_CANCEL_EXISTING_REFUND_REQUIRES_FINANCE_REVIEW';
  end if;

  update public.order_reservations
  set status='released',released_at=now(),updated_at=now()
  where order_id=p_order_id and branch_id=p_branch_id
    and status in ('active','held_for_verification');
  get diagnostics v_released = row_count;

  v_new_version := v_order.state_version + 1;
  update public.orders
  set operational_status='cancelled',state_version=v_new_version,updated_at=now()
  where id=p_order_id and branch_id=p_branch_id and state_version=p_expected_version;
  if not found then
    raise exception using errcode='40001',message='ORDER_CANCEL_CONCURRENT_MODIFICATION';
  end if;

  insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
  values(p_order_id,'operational',v_order.operational_status,'cancelled',p_actor_user_id,btrim(p_reason));

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order.cancelled','order',p_order_id::text,jsonb_build_object(
    'tenant_id',p_tenant_id,'branch_id',p_branch_id,'previous_status',v_order.operational_status,
    'next_status','cancelled','expected_version',p_expected_version,'version',v_new_version,
    'refund_record_id',v_refund_id,'reservations_released',v_released,
    'idempotency_key',p_idempotency_key
  ));

  v_result := jsonb_build_object(
    'tenantId',p_tenant_id,'branchId',p_branch_id,'orderId',p_order_id,
    'operationalStatus','cancelled','version',v_new_version,
    'compensation',jsonb_build_object(
      'refundStatus',case when v_refund_id is null then 'not_required' else 'refund_requested' end,
      'refundRecordId',v_refund_id,'reservationsReleased',v_released
    )
  );
  insert into public.order_cancellation_requests(
    tenant_id,branch_id,order_id,actor_user_id,reason,expected_version,resulting_version,
    idempotency_key,payload_fingerprint,refund_record_id,reservations_released,result
  ) values (
    p_tenant_id,p_branch_id,p_order_id,p_actor_user_id,btrim(p_reason),p_expected_version,
    v_new_version,p_idempotency_key,v_fingerprint,v_refund_id,v_released,v_result
  );
  return v_result || jsonb_build_object('idempotentReplay',false);
end;
$fn$;

revoke all on function public.cancel_order_with_compensations(uuid,uuid,uuid,uuid,text,text,text,integer)
  from public,anon,authenticated;
grant execute on function public.cancel_order_with_compensations(uuid,uuid,uuid,uuid,text,text,text,integer)
  to service_role;

commit;
