-- Source migration for D03 Order Management and Routing workflows.
-- Candidate only: do not apply to staging until exact-head replay and independent RLS/ACL/FK review pass.
-- Implements customer/staff cancellation requests, actor-bound idempotency, canonical state transitions,
-- Finance refund-ledger materialization and WIB/WITA/WIT cutoff routing.
-- D03-F01/F03/F04/F05/F06/F09/F10: routing, availability, timeline, history and notification outbox.
-- Dependencies:
-- 1) 20261129104908_20261128103000_pos_shift_cash_workflow.sql defines pos_actor_can_access_branch(uuid,uuid,uuid).
-- 2) 20261129104911_20261128103500_order_state_transition_atomic.sql defines pos_transition_order_state_atomic(...).


alter table public.orders add column if not exists business_order_number text;
alter table public.orders add column if not exists version integer not null default 1;
-- Match the legacy online-order same-day cutoff until the checkout function is migrated to this setting.
alter table public.branches add column if not exists business_day_cutoff time not null default time '18:00';

-- Rewire canonical online checkout to the new branch-local cutoff setting.
CREATE OR REPLACE FUNCTION public.create_order_with_reservations(p_order jsonb, p_items jsonb, p_tracking_token_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_order_id uuid; v_item jsonb; v_product public.products%rowtype; v_capacity public.product_capacity%rowtype;
 v_branch public.branches%rowtype; v_branch_capacity public.branch_product_capacity%rowtype;
 v_qty integer; v_subtotal bigint:=0; v_now_local timestamp; v_requested_date date; v_reserved bigint; v_timezone text;
begin
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>20 then raise exception 'invalid_items' using errcode='22023'; end if;
 if nullif(trim(p_order->>'customer_name'),'') is null or nullif(trim(p_order->>'customer_whatsapp'),'') is null or nullif(trim(p_order->>'requested_date'),'') is null or nullif(trim(p_order->>'requested_time'),'') is null or p_order->>'receiving_method' not in ('pickup','delivery') then raise exception 'invalid_order' using errcode='22023'; end if;
 if p_order->>'receiving_method'='delivery' and nullif(trim(p_order->>'delivery_address'),'') is null then raise exception 'delivery_address_required' using errcode='22023'; end if;
 if p_order->>'receiving_method'='pickup' and nullif(trim(p_order->>'delivery_address'),'') is not null then raise exception 'unexpected_delivery_address' using errcode='22023'; end if;
 if p_tracking_token_hash is null or length(p_tracking_token_hash)<>64 then raise exception 'invalid_tracking_token' using errcode='22023'; end if;
 if nullif(p_order->>'branch_id','') is null then raise exception 'branch_required' using errcode='22023'; end if;
 -- Lock the selected branch first; date validation and transaction codes use this branch's timezone.
 select * into v_branch from public.branches where id=(p_order->>'branch_id')::uuid and status='active' and accepts_online_orders=true for update;
 if not found then raise exception 'branch_not_online' using errcode='22023'; end if;
 select coalesce(nullif(v_branch.timezone,''),'Asia/Jakarta') into v_timezone;
 if not exists (select 1 from pg_catalog.pg_timezone_names where name=v_timezone) then v_timezone:='Asia/Jakarta'; end if;
 v_requested_date:=(p_order->>'requested_date')::date;
 v_now_local:=now() at time zone v_timezone;
 if v_requested_date<v_now_local::date then raise exception 'date_in_past' using errcode='22023'; end if;
 if v_requested_date=v_now_local::date and v_now_local::time>=coalesce(v_branch.business_day_cutoff,time '18:00') then raise exception 'same_day_cutoff_passed' using errcode='22023'; end if;
 if p_order->>'receiving_method'='pickup' and not v_branch.pickup_enabled then raise exception 'branch_method_unavailable' using errcode='22023'; end if;
 if p_order->>'receiving_method'='delivery' and not v_branch.delivery_enabled then raise exception 'branch_method_unavailable' using errcode='22023'; end if;
 if v_branch.daily_order_capacity is not null and
   (select count(*) from public.orders o where o.branch_id=v_branch.id and o.requested_date=v_requested_date and o.fulfillment_status not in ('cancelled','failed'))>=v_branch.daily_order_capacity then
   raise exception 'branch_daily_capacity_exceeded' using errcode='22023';
 end if;
 -- Deterministic product order prevents lock-order deadlocks when cart contains multiple products.
 for v_item in select value from jsonb_array_elements(p_items) order by value->>'product_id' loop
  if coalesce((v_item->>'quantity')::integer,0)<1 or (v_item->>'quantity')::integer>100 then raise exception 'invalid_quantity' using errcode='22023'; end if;
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true;
  if not found or v_product.unit_price_idr is null then raise exception 'product_unavailable_or_price_missing' using errcode='22023'; end if;
  select * into v_capacity from public.product_capacity where product_id=v_product.id and service_date=v_requested_date for update;
  if not found then raise exception 'capacity_not_configured' using errcode='22023'; end if;
  if v_capacity.capacity-coalesce((select sum(r.quantity) from public.order_reservations r where r.product_id=v_product.id and r.service_date=v_requested_date and (r.status='held_for_verification' or (r.status='active' and r.expires_at>now()))),0)<(v_item->>'quantity')::integer then raise exception 'capacity_exceeded' using errcode='22023'; end if;
  select * into v_branch_capacity from public.branch_product_capacity where branch_id=v_branch.id and product_id=v_product.id and service_date=v_requested_date for update;
  if not found then raise exception 'branch_capacity_not_configured' using errcode='22023'; end if;
  select coalesce(sum(r.quantity),0) into v_reserved from public.order_reservations r where r.branch_id=v_branch.id and r.product_id=v_product.id and r.service_date=v_requested_date and (r.status='held_for_verification' or (r.status='active' and r.expires_at>now()));
  if v_branch_capacity.capacity-v_reserved<(v_item->>'quantity')::integer then raise exception 'branch_capacity_exceeded' using errcode='22023'; end if;
  v_subtotal:=v_subtotal+v_product.unit_price_idr::bigint*(v_item->>'quantity')::integer;
 end loop;
 insert into public.orders(branch_id,branch_selection_source,fulfillment_status,tracking_token_hash,customer_name,customer_whatsapp,requested_date,requested_time,timezone,receiving_method,delivery_address,customer_notes,product_subtotal_idr)
 values(v_branch.id,coalesce(nullif(p_order->>'branch_selection_source',''),'customer_choice'),'queued',p_tracking_token_hash,trim(p_order->>'customer_name'),trim(p_order->>'customer_whatsapp'),v_requested_date,trim(p_order->>'requested_time'),v_timezone,p_order->>'receiving_method',nullif(trim(p_order->>'delivery_address'),''),nullif(trim(p_order->>'customer_notes'),''),v_subtotal::integer)
 returning id into v_order_id;
 for v_item in select value from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid;
  v_qty:=(v_item->>'quantity')::integer;
  insert into public.order_items(order_id,product_id,product_name_snapshot,quantity,unit_price_idr) values(v_order_id,v_product.id,v_product.name,v_qty,v_product.unit_price_idr);
  insert into public.order_reservations(order_id,product_id,service_date,quantity,status,expires_at,branch_id) values(v_order_id,v_product.id,v_requested_date,v_qty,'active',now()+interval '15 minutes',v_branch.id);
 end loop;
 insert into public.order_status_history(order_id,status_type,new_status,note) values(v_order_id,'operational','received','Order created through public checkout; branch assigned');
 return jsonb_build_object('order_id',v_order_id,'branch_id',v_branch.id,'subtotal_idr',v_subtotal,'reservation_expires_at',now()+interval '15 minutes');
end; $function$;

alter table public.orders drop constraint if exists orders_payment_status_check;
alter table public.orders add constraint orders_payment_status_check
 check(payment_status=any(array['unpaid','pending_verification','paid','partially_refunded','rejected','refunded']));
alter table public.order_status_history drop constraint if exists order_status_history_status_type_check;
alter table public.order_status_history add constraint order_status_history_status_type_check
 check(status_type=any(array['payment','operational','fulfillment','reservation']));
create unique index if not exists orders_business_order_number_key
 on public.orders(branch_id,business_order_number) where business_order_number is not null;

create table if not exists public.branch_operating_hours (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,weekday smallint not null check(weekday between 0 and 6),
 opens_at time not null,closes_at time not null,cutoff_minutes integer not null default 0 check(cutoff_minutes>=0),
 max_orders_per_slot integer not null default 50 check(max_orders_per_slot>0),is_active boolean not null default true,
 unique(tenant_id,branch_id,weekday),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 check(closes_at>opens_at)
);
create table if not exists public.branch_operating_exceptions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,service_date date not null,is_closed boolean not null default false,
 opens_at time,closes_at time,capacity_override integer check(capacity_override is null or capacity_override>=0),
 reason text not null,created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 unique(tenant_id,branch_id,service_date),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 check((is_closed=true) or (opens_at is not null and closes_at is not null and closes_at>opens_at))
);
create table if not exists public.branch_service_areas (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,area_code text not null,postal_codes text[] not null check(cardinality(postal_codes)>0),
 priority integer not null default 100,is_active boolean not null default true,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,area_code)
);
create index if not exists branch_service_areas_postal_idx on public.branch_service_areas using gin(postal_codes);
create table if not exists public.branch_capacity_slots (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,service_date date not null,slot_time time not null,capacity integer not null check(capacity>=0),
 reserved_count integer not null default 0 check(reserved_count>=0 and reserved_count<=capacity),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,service_date,slot_time)
);
create table if not exists public.order_branch_routing_decisions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 order_id uuid not null references public.orders(id) on delete restrict,branch_id uuid not null,postal_code text not null,
 reservation_id uuid,reason text not null,capacity_reserved integer not null check(capacity_reserved>=0),
 idempotency_key text not null,capacity_released_at timestamptz,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,order_id),unique(tenant_id,idempotency_key)
);

create table if not exists public.order_timeline_events (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,order_id uuid not null references public.orders(id) on delete restrict,
 source text not null,source_event_id text not null,idempotency_key text not null,
 actor_user_id uuid references auth.users(id) on delete set null,
 status_type text not null check(status_type in ('payment','operational','fulfillment','reservation')),
 old_status text,new_status text not null,reason text,version integer not null,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,source,source_event_id),unique(tenant_id,order_id,idempotency_key)
);
create index if not exists order_timeline_events_order_idx on public.order_timeline_events(tenant_id,order_id,created_at,id);

create table if not exists public.order_cancellation_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,order_id uuid not null references public.orders(id) on delete restrict,
 actor_user_id uuid references auth.users(id) on delete set null,decided_by uuid references auth.users(id) on delete set null,reason text not null,
 status text not null check(status in ('requested','approved','rejected','completed')),
 refund_status text not null check(refund_status in ('not_required','awaiting_approval','refund_requested','refunded','failed')),
 idempotency_key text not null,payload_fingerprint text not null,decision_idempotency_key text,decision_payload_fingerprint text,decision_result jsonb,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,order_id,idempotency_key)
);
create table if not exists public.order_refund_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,order_id uuid not null references public.orders(id) on delete restrict,
 cancellation_request_id uuid not null references public.order_cancellation_requests(id) on delete restrict,
 amount_idr bigint not null check(amount_idr>0),source_payment_snapshot jsonb not null check(jsonb_typeof(source_payment_snapshot)='array'),
 status text not null default 'requested' check(status in ('requested','approved','submitted','partially_refunded','refunded','failed')),
 idempotency_key text not null,refund_record_id uuid unique references public.refund_records(id) on delete restrict,
 materialization_idempotency_key text,materialization_payload_fingerprint text,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,order_id,idempotency_key),unique(cancellation_request_id)
);

create table if not exists public.order_notification_preferences (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 customer_token_hash text not null,channel text not null check(channel in ('whatsapp','email','sms')),
 consent boolean not null,updated_at timestamptz not null default now(),
 unique(tenant_id,customer_token_hash,channel)
);
create table if not exists public.order_notification_outbox (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,order_id uuid not null references public.orders(id) on delete restrict,
 customer_token_hash text not null,channel text not null check(channel in ('whatsapp','email','sms')),
 recipient text not null,message text not null,idempotency_key text not null,
 status text not null default 'queued' check(status in ('queued','processing','sent','suppressed','retry_pending','dead_letter')),
 attempt_count integer not null default 0 check(attempt_count>=0),next_attempt_at timestamptz not null default now(),
 lease_owner text,lease_expires_at timestamptz,provider_message_id text,last_error text,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,idempotency_key)
);
create index if not exists order_notification_outbox_claim_idx
 on public.order_notification_outbox(status,next_attempt_at,lease_expires_at,created_at);
create table if not exists public.order_notification_attempts (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 outbox_id uuid not null references public.order_notification_outbox(id) on delete restrict,
 attempt_number integer not null,status text not null,provider_message_id text,error_code text,created_at timestamptz not null default now(),
 unique(outbox_id,attempt_number)
);
create table if not exists public.order_business_number_sequences (
 tenant_id uuid not null references public.tenants(id) on delete restrict,business_date date not null,last_value integer not null check(last_value between 1 and 99999),
 primary key(tenant_id,business_date)
);

do $$ declare t text; begin
 foreach t in array array['branch_operating_hours','branch_operating_exceptions','branch_service_areas','branch_capacity_slots',
  'order_branch_routing_decisions','order_timeline_events','order_cancellation_requests','order_refund_requests','order_notification_preferences',
  'order_notification_outbox','order_notification_attempts','order_business_number_sequences'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
end $$;
revoke update,delete on public.order_timeline_events,public.order_notification_attempts from service_role;

create or replace view public.unified_order_queue_source with(security_invoker=true) as
select b.tenant_id,o.branch_id,'online'::text channel,o.id source_id,o.order_number,
 o.payment_status,o.operational_status,o.fulfillment_status,o.created_at,o.requested_date,o.requested_time,
 o.customer_name,o.receiving_method,null::text transaction_code
from public.orders o join public.branches b on b.id=o.branch_id
union all
select b.tenant_id,s.branch_id,'pos'::text channel,s.id source_id,null::bigint order_number,
 s.payment_status,null::text operational_status,null::text fulfillment_status,s.created_at,
 null::date requested_date,null::text requested_time,null::text customer_name,null::text receiving_method,s.transaction_code
from public.pos_sales s join public.branches b on b.id=s.branch_id;
revoke all on public.unified_order_queue_source from public,anon,authenticated;
grant select on public.unified_order_queue_source to service_role;

create or replace function public.list_unified_order_queue(
 p_tenant_id uuid,p_actor_user_id uuid,p_branch_ids uuid[],p_channels text[],p_cursor timestamptz,p_limit integer,p_statuses text[]
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_allowed uuid[];v_requested uuid[];v_rows jsonb;v_next timestamptz;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_limit<1 or p_limit>200 then raise exception 'invalid_order_queue_limit';end if;
 if not exists(select 1 from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active') then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 select coalesce(array_agg(b.id),'{}'::uuid[]) into v_allowed from public.branches b where b.tenant_id=p_tenant_id
  and public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,b.id);
 v_requested:=case when coalesce(cardinality(p_branch_ids),0)=0 then v_allowed else p_branch_ids end;
 if not(v_requested<@v_allowed) then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 select coalesce(jsonb_agg(to_jsonb(q) order by q.created_at desc),'[]'::jsonb),max(q.created_at)
 into v_rows,v_next from (
  select * from public.unified_order_queue_source q where q.tenant_id=p_tenant_id and q.branch_id=any(v_requested)
   and (p_channels is null or q.channel=any(p_channels))
   and (p_statuses is null or q.payment_status=any(p_statuses) or q.operational_status=any(p_statuses) or q.fulfillment_status=any(p_statuses))
   and (p_cursor is null or q.created_at<p_cursor)
  order by q.created_at desc limit p_limit
 ) q;
 return jsonb_build_object('scope',jsonb_build_object('tenantId',p_tenant_id,'branchIds',v_requested),
  'rows',v_rows,'nextCursor',v_next);
end $$;
revoke all on function public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[]) from public,anon,authenticated;
grant execute on function public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[]) to service_role;

create or replace function public.generate_business_order_number(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_order public.orders%rowtype;v_branch public.branches%rowtype;v_date date;v_seq integer;v_code text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 select * into v_order from public.orders where id=p_order_id and branch_id=p_branch_id for update;
 if not found then raise exception 'order_not_found';end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 if v_order.business_order_number is not null then
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'orderId',p_order_id,'businessOrderNumber',v_order.business_order_number,'reused',true);
 end if;
 v_date:=((v_order.created_at at time zone v_branch.timezone)::date
  - case when (v_order.created_at at time zone v_branch.timezone)::time < v_branch.business_day_cutoff then 1 else 0 end);
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||v_date::text,0));
 insert into public.order_business_number_sequences(tenant_id,business_date,last_value)
 values(p_tenant_id,v_date,1) on conflict(tenant_id,business_date) do update set last_value=order_business_number_sequences.last_value+1
 returning last_value into v_seq;
 if v_seq>99999 then raise exception 'business_order_number_daily_limit_exceeded';end if;
 v_code:='DLC-'||to_char(v_date,'DD/MM/YYYY')||'-'||lpad(v_seq::text,5,'0');
 update public.orders set business_order_number=v_code,version=version+1,updated_at=now() where id=p_order_id and business_order_number is null;
 if not found then raise exception 'business_order_number_race';end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'business_order_number_generated','order',p_order_id::text,jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'business_date',v_date,'business_order_number',v_code));
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'orderId',p_order_id,'businessOrderNumber',v_code,'reused',false);
end $$;
revoke all on function public.generate_business_order_number(uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.generate_business_order_number(uuid,uuid,uuid,uuid,text) to service_role;


create or replace function public.append_order_timeline_event(
 p_tenant_id uuid,p_branch_id uuid,p_order_id uuid,p_source text,p_source_event_id text,p_actor_user_id uuid,
 p_status_type text,p_old_status text,p_new_status text,p_reason text,p_expected_version integer,p_idempotency_key text,
 p_payment_evidence_type text default null,p_handover_acknowledgement text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
 v_order public.orders%rowtype;
 v_event public.order_timeline_events%rowtype;
 v_new_version integer;
 v_domain text;
 v_transition jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_status_type not in ('payment','operational','fulfillment','reservation') then raise exception 'invalid_timeline_type';end if;
 if p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';
 end if;
 if p_idempotency_key is null or length(trim(p_idempotency_key))<8 or length(p_idempotency_key)>120 then
  raise exception using errcode='22023',message='ORDER_TIMELINE_INPUT_INVALID';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_order_id::text||':'||p_idempotency_key,0));
 select * into v_order from public.orders where id=p_order_id and branch_id=p_branch_id for update;
 if not found then raise exception 'order_not_found';end if;
 select * into v_event from public.order_timeline_events
 where tenant_id=p_tenant_id and order_id=p_order_id and idempotency_key=p_idempotency_key;
 if found then
  if v_event.branch_id<>p_branch_id or v_event.source<>p_source or v_event.source_event_id<>p_source_event_id then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 select * into v_event from public.order_timeline_events
 where tenant_id=p_tenant_id and source=p_source and source_event_id=p_source_event_id;
 if found then
  if v_event.order_id<>p_order_id or v_event.branch_id<>p_branch_id or v_event.idempotency_key<>p_idempotency_key then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 if v_order.version<>p_expected_version then raise exception using errcode='40001',message='ORDER_TIMELINE_STALE_VERSION';end if;

 if p_status_type='reservation' then
  update public.orders set version=version+1,updated_at=now() where id=p_order_id and version=p_expected_version;
 else
  v_domain:=case p_status_type when 'operational' then 'order' else p_status_type end;
  v_transition:=public.pos_transition_order_state_atomic(
   p_tenant_id,p_branch_id,p_actor_user_id,p_order_id,v_domain,p_new_status,v_order.state_version,
   encode(extensions.digest('order-timeline:'||p_idempotency_key,'sha256'),'hex'),
   p_payment_evidence_type,p_handover_acknowledgement,p_reason
  );
  update public.orders set version=version+1,updated_at=now() where id=p_order_id and version=p_expected_version;
 end if;
 if not found then raise exception using errcode='40001',message='ORDER_TIMELINE_STALE_VERSION';end if;
 v_new_version:=p_expected_version+1;

 insert into public.order_timeline_events(tenant_id,branch_id,order_id,source,source_event_id,idempotency_key,actor_user_id,status_type,old_status,new_status,reason,version)
 values(p_tenant_id,p_branch_id,p_order_id,p_source,p_source_event_id,p_idempotency_key,p_actor_user_id,p_status_type,p_old_status,p_new_status,left(p_reason,500),v_new_version)
 on conflict do nothing returning * into v_event;
 if not found then
  select * into v_event from public.order_timeline_events
  where tenant_id=p_tenant_id and ((order_id=p_order_id and idempotency_key=p_idempotency_key) or (source=p_source and source_event_id=p_source_event_id))
  limit 1;
  if not found then raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_CONFLICT';end if;
  if v_event.order_id<>p_order_id or v_event.branch_id<>p_branch_id or v_event.idempotency_key<>p_idempotency_key
   or v_event.source<>p_source or v_event.source_event_id<>p_source_event_id then
   raise exception using errcode='23505',message='ORDER_TIMELINE_IDEMPOTENCY_COLLISION';
  end if;
  return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
   'sourceEventId',p_source_event_id,'version',v_event.version,'duplicate',true);
 end if;
 if p_status_type='reservation' then
  insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
  values(p_order_id,'reservation',p_old_status,p_new_status,p_actor_user_id,left(p_reason,500));
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order_timeline_event_appended','order',p_order_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'source',p_source,'source_event_id',p_source_event_id,'status_type',p_status_type,'new_status',p_new_status));
 end if;
 return jsonb_build_object('eventId',v_event.id,'tenantId',p_tenant_id,'orderId',p_order_id,
  'sourceEventId',p_source_event_id,'version',v_new_version,'duplicate',false);
end $$;
revoke all on function public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text) to service_role;

create or replace function public.list_order_timeline(p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_rows jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 if not exists(select 1 from public.orders o join public.branches b on b.id=o.branch_id where o.id=p_order_id and o.branch_id=p_branch_id and b.tenant_id=p_tenant_id) then raise exception using errcode='42501',message='ORDER_SCOPE_DENIED';end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at,e.id),'[]'::jsonb) into v_rows from public.order_timeline_events e
 where e.tenant_id=p_tenant_id and e.branch_id=p_branch_id and e.order_id=p_order_id;
 return v_rows;
end $$;
revoke all on function public.list_order_timeline(uuid,uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.list_order_timeline(uuid,uuid,uuid,uuid) to service_role;

create or replace function public.get_customer_order_history_by_token(p_tracking_token text)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_hash text;v_rows jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if length(coalesce(p_tracking_token,''))<24 then raise exception using errcode='42501',message='ORDER_TRACKING_TOKEN_INVALID';end if;
 v_hash:=encode(extensions.digest(p_tracking_token,'sha256'),'hex');
 select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'order_number',o.order_number,'business_order_number',o.business_order_number,
  'payment_status',o.payment_status,'operational_status',o.operational_status,'fulfillment_status',o.fulfillment_status,
  'requested_date',o.requested_date,'requested_time',o.requested_time,'created_at',o.created_at,
  'timeline',(select coalesce(jsonb_agg(to_jsonb(h) order by h.created_at),'[]'::jsonb) from public.order_status_history h where h.order_id=o.id),
  'customerScopeVerified',true) order by o.created_at desc),'[]'::jsonb) into v_rows
 from public.orders o where o.tracking_token_hash=v_hash;
 return jsonb_build_object('orders',v_rows);
end $$;
revoke all on function public.get_customer_order_history_by_token(text) from public,anon,authenticated;
grant execute on function public.get_customer_order_history_by_token(text) to service_role;

create or replace function public.cancel_order_with_compensations(
 p_tenant_id uuid,p_order_id uuid,p_actor_user_id uuid,p_tracking_token text,p_reason text,p_idempotency_key text,
 p_action text,p_expected_version integer,p_cancellation_request_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
 v_order public.orders%rowtype;v_branch public.branches%rowtype;v_request public.order_cancellation_requests%rowtype;
 v_existing public.order_cancellation_requests%rowtype;v_token_ok boolean:=false;v_refund_status text:='not_required';
 v_request_id uuid;v_refund_request_id uuid;v_paid_amount bigint:=0;v_already_refunded bigint:=0;
 v_payment_snapshot jsonb:='[]'::jsonb;v_route_decision_id uuid;v_capacity_release jsonb;
 v_fingerprint text;v_transition jsonb;v_fulfillment_transition jsonb;v_refund_amount bigint:=0;v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';
 end if;
 if p_action is null or p_action not in ('request','approve','reject')
  or length(coalesce(p_idempotency_key,'')) not between 8 and 120
  or length(btrim(coalesce(p_reason,''))) not between 4 and 500 then
  raise exception using errcode='22023',message='ORDER_CANCEL_INPUT_INVALID';
 end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception using errcode='P0002',message='ORDER_CANCEL_ORDER_NOT_FOUND';end if;
 select * into v_branch from public.branches where id=v_order.branch_id and tenant_id=p_tenant_id for share;
 if not found then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;

 if p_action='request' then
  if p_tracking_token is not null then
   if p_actor_user_id is not null then
    raise exception using errcode='42501',message='ORDER_CANCEL_IDENTITY_AMBIGUOUS';
   end if;
   v_token_ok:=v_order.tracking_token_hash=encode(extensions.digest(p_tracking_token,'sha256'),'hex');
   if not v_token_ok then raise exception using errcode='42501',message='ORDER_CANCEL_SCOPE_DENIED';end if;
  elsif p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,v_order.branch_id) then
   raise exception using errcode='42501',message='ORDER_CANCEL_STAFF_SCOPE_DENIED';
  end if;
 elsif p_action in ('approve','reject') then
  if p_actor_user_id is null or p_tracking_token is not null
   or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,v_order.branch_id) then
   raise exception using errcode='42501',message='ORDER_CANCEL_STAFF_SCOPE_DENIED';
  end if;
  if p_expected_version is null or p_expected_version<1 then
   raise exception using errcode='22023',message='ORDER_CANCEL_EXPECTED_VERSION_REQUIRED';
  end if;
  if p_cancellation_request_id is null then
   raise exception using errcode='22023',message='ORDER_CANCEL_REQUEST_ID_REQUIRED';
  end if;
 end if;

 v_fingerprint:=encode(extensions.digest(jsonb_build_object(
  'tenant_id',p_tenant_id,'order_id',p_order_id,'actor_user_id',p_actor_user_id,'action',p_action,'reason',left(btrim(p_reason),500),
  'request_id',p_cancellation_request_id,'expected_version',p_expected_version)::text,'sha256'),'hex');

 if p_action='request' then
  select * into v_existing from public.order_cancellation_requests
   where tenant_id=p_tenant_id and order_id=p_order_id and idempotency_key=p_idempotency_key for update;
  if found then
   if v_existing.payload_fingerprint<>v_fingerprint then
    raise exception using errcode='23505',message='ORDER_CANCEL_IDEMPOTENCY_PAYLOAD_MISMATCH';
   end if;
   select id into v_refund_request_id from public.order_refund_requests where cancellation_request_id=v_existing.id;
   return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'operationalStatus',
    case when v_existing.status in ('approved','completed') then 'cancelled'
     else v_order.operational_status end,
    'cancellationRequestId',v_existing.id,'cancellationStatus',v_existing.status,
    'compensation',jsonb_build_object('refundStatus',v_existing.refund_status,'refundRequestId',v_refund_request_id,
     'reservationsReleased',v_existing.status in ('approved','completed')),'idempotentReplay',true);
  end if;
  if v_order.operational_status in ('completed','cancelled') or v_order.fulfillment_status in ('fulfilled','dispatched') then
   raise exception using errcode='55000',message='ORDER_CANCELLATION_NOT_ALLOWED';
  end if;
  insert into public.order_cancellation_requests(tenant_id,branch_id,order_id,actor_user_id,reason,status,refund_status,idempotency_key,payload_fingerprint)
  values(p_tenant_id,v_order.branch_id,p_order_id,p_actor_user_id,left(p_reason,500),'requested',
   case when v_order.payment_status in ('paid','partially_refunded') then 'awaiting_approval' else 'not_required' end,
   p_idempotency_key,v_fingerprint) returning id into v_request_id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order.cancellation.requested','order',p_order_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'branch_id',v_order.branch_id,'request_id',v_request_id,
    'reason',left(p_reason,500),'source',case when p_tracking_token is null then 'staff_actor' else 'customer_tracking_token' end,'state_version',v_order.state_version));
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'operationalStatus',v_order.operational_status,
   'cancellationRequestId',v_request_id,'cancellationStatus','requested',
   'compensation',jsonb_build_object('refundStatus',case when v_order.payment_status in ('paid','partially_refunded')
    then 'awaiting_approval' else 'not_required' end,'refundRequestId',null,'reservationsReleased',false),
   'idempotentReplay',false);
 end if;

 select * into v_request from public.order_cancellation_requests
 where id=p_cancellation_request_id and tenant_id=p_tenant_id and branch_id=v_order.branch_id and order_id=p_order_id
 for update;
 if not found then
  raise exception using errcode='55000',message='ORDER_CANCEL_REQUEST_NOT_PENDING';
 end if;
 if v_request.status<>'requested' then
  if v_request.decision_idempotency_key=p_idempotency_key then
   if v_request.decision_payload_fingerprint<>v_fingerprint then
    raise exception using errcode='23505',message='ORDER_CANCEL_DECISION_IDEMPOTENCY_MISMATCH';
   end if;
   return coalesce(v_request.decision_result,'{}'::jsonb)||jsonb_build_object('idempotentReplay',true);
  end if;
  raise exception using errcode='55000',message='ORDER_CANCEL_REQUEST_NOT_PENDING';
 end if;
 if v_request.actor_user_id is not null and v_request.actor_user_id=p_actor_user_id then
  raise exception using errcode='42501',message='ORDER_CANCEL_SEPARATION_OF_DUTIES';
 end if;
 if v_order.state_version<>p_expected_version then
  raise exception using errcode='40001',message='ORDER_CANCEL_STALE_VERSION';
 end if;
 if v_order.operational_status in ('completed','cancelled') or v_order.fulfillment_status in ('fulfilled','dispatched') then
  raise exception using errcode='55000',message='ORDER_CANCELLATION_NOT_ALLOWED';
 end if;

 if p_action='reject' then
  v_result:=jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'operationalStatus',v_order.operational_status,
   'cancellationRequestId',v_request.id,'cancellationStatus','rejected',
   'compensation',jsonb_build_object('refundStatus','not_required','refundRequestId',null,'reservationsReleased',false),
   'idempotentReplay',false);
  update public.order_cancellation_requests set status='rejected',decided_by=p_actor_user_id,
   refund_status='not_required',decision_idempotency_key=p_idempotency_key,
   decision_payload_fingerprint=v_fingerprint,decision_result=v_result where id=v_request.id and status='requested';
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order.cancellation.rejected','order',p_order_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'branch_id',v_order.branch_id,'request_id',v_request.id,
    'reason',left(p_reason,500),'expected_version',p_expected_version));
  return v_result;
 end if;

 if v_order.payment_status in ('paid','partially_refunded') then
  select coalesce(sum(p.amount_idr),0)::bigint,
   coalesce(jsonb_agg(jsonb_build_object('paymentRecordId',p.id,'amountIdr',p.amount_idr) order by p.created_at,p.id),'[]'::jsonb)
  into v_paid_amount,v_payment_snapshot
  from public.payment_records p where p.order_id=p_order_id and p.status='paid';
  select coalesce(sum(r.amount_idr),0)::bigint into v_already_refunded
   from public.refund_records r where r.order_id=p_order_id and r.status in ('requested','approved','processed');
  select v_already_refunded+coalesce(sum(rr.amount_idr),0)::bigint into v_already_refunded
   from public.order_refund_requests rr where rr.order_id=p_order_id and rr.refund_record_id is null
    and rr.status in ('requested','approved','submitted');
  v_refund_amount:=greatest(least(v_paid_amount,v_order.product_subtotal_idr)-v_already_refunded,0);
  if v_refund_amount>0 then
   if jsonb_array_length(v_payment_snapshot)=0 then
    raise exception using errcode='23514',message='ORDER_CANCEL_PAID_PAYMENT_SOURCE_REQUIRED';
   end if;
   v_refund_status:='refund_requested';
   insert into public.order_refund_requests(tenant_id,branch_id,order_id,cancellation_request_id,amount_idr,source_payment_snapshot,status,idempotency_key)
   values(p_tenant_id,v_order.branch_id,p_order_id,v_request.id,v_refund_amount,v_payment_snapshot,'requested',
    'order-cancel-refund:'||p_order_id::text||':'||p_idempotency_key)
   returning id into v_refund_request_id;
  else
   v_refund_status:='not_required';
  end if;
 else
  v_refund_status:='not_required';
 end if;

 v_transition:=public.pos_transition_order_state_atomic(
  p_tenant_id,v_order.branch_id,p_actor_user_id,p_order_id,'order','cancelled',
  p_expected_version,p_idempotency_key,null,null,p_reason);
 if v_order.fulfillment_status<>'cancelled' then
  v_fulfillment_transition:=public.pos_transition_order_state_atomic(
   p_tenant_id,v_order.branch_id,p_actor_user_id,p_order_id,'fulfillment','cancelled',
   p_expected_version+1,encode(extensions.digest(p_idempotency_key||':fulfillment','sha256'),'hex'),
   null,null,p_reason);
 end if;

 select id into v_route_decision_id from public.order_branch_routing_decisions
 where tenant_id=p_tenant_id and order_id=p_order_id for update;
 if v_route_decision_id is not null then
  v_capacity_release:=public.release_order_branch_capacity(p_tenant_id,p_order_id,p_actor_user_id,v_route_decision_id,p_reason);
 else
  update public.order_reservations set status='released',released_at=now(),updated_at=now()
  where order_id=p_order_id and status in ('active','held_for_verification');
 end if;

 v_result:=jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'operationalStatus','cancelled',
  'cancellationRequestId',v_request.id,'cancellationStatus','approved',
  'stateVersion',coalesce((v_transition->>'version')::integer,p_expected_version+1)
   +case when v_fulfillment_transition is null then 0 else 1 end,
  'compensation',jsonb_build_object('refundStatus',v_refund_status,'refundRequestId',v_refund_request_id,
   'refundAmountIdr',v_refund_amount,'reservationsReleased',true),
  'idempotentReplay',false);
 update public.order_cancellation_requests set status='approved',decided_by=p_actor_user_id,
  refund_status=v_refund_status,decision_idempotency_key=p_idempotency_key,
  decision_payload_fingerprint=v_fingerprint,decision_result=v_result where id=v_request.id and status='requested';
 insert into public.order_notification_outbox(tenant_id,branch_id,order_id,customer_token_hash,channel,recipient,message,idempotency_key)
 values(p_tenant_id,v_order.branch_id,p_order_id,v_order.tracking_token_hash,'whatsapp',v_order.customer_whatsapp,
  'Pesanan dibatalkan. Status pengembalian dana: '||v_refund_status,'order-cancel:'||p_order_id::text)
 on conflict(tenant_id,idempotency_key) do nothing;
 return v_result;
end $$;
revoke all on function public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid) from public,anon,authenticated;
grant execute on function public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid) to service_role;

create or replace function public.materialize_order_cancellation_refund(
 p_tenant_id uuid,p_order_id uuid,p_actor_user_id uuid,p_refund_request_id uuid,p_expected_version integer,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
 v_order public.orders%rowtype;v_refund public.order_refund_requests%rowtype;
 v_cancel public.order_cancellation_requests%rowtype;v_refund_record_id uuid;v_refund_code text;v_fingerprint text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='ORDER_REFUND_SERVICE_ROLE_REQUIRED';
 end if;
 if p_actor_user_id is null or p_expected_version is null or p_expected_version<1
  or length(coalesce(p_idempotency_key,'')) not between 8 and 120 then
  raise exception using errcode='22023',message='ORDER_REFUND_INPUT_INVALID';
 end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception using errcode='P0002',message='ORDER_REFUND_ORDER_NOT_FOUND';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,v_order.branch_id) then
  raise exception using errcode='42501',message='ORDER_REFUND_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_refund from public.order_refund_requests
 where id=p_refund_request_id and tenant_id=p_tenant_id and branch_id=v_order.branch_id and order_id=p_order_id
 for update;
 if not found then raise exception using errcode='P0002',message='ORDER_REFUND_REQUEST_NOT_FOUND';end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'order_id',p_order_id,
  'actor_user_id',p_actor_user_id,'refund_request_id',p_refund_request_id,'expected_version',p_expected_version)::text,'sha256'),'hex');
 if v_refund.refund_record_id is not null then
  if v_refund.materialization_idempotency_key<>p_idempotency_key
   or v_refund.materialization_payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='ORDER_REFUND_MATERIALIZATION_IDEMPOTENCY_MISMATCH';
  end if;
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'refundRequestId',v_refund.id,
   'refundRecordId',v_refund.refund_record_id,'status','submitted','idempotentReplay',true);
 end if;
 if v_order.state_version<>p_expected_version then
  raise exception using errcode='40001',message='ORDER_REFUND_STALE_VERSION';
 end if;
 if v_refund.status<>'requested' then raise exception using errcode='55000',message='ORDER_REFUND_REQUEST_NOT_PENDING';end if;
 select * into v_cancel from public.order_cancellation_requests
 where id=v_refund.cancellation_request_id and tenant_id=p_tenant_id and order_id=p_order_id for update;
 if not found or v_cancel.status<>'approved' then
  raise exception using errcode='55000',message='ORDER_CANCELLATION_NOT_APPROVED';
 end if;
 v_refund_code:='DLC-ORD-'||upper(substr(encode(extensions.digest(v_refund.id::text,'sha256'),'hex'),1,20));
 insert into public.refund_records(refund_code,order_id,branch_id,amount_idr,reason,status,requested_by)
 values(v_refund_code,p_order_id,v_order.branch_id,v_refund.amount_idr,
  left(v_cancel.reason,500),'requested',p_actor_user_id)
 returning id into v_refund_record_id;
 update public.order_refund_requests set status='submitted',refund_record_id=v_refund_record_id,
  materialization_idempotency_key=p_idempotency_key,materialization_payload_fingerprint=v_fingerprint,updated_at=now()
 where id=v_refund.id and status='requested';
 update public.order_cancellation_requests set refund_status='refund_requested',updated_at=now()
 where id=v_cancel.id and status='approved';
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'order.cancellation.refund_materialized','order',p_order_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',v_order.branch_id,'refund_request_id',v_refund.id,
   'refund_record_id',v_refund_record_id,'amount_idr',v_refund.amount_idr,'expected_order_version',p_expected_version));
 return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'refundRequestId',v_refund.id,
  'refundRecordId',v_refund_record_id,'amountIdr',v_refund.amount_idr,'status','submitted','idempotentReplay',false);
end $$;
revoke all on function public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text) from public,anon,authenticated;
grant execute on function public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text) to service_role;

create or replace function public.sync_order_cancellation_refund_from_ledger()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare
 v_request public.order_refund_requests%rowtype;
 v_order public.orders%rowtype;
 v_tenant_id uuid;
 v_paid_total bigint;
 v_processed_total bigint;
 v_next_payment_status text;
 v_transition_key text;
begin
 if new.order_id is null or new.status is not distinct from old.status then return new;end if;
 select * into v_request from public.order_refund_requests where refund_record_id=new.id for update;

 if new.status='processed' then
  if new.processed_by is null then raise exception using errcode='23514',message='ORDER_REFUND_PROCESSED_ACTOR_REQUIRED';end if;
  if v_request.id is not null then
   update public.order_refund_requests set status='refunded',updated_at=now() where id=v_request.id;
   update public.order_cancellation_requests set status='completed',refund_status='refunded'
    where id=v_request.cancellation_request_id and status='approved';
  end if;
  select * into v_order from public.orders where id=new.order_id for update;
  select b.tenant_id into v_tenant_id from public.branches b where b.id=v_order.branch_id;
  if v_tenant_id is null then raise exception using errcode='23503',message='ORDER_REFUND_BRANCH_TENANT_REQUIRED';end if;
  select coalesce(sum(p.amount_idr),0)::bigint into v_paid_total from public.payment_records p
   where p.order_id=new.order_id and p.status in ('paid','refunded');
  if v_paid_total<=0 then raise exception using errcode='55000',message='ORDER_REFUND_PAID_PAYMENT_TOTAL_REQUIRED';end if;
  select coalesce(sum(r.amount_idr),0)::bigint into v_processed_total from public.refund_records r
   where r.order_id=new.order_id and r.status='processed';
  v_next_payment_status:=case when v_processed_total>=v_paid_total then 'refunded' else 'partially_refunded' end;
  if v_order.payment_status in ('paid','partially_refunded') and v_order.payment_status<>v_next_payment_status then
   v_transition_key:='order-refund-processed:'||new.id::text;
   perform public.pos_transition_order_state_atomic(v_tenant_id,v_order.branch_id,new.processed_by,
    new.order_id,'payment',v_next_payment_status,v_order.state_version,v_transition_key,null,null,'Order refund processed');
  end if;
 elsif new.status in ('failed','rejected') then
  if v_request.id is not null then
   update public.order_refund_requests set status='failed',updated_at=now() where id=v_request.id;
   update public.order_cancellation_requests set refund_status='failed'
    where id=v_request.cancellation_request_id and status='approved';
  end if;
 elsif new.status='approved' then
  if v_request.id is not null then
   update public.order_refund_requests set status='approved',updated_at=now() where id=v_request.id;
   update public.order_cancellation_requests set refund_status='refund_approved',updated_at=now()
    where id=v_request.cancellation_request_id and status='approved';
  end if;
 elsif new.status='requested' then
  if v_request.id is not null then
   update public.order_refund_requests set status='submitted',updated_at=now() where id=v_request.id;
   update public.order_cancellation_requests set refund_status='refund_requested'
    where id=v_request.cancellation_request_id and status='approved';
  end if;
 end if;
 return new;
end $fn$;

revoke all on function public.sync_order_cancellation_refund_from_ledger() from public,anon,authenticated;
drop trigger if exists trg_sync_order_cancellation_refund_from_ledger on public.refund_records;
create trigger trg_sync_order_cancellation_refund_from_ledger after update of status on public.refund_records
 for each row execute function public.sync_order_cancellation_refund_from_ledger();

create or replace function public.claim_order_notification_outbox(p_worker_id text,p_lease_seconds integer)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v public.order_notification_outbox%rowtype;v_consent boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='NOTIFICATION_SERVICE_ROLE_REQUIRED';end if;
 if p_lease_seconds<10 or p_lease_seconds>300 then raise exception 'invalid_notification_lease';end if;
 select * into v from public.order_notification_outbox
 where ((status in ('queued','retry_pending') and next_attempt_at<=now()) or (status='processing' and lease_expires_at<=now()))
 order by next_attempt_at,created_at for update skip locked limit 1;
 if not found then return null;end if;
 select consent into v_consent from public.order_notification_preferences
 where tenant_id=v.tenant_id and customer_token_hash=v.customer_token_hash and channel=v.channel;
 if not coalesce(v_consent,false) then
  update public.order_notification_outbox set status='suppressed',updated_at=now() where id=v.id returning * into v;
  return jsonb_build_object('id',v.id,'consent',false);
 end if;
 update public.order_notification_outbox set status='processing',lease_owner=p_worker_id,lease_expires_at=now()+make_interval(secs=>p_lease_seconds),
  attempt_count=attempt_count+1,updated_at=now() where id=v.id returning * into v;
 return jsonb_build_object('id',v.id,'orderId',v.order_id,'idempotencyKey',v.idempotency_key,'recipient',v.recipient,
  'message',v.message,'consent',true,'attemptCount',v.attempt_count);
end $$;
revoke all on function public.claim_order_notification_outbox(text,integer) from public,anon,authenticated;
grant execute on function public.claim_order_notification_outbox(text,integer) to service_role;

create or replace function public.complete_order_notification_attempt(
 p_event_id uuid,p_worker_id text,p_status text,p_reason text,p_provider_message_id text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v public.order_notification_outbox%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='NOTIFICATION_SERVICE_ROLE_REQUIRED';end if;
 if p_status not in ('sent','suppressed') then raise exception 'invalid_notification_completion';end if;
 update public.order_notification_outbox set status=p_status,provider_message_id=p_provider_message_id,last_error=p_reason,
  lease_owner=null,lease_expires_at=null,updated_at=now()
 where id=p_event_id and status='processing' and lease_owner=p_worker_id returning * into v;
 if not found then raise exception 'notification_lease_lost';end if;
 insert into public.order_notification_attempts(tenant_id,outbox_id,attempt_number,status,provider_message_id,error_code)
 values(v.tenant_id,v.id,v.attempt_count,p_status,p_provider_message_id,p_reason);
 return jsonb_build_object('eventId',v.id,'status',v.status,'providerMessageId',v.provider_message_id);
end $$;
revoke all on function public.complete_order_notification_attempt(uuid,text,text,text,text) from public,anon,authenticated;
grant execute on function public.complete_order_notification_attempt(uuid,text,text,text,text) to service_role;

create or replace function public.record_order_notification_failure(
 p_event_id uuid,p_worker_id text,p_error_code text,p_retryable boolean
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v public.order_notification_outbox%rowtype;v_status text;v_delay integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='NOTIFICATION_SERVICE_ROLE_REQUIRED';end if;
 select * into v from public.order_notification_outbox where id=p_event_id and status='processing' and lease_owner=p_worker_id for update;
 if not found then raise exception 'notification_lease_lost';end if;
 v_status:=case when not coalesce(p_retryable,false) or v.attempt_count>=5 then 'dead_letter' else 'retry_pending' end;
 v_delay:=least(3600,(30*(2^greatest(v.attempt_count-1,0)))::integer);
 update public.order_notification_outbox set status=v_status,last_error=left(p_error_code,200),
  next_attempt_at=now()+make_interval(secs=>v_delay),lease_owner=null,lease_expires_at=null,updated_at=now()
 where id=v.id returning * into v;
 insert into public.order_notification_attempts(tenant_id,outbox_id,attempt_number,status,error_code)
 values(v.tenant_id,v.id,v.attempt_count,v.status,p_error_code);
 return jsonb_build_object('eventId',v.id,'status',v.status,'attemptCount',v.attempt_count,'nextAttemptAt',v.next_attempt_at);
end $$;
revoke all on function public.record_order_notification_failure(uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function public.record_order_notification_failure(uuid,text,text,boolean) to service_role;

-- Order routing and availability functions.

-- DESIGN DRAFT ONLY — NOT A MIGRATION.
-- Supplemental RPCs for D03-F03 and D03-F04.
-- Depends on ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql and POS_SHIFT_CASH_DRAFT.sql.


alter table public.order_branch_routing_decisions
 add column if not exists service_date date,
 add column if not exists slot_time time,
 add column if not exists capacity_slot_id uuid references public.branch_capacity_slots(id) on delete restrict;

create or replace function public.quote_order_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_service_date date,p_requested_time time,p_items jsonb
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_hours public.branch_operating_hours%rowtype;v_exception public.branch_operating_exceptions%rowtype;
 v_open time;v_close time;v_cutoff integer;v_capacity integer;v_reserved integer:=0;v_slot timestamptz;v_item jsonb;v_product public.products%rowtype;
 v_available integer;v_items jsonb:='[]'::jsonb;v_ok boolean:=true;v_reason text:='available';
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is null or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'order_items_required';end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id and status='active';
 if not found then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 select * into v_exception from public.branch_operating_exceptions where tenant_id=p_tenant_id and branch_id=p_branch_id and service_date=p_service_date;
 if found then
  if v_exception.is_closed then v_ok:=false;v_reason:='branch_closed_exception';
  else v_open:=v_exception.opens_at;v_close:=v_exception.closes_at;v_cutoff:=0;v_capacity:=coalesce(v_exception.capacity_override,0);end if;
 else
  select * into v_hours from public.branch_operating_hours where tenant_id=p_tenant_id and branch_id=p_branch_id
   and weekday=extract(dow from p_service_date)::smallint and is_active=true;
  if not found then v_ok:=false;v_reason:='operating_hours_not_configured';
  else v_open:=v_hours.opens_at;v_close:=v_hours.closes_at;v_cutoff:=v_hours.cutoff_minutes;v_capacity:=v_hours.max_orders_per_slot;end if;
 end if;
 if v_ok and (p_requested_time<v_open or p_requested_time>=v_close) then v_ok:=false;v_reason:='outside_operating_hours';end if;
 v_slot:=(p_service_date::text||' '||p_requested_time::text)::timestamp at time zone v_branch.timezone;
 if v_ok and v_slot<now()+make_interval(mins=>coalesce(v_cutoff,0)) then v_ok:=false;v_reason:='order_cutoff_passed';end if;
 select reserved_count into v_reserved from public.branch_capacity_slots where tenant_id=p_tenant_id and branch_id=p_branch_id
  and service_date=p_service_date and slot_time=p_requested_time;
 if found then v_capacity:=least(coalesce(v_capacity,0),(select capacity from public.branch_capacity_slots where tenant_id=p_tenant_id and branch_id=p_branch_id and service_date=p_service_date and slot_time=p_requested_time));
 else v_reserved:=0;end if;
 if v_ok and v_reserved>=coalesce(v_capacity,0) then v_ok:=false;v_reason:='branch_capacity_full';end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'productId')::uuid and is_active=true;
  if not found then v_ok:=false;v_available:=0;v_reason:='product_not_active';
  elsif not exists(select 1 from public.tenant_product_catalog c where c.tenant_id=p_tenant_id
    and c.product_id=v_product.id and c.is_active and c.mapping_status='approved') then
   v_ok:=false;v_available:=0;v_reason:='tenant_catalog_not_approved';
  elsif not exists(select 1 from public.branch_product_availability a where a.tenant_id=p_tenant_id
    and a.branch_id=p_branch_id and a.product_id=v_product.id and a.is_available
    and (a.starts_at is null or a.starts_at<=v_slot) and (a.ends_at is null or a.ends_at>v_slot)) then
   v_ok:=false;v_available:=0;v_reason:='product_unavailable_at_branch';
  elsif not v_product.stock_tracking_enabled then v_available:=greatest(1,(v_item->>'quantity')::integer);
  else
   select greatest(capacity-reserved_quantity,0) into v_available from public.branch_product_capacity
    where branch_id=p_branch_id and product_id=v_product.id and service_date=p_service_date;
   if not found then v_available:=0;end if;
  end if;
  if v_available<(v_item->>'quantity')::integer then v_ok:=false;v_reason:='product_capacity_insufficient';end if;
  v_items:=v_items||jsonb_build_array(jsonb_build_object('productId',v_item->>'productId',
   'requestedQuantity',(v_item->>'quantity')::integer,'availableQuantity',coalesce(v_available,0)));
 end loop;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'accepted',v_ok,'timezone',v_branch.timezone,
  'serviceDate',p_service_date,'requestedTime',p_requested_time,'reason',v_reason,'items',v_items,
  'capacity',coalesce(v_capacity,0),'reservedCount',coalesce(v_reserved,0),'alternatives','[]'::jsonb);
end $$;
revoke all on function public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb) from public,anon,authenticated;
grant execute on function public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb) to service_role;

create or replace function public.reserve_order_branch(
 p_tenant_id uuid,p_order_id uuid,p_actor_user_id uuid,p_postal_code text,p_service_date date,p_idempotency_key text,p_items jsonb
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_order public.orders%rowtype;v_area record;v_branch public.branches%rowtype;v_hours public.branch_operating_hours%rowtype;
 v_exception public.branch_operating_exceptions%rowtype;v_slot public.branch_capacity_slots%rowtype;v_item jsonb;v_product public.products%rowtype;
 v_ok boolean;v_total integer:=0;v_reservation_id uuid;v_decision public.order_branch_routing_decisions%rowtype;v_time time;v_service_at timestamptz;v_cutoff integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is null or not exists(select 1 from public.tenant_memberships m where m.tenant_id=p_tenant_id and m.user_id=p_actor_user_id and m.status='active') then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 if length(coalesce(p_postal_code,''))<4 or p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'invalid_order_route_request';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_order_id::text||':'||p_idempotency_key,0));
 select * into v_decision from public.order_branch_routing_decisions where tenant_id=p_tenant_id and order_id=p_order_id;
 if found then
  if v_decision.idempotency_key<>p_idempotency_key then raise exception 'order_already_routed_with_different_key';end if;
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'branchId',v_decision.branch_id,
   'reservationId',v_decision.reservation_id,'reservedCapacity',v_decision.capacity_reserved,'reason',v_decision.reason,'overCapacity',false,'replayed',true);
 end if;
 select o.* into v_order from public.orders o left join public.branches existing_branch on existing_branch.id=o.branch_id
 where o.id=p_order_id and (o.branch_id is null or existing_branch.tenant_id=p_tenant_id) for update of o;
 if not found then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 v_time:=coalesce(nullif(v_order.requested_time,'')::time,time '12:00');
 for v_area in
  select a.branch_id,a.priority from public.branch_service_areas a join public.branches b on b.id=a.branch_id
  where a.tenant_id=p_tenant_id and a.is_active=true and p_postal_code=any(a.postal_codes) and b.status='active'
   and (v_order.branch_id is null or a.branch_id=v_order.branch_id)
  order by a.priority asc,a.branch_id
 loop
  select * into v_branch from public.branches where id=v_area.branch_id and tenant_id=p_tenant_id;
  v_cutoff:=0;v_hours:=null;v_exception:=null;
  v_service_at:=(p_service_date::text||' '||v_time::text)::timestamp at time zone v_branch.timezone;
  select * into v_exception from public.branch_operating_exceptions where tenant_id=p_tenant_id and branch_id=v_area.branch_id and service_date=p_service_date;
  if found and v_exception.is_closed then continue;end if;
  if found then
   if v_time<v_exception.opens_at or v_time>=v_exception.closes_at then continue;end if;
   v_cutoff:=0;
  else
   select * into v_hours from public.branch_operating_hours where tenant_id=p_tenant_id and branch_id=v_area.branch_id
    and weekday=extract(dow from p_service_date)::smallint and is_active=true;
   if not found or v_time<v_hours.opens_at or v_time>=v_hours.closes_at then continue;end if;
   v_cutoff:=v_hours.cutoff_minutes;
  end if;
  if v_service_at<now()+make_interval(mins=>coalesce(v_cutoff,0)) then continue;end if;
  insert into public.branch_capacity_slots(tenant_id,branch_id,service_date,slot_time,capacity,reserved_count)
  values(p_tenant_id,v_area.branch_id,p_service_date,v_time,coalesce(v_exception.capacity_override,v_hours.max_orders_per_slot,50),0)
  on conflict(tenant_id,branch_id,service_date,slot_time) do nothing;
  select * into v_slot from public.branch_capacity_slots where tenant_id=p_tenant_id and branch_id=v_area.branch_id
   and service_date=p_service_date and slot_time=v_time for update;
  if not found or v_slot.reserved_count>=v_slot.capacity then continue;end if;
  v_ok:=true;v_total:=0;
  for v_item in select value from jsonb_array_elements(p_items) loop
   select * into v_product from public.products where id=(v_item->>'productId')::uuid and is_active=true;
   if not found then v_ok:=false;exit;end if;
   if not exists(select 1 from public.tenant_product_catalog c where c.tenant_id=p_tenant_id
     and c.product_id=v_product.id and c.is_active and c.mapping_status='approved') then v_ok:=false;exit;end if;
   if not exists(select 1 from public.branch_product_availability a where a.tenant_id=p_tenant_id
     and a.branch_id=v_area.branch_id and a.product_id=v_product.id and a.is_available
     and (a.starts_at is null or a.starts_at<=v_service_at) and (a.ends_at is null or a.ends_at>v_service_at)) then v_ok:=false;exit;end if;
   if v_product.stock_tracking_enabled then
    perform 1 from public.branch_product_capacity where branch_id=v_area.branch_id and product_id=v_product.id
     and service_date=p_service_date and capacity-reserved_quantity>=(v_item->>'quantity')::integer for update;
    if not found then v_ok:=false;exit;end if;
   end if;
   v_total:=v_total+(v_item->>'quantity')::integer;
  end loop;
  if not v_ok then continue;end if;
  update public.branch_capacity_slots set reserved_count=reserved_count+1,updated_at=now() where id=v_slot.id;
  for v_item in select value from jsonb_array_elements(p_items) loop
   select * into v_product from public.products where id=(v_item->>'productId')::uuid;
   if v_product.stock_tracking_enabled then
    update public.branch_product_capacity set reserved_quantity=reserved_quantity+(v_item->>'quantity')::integer,updated_at=now()
     where branch_id=v_area.branch_id and product_id=v_product.id and service_date=p_service_date
      and reserved_quantity+(v_item->>'quantity')::integer<=capacity;
    if not found then raise exception 'branch_product_capacity_race';end if;
   end if;
   insert into public.order_reservations(order_id,product_id,service_date,quantity,status,expires_at,branch_id)
   values(p_order_id,v_product.id,p_service_date,(v_item->>'quantity')::integer,'active',now()+interval '30 minutes',v_area.branch_id);
  end loop;
  update public.orders set branch_id=v_area.branch_id,version=version+1,updated_at=now()
   where id=p_order_id and (branch_id is null or branch_id=v_area.branch_id);
  insert into public.order_branch_routing_decisions(tenant_id,order_id,branch_id,postal_code,reservation_id,reason,capacity_reserved,idempotency_key,service_date,slot_time,capacity_slot_id)
  values(p_tenant_id,p_order_id,v_area.branch_id,p_postal_code,null,'postal_code_match_capacity_reserved',v_total,p_idempotency_key,p_service_date,v_time,v_slot.id)
  returning * into v_decision;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'order_branch_routed','order',p_order_id::text,jsonb_build_object('tenant_id',p_tenant_id,'branch_id',v_area.branch_id,'postal_code',p_postal_code,'reserved_capacity',v_total));
  return jsonb_build_object('tenantId',p_tenant_id,'orderId',p_order_id,'branchId',v_area.branch_id,
   'reservationId',v_decision.id,'reservedCapacity',v_total,'reason',v_decision.reason,'overCapacity',false,'replayed',false);
 end loop;
 raise exception using errcode='P0001',message='NO_ELIGIBLE_BRANCH_CAPACITY';
end $$;
revoke all on function public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb) from public,anon,authenticated;
grant execute on function public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb) to service_role;

create or replace function public.release_order_branch_capacity(
 p_tenant_id uuid,p_order_id uuid,p_actor_user_id uuid,p_reservation_id uuid,p_reason text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_decision public.order_branch_routing_decisions%rowtype;v_res public.order_reservations%rowtype;v_count integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='ORDER_SERVICE_ROLE_REQUIRED';end if;
 if p_actor_user_id is not null and not exists(select 1 from public.tenant_memberships m where m.tenant_id=p_tenant_id and m.user_id=p_actor_user_id and m.status='active') then raise exception using errcode='42501',message='ORDER_TENANT_SCOPE_DENIED';end if;
 select * into v_decision from public.order_branch_routing_decisions where tenant_id=p_tenant_id and order_id=p_order_id and id=p_reservation_id for update;
 if not found then return jsonb_build_object('tenantId',p_tenant_id,'reservationId',p_reservation_id,'released',false,'reason','not_found');end if;
 if p_actor_user_id is not null and not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,v_decision.branch_id) then raise exception using errcode='42501',message='ORDER_BRANCH_SCOPE_DENIED';end if;
 if v_decision.capacity_released_at is not null then
  return jsonb_build_object('tenantId',p_tenant_id,'reservationId',p_reservation_id,'released',true,'idempotentReplay',true,'reservationCount',0);
 end if;
 for v_res in select * from public.order_reservations where order_id=p_order_id and branch_id=v_decision.branch_id and status in ('active','held_for_verification') for update loop
  update public.branch_product_capacity set reserved_quantity=greatest(0,reserved_quantity-v_res.quantity),updated_at=now()
   where branch_id=v_res.branch_id and product_id=v_res.product_id and service_date=v_res.service_date;
  update public.order_reservations set status='released',released_at=now(),updated_at=now() where id=v_res.id;
  v_count:=v_count+1;
 end loop;
 if v_decision.capacity_slot_id is not null then
  update public.branch_capacity_slots set reserved_count=greatest(0,reserved_count-1),updated_at=now() where id=v_decision.capacity_slot_id;
 end if;
 update public.order_branch_routing_decisions set capacity_released_at=now() where id=v_decision.id and capacity_released_at is null;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'order_branch_capacity_released','order',p_order_id::text,jsonb_build_object('tenant_id',p_tenant_id,'reason',p_reason,'reservation_count',v_count));
 return jsonb_build_object('tenantId',p_tenant_id,'reservationId',p_reservation_id,'released',true,'reservationCount',v_count);
end $$;
revoke all on function public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text) to service_role;
