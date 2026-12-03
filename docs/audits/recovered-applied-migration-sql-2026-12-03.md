# Recovered applied migration SQL — archival only (2026-12-03)

> **ARCHIVAL RECORD — DO NOT EXECUTE.**
> This file preserves SQL bodies recovered from the Supabase staging migration-history table for applied records that have no matching file in the current GitHub staging migration directory.
> It is intentionally outside `supabase/migrations/`; it is not a migration, replacement migration, or instruction to apply SQL.
> The source history was queried read-only. No migration rows or schema objects were changed.
> Before any future source restoration, compare the SQL against the current schema and all later migrations, and preserve the original applied version/name exactly.

- Repository: `dlice8888/dlice-landing-page`, source branch `staging`
- Supabase staging project: `higoadrzxnhzbbwhdbmh`
- Recovered database-only records: 30; additional divergent applied alias bodies: 3
- Duplicate SQL bodies among these records: 3 identical pairs (see provenance report)
- Secret scan: no private-key, AWS key, JWT, 64-hex token, or obvious secret/password assignment literals detected by the audit patterns. This is not a guarantee that arbitrary SQL is free of all sensitive data.


## Subsequent inventory note — after PR #179/#184 merge (2026-12-03)

This archive preserves a historical read-only extraction made when the source inventory was 82 files and applied history was 111 rows. After PR #179 merged, the current staging inventory is 110 source files and 114 applied rows. Reconciliation now identifies 17 canonical-name alias pairs, 1 source-only file, and 2 database-only applied rows. Six newly restored source files were compared byte-for-byte with their archived applied bodies and match exactly. The earlier eight-pair review found five identical bodies and three divergent bodies. Three additional API-applied aliases have direct MD5 mismatches against source text and remain unresolved pending normalized SQL comparison. The current reconciliation report records the mapping and caveats. Historical counts below must not be treated as the current inventory. This archive remains non-executable and is retained only as provenance evidence.

## 20261129104922 — 20261129100000_order_management_workflows

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `b34d607c6a18f6295d11bf20386814e3`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Source migration for D03 Order Management and Routing workflows.
-- Candidate only: do not apply to staging until exact-head replay and independent RLS/ACL/FK review pass.
-- Implements customer/staff cancellation requests, actor-bound idempotency, canonical state transitions,
-- Finance refund-ledger materialization and WIB/WITA/WIT cutoff routing.
-- D03-F01/F03/F04/F05/F06/F09/F10: routing, availability, timeline, history and notification outbox.
-- Dependencies:
-- 1) 20261128103000_pos_shift_cash_workflow.sql defines pos_actor_can_access_branch(uuid,uuid,uuid).
-- 2) 20261128103500_order_state_transition_atomic.sql defines pos_transition_order_state_atomic(...).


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

```

---

## 20261129104925 — 20261129153000_refund_request_atomic

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `1490cc3145ae12da4e65c553c5487057`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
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

```

---

## 20261129144343 — tenant_account_type_hq_authority

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `d7b16c2eb70df19319841db5fc33b74c`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- D' Lice FnB OS: tenant account classification, fail-closed standard default.
-- Staging migration only. Existing tenants remain standard until an authorized HQ actor reclassifies them.
alter table public.tenants
  add column if not exists account_type text not null default 'standard';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.tenants'::regclass
      and conname = 'tenants_account_type_check'
  ) then
    alter table public.tenants
      add constraint tenants_account_type_check
      check (account_type in ('standard', 'reseller')) not valid;
  end if;
end $$;

alter table public.tenants validate constraint tenants_account_type_check;

create table if not exists public.tenant_account_type_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  previous_account_type text not null check (previous_account_type in ('standard','reseller')),
  next_account_type text not null check (next_account_type in ('standard','reseller')),
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  reason text not null check (length(btrim(reason)) between 8 and 500),
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
  created_at timestamptz not null default now(),
  unique (tenant_id, idempotency_key)
);

create index if not exists tenant_account_type_events_tenant_created_idx
  on public.tenant_account_type_events (tenant_id, created_at desc);

alter table public.tenant_account_type_events enable row level security;
drop policy if exists tenant_account_type_events_deny_direct_client_access
  on public.tenant_account_type_events;
create policy tenant_account_type_events_deny_direct_client_access
  on public.tenant_account_type_events for all to anon, authenticated
  using (false) with check (false);
revoke all on public.tenant_account_type_events from public, anon, authenticated;
grant all on public.tenant_account_type_events to service_role;

create or replace function public.prevent_tenant_account_type_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = '42501', message = 'TENANT_ACCOUNT_TYPE_EVENT_IMMUTABLE';
end;
$$;
revoke all on function public.prevent_tenant_account_type_event_mutation() from public, anon, authenticated, service_role;
drop trigger if exists tenant_account_type_events_immutable on public.tenant_account_type_events;
create trigger tenant_account_type_events_immutable
before update or delete on public.tenant_account_type_events
for each row execute function public.prevent_tenant_account_type_event_mutation();

create or replace function public.set_tenant_account_type_atomic(
  p_tenant_id uuid,
  p_account_type text,
  p_actor_user_id uuid,
  p_reason text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant public.tenants%rowtype;
  v_event public.tenant_account_type_events%rowtype;
  v_authorized boolean;
begin
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_actor_user_id is null
     or p_account_type is null or p_account_type not in ('standard','reseller')
     or p_reason is null or length(btrim(p_reason)) not between 8 and 500
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
    raise exception using errcode = '22023', message = 'TENANT_ACCOUNT_TYPE_INPUT_INVALID';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text || ':' || p_idempotency_key, 0));
  select * into v_event
  from public.tenant_account_type_events
  where tenant_id = p_tenant_id and idempotency_key = p_idempotency_key;
  if found then
    if v_event.next_account_type <> p_account_type
       or v_event.actor_user_id <> p_actor_user_id
       or v_event.reason <> btrim(p_reason) then
      raise exception using errcode = '23505', message = 'TENANT_ACCOUNT_TYPE_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', v_event.next_account_type,
      'event_id', v_event.id, 'idempotent_replay', true);
  end if;

  select * into v_tenant from public.tenants where id = p_tenant_id for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'TENANT_NOT_FOUND';
  end if;

  select exists (
    select 1 from public.tenant_memberships tm
    where tm.tenant_id = p_tenant_id and tm.user_id = p_actor_user_id
      and tm.status = 'active' and tm.role in ('tenant_owner','tenant_admin')
    union all
    select 1 from public.admin_profiles ap
    where ap.user_id = p_actor_user_id and ap.is_active = true and ap.role = 'owner'
  ) into v_authorized;
  if not v_authorized then
    raise exception using errcode = '42501', message = 'TENANT_ACCOUNT_TYPE_HQ_AUTHORITY_REQUIRED';
  end if;

  if v_tenant.account_type = p_account_type then
    return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', v_tenant.account_type,
      'event_id', null, 'unchanged', true, 'idempotent_replay', false);
  end if;

  update public.tenants
    set account_type = p_account_type, updated_at = now()
    where id = p_tenant_id;

  insert into public.tenant_account_type_events
    (tenant_id, previous_account_type, next_account_type, actor_user_id, reason, idempotency_key)
  values
    (p_tenant_id, v_tenant.account_type, p_account_type, p_actor_user_id, btrim(p_reason), btrim(p_idempotency_key))
  returning * into v_event;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (p_actor_user_id, 'tenant_account_type_changed', 'tenant', p_tenant_id::text,
    jsonb_build_object('previous_account_type', v_tenant.account_type,
      'next_account_type', p_account_type, 'reason', btrim(p_reason), 'event_id', v_event.id));

  return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', p_account_type,
    'event_id', v_event.id, 'idempotent_replay', false);
end;
$$;

revoke all on function public.set_tenant_account_type_atomic(uuid,text,uuid,text,text)
  from public, anon, authenticated;
grant execute on function public.set_tenant_account_type_atomic(uuid,text,uuid,text,text)
  to service_role;

```

---

## 20261129144700 — tenant_account_type_actor_fk_index

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `223c23ccb7e1b1906cc00bdde5db46a4`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create index if not exists tenant_account_type_events_actor_created_idx on public.tenant_account_type_events (actor_user_id, created_at desc);
```

---

## 20261129145201 — pos_payment_intent_midtrans_event_atomic

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `c441554a6bf5c31d069f9a886635528e`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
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
 else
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

```

---

## 20261129145243 — pos_midtrans_event_guard_and_receipt_snapshot_fix

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `ad30036dc00d576d583d741d6fecd88f`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$old$;
 v_new := $new$if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_RECEIPT_SNAPSHOT_REFRESH_POINT_NOT_FOUND'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if p_provider_id<>'midtrans' or p_signature_verified is distinct from true
  or p_payload_hash !~ '^[0-9a-f]{64}$' or p_event_id is null or length(p_event_id)>180
  or p_provider_order_id is null or p_provider_transaction_id is null
  or p_amount_idr is null or p_amount_idr<=0 then$old$;
 v_new := $new$if p_provider_id is distinct from 'midtrans' or p_signature_verified is distinct from true
  or p_payload_hash is null or p_payload_hash !~ '^[0-9a-f]{64}$'
  or p_event_id is null or length(btrim(p_event_id)) not between 1 and 180
  or p_timestamp is null or p_provider_order_id is null or length(btrim(p_provider_order_id))=0
  or p_provider_transaction_id is null or length(btrim(p_provider_transaction_id))=0
  or p_transaction_status is null or p_status_code is null
  or p_amount_idr is null or p_amount_idr<=0 then$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_EVENT_VALIDATION_GUARD_NOT_FOUND'; end if;
 v_def:=replace(v_def,v_old,v_new);
 execute v_def;
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if p_payment_method<>'midtrans' or p_provider_id<>'midtrans' then$old$;
 v_new := $new$if p_payment_method is distinct from 'midtrans' or p_provider_id is distinct from 'midtrans' then$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_INTENT_PROVIDER_GUARD_NOT_FOUND'; end if;
 execute replace(v_def,v_old,v_new);
end $$;

create index if not exists pos_payment_intents_created_by_idx on public.pos_payment_intents(created_by);
create index if not exists pos_provider_events_branch_received_idx on public.pos_provider_events(branch_id,received_at desc);

```

---

## 20261129145439 — pos_reseller_manual_approval_and_tender_atomic

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `a1eb814552a6f4f5159e11dd04bf9cf7`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Reseller-only manual proof, independent approval, and tender allocation.
create table if not exists public.pos_manual_payment_submissions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 payment_method text not null check (payment_method in ('bank_transfer','qris')),
 amount_idr bigint not null check (amount_idr>0),
 external_reference text not null check (length(btrim(external_reference)) between 1 and 120),
 proof_storage_path text not null check (length(btrim(proof_storage_path)) between 1 and 500),
 submitted_by uuid not null references auth.users(id) on delete restrict,
 idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
 payload_fingerprint text not null check (payload_fingerprint ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_manual_payment_submissions_sale_idx
 on public.pos_manual_payment_submissions(tenant_id,branch_id,sale_id,created_at desc);
create index if not exists pos_manual_payment_submissions_submitted_by_idx
 on public.pos_manual_payment_submissions(submitted_by,created_at desc);

create table if not exists public.pos_manual_payment_decisions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 submission_id uuid not null unique references public.pos_manual_payment_submissions(id) on delete restrict,
 decision text not null check (decision in ('approved','rejected')),
 approver_user_id uuid not null references auth.users(id) on delete restrict,
 reason text not null check (length(btrim(reason)) between 8 and 500),
 created_at timestamptz not null default now()
);
create index if not exists pos_manual_payment_decisions_tenant_created_idx
 on public.pos_manual_payment_decisions(tenant_id,created_at desc);
create index if not exists pos_manual_payment_decisions_approver_idx
 on public.pos_manual_payment_decisions(approver_user_id,created_at desc);

create table if not exists public.pos_tender_idempotency_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 idempotency_key text not null,
 payload_fingerprint text not null check(payload_fingerprint ~ '^[0-9a-f]{64}$'),
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_tender_idempotency_sale_idx
 on public.pos_tender_idempotency_requests(sale_id);

alter table public.pos_manual_payment_submissions enable row level security;
alter table public.pos_manual_payment_decisions enable row level security;
alter table public.pos_tender_idempotency_requests enable row level security;
drop policy if exists pos_manual_payment_submissions_deny_direct_client_access on public.pos_manual_payment_submissions;
create policy pos_manual_payment_submissions_deny_direct_client_access on public.pos_manual_payment_submissions
 for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_manual_payment_decisions_deny_direct_client_access on public.pos_manual_payment_decisions;
create policy pos_manual_payment_decisions_deny_direct_client_access on public.pos_manual_payment_decisions
 for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_tender_idempotency_requests_deny_direct_client_access on public.pos_tender_idempotency_requests;
create policy pos_tender_idempotency_requests_deny_direct_client_access on public.pos_tender_idempotency_requests
 for all to anon,authenticated using(false) with check(false);
revoke all on public.pos_manual_payment_submissions,public.pos_manual_payment_decisions,public.pos_tender_idempotency_requests from public,anon,authenticated;
grant all on public.pos_manual_payment_submissions,public.pos_manual_payment_decisions,public.pos_tender_idempotency_requests to service_role;

create or replace function public.prevent_pos_manual_payment_ledger_mutation()
returns trigger language plpgsql set search_path=''
as $$ begin raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_LEDGER_IMMUTABLE'; end $$;
revoke all on function public.prevent_pos_manual_payment_ledger_mutation() from public,anon,authenticated,service_role;
drop trigger if exists pos_manual_payment_submissions_immutable on public.pos_manual_payment_submissions;
create trigger pos_manual_payment_submissions_immutable before update or delete on public.pos_manual_payment_submissions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_manual_payment_decisions_immutable on public.pos_manual_payment_decisions;
create trigger pos_manual_payment_decisions_immutable before update or delete on public.pos_manual_payment_decisions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

create or replace function public.pos_submit_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_payment_method text,
 p_amount_idr bigint,p_reference text,p_proof_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_account_type text; v_existing public.pos_manual_payment_submissions%rowtype; v_fp text;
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
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_RESELLER_ONLY';end if;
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
end $$;
revoke all on function public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text) to service_role;

create or replace function public.pos_decide_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_submission_id uuid,p_decision text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_submission public.pos_manual_payment_submissions%rowtype; v_role text; v_decision public.pos_manual_payment_decisions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_MANUAL_PAYMENT_DECISION_INVALID';
 end if;
 select * into v_submission from public.pos_manual_payment_submissions
 where id=p_submission_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND';end if;
 if v_submission.submitted_by=p_actor_user_id then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED';end if;
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,
  array['tenant_owner','tenant_admin','branch_manager','finance_manager','finance_head']);
 if v_role is null then raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVER_ROLE_REQUIRED';end if;
 if exists(select 1 from public.pos_manual_payment_decisions where submission_id=p_submission_id) then
  raise exception using errcode='23505',message='POS_MANUAL_PAYMENT_ALREADY_DECIDED';
 end if;
 insert into public.pos_manual_payment_decisions(tenant_id,branch_id,submission_id,decision,approver_user_id,reason)
 values(p_tenant_id,p_branch_id,p_submission_id,p_decision,p_actor_user_id,btrim(p_reason))
 returning * into v_decision;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_manual_payment_'||p_decision,'pos_manual_payment_submission',p_submission_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_submission.sale_id,'reason',btrim(p_reason),'submitter',v_submission.submitted_by,'approver_role',v_role));
 return jsonb_build_object('submissionId',p_submission_id,'decisionId',v_decision.id,'tenantId',p_tenant_id,'branchId',p_branch_id,
  'status',p_decision,'approverUserId',p_actor_user_id);
end $$;
revoke all on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

create or replace function public.pos_record_tender_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_idempotency_key text,
 p_payment_method text,p_amount_idr bigint,p_provider_event_id text,p_manual_approval_id uuid,p_manual_approved_by uuid,p_reference text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_submission public.pos_manual_payment_submissions%rowtype;
 v_decision public.pos_manual_payment_decisions%rowtype; v_existing public.pos_tender_idempotency_requests%rowtype;
 v_total bigint; v_fp text; v_tender_id uuid; v_sequence smallint; v_response jsonb; v_account_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_payment_method is null or p_payment_method not in ('cash','bank_transfer','qris') or p_amount_idr is null or p_amount_idr<=0
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_TENDER_INPUT_INVALID';
 end if;
 if p_provider_event_id is not null then raise exception using errcode='22023',message='POS_TENDER_PROVIDER_EVENT_USE_PROVIDER_RPC';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 select * into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found then raise exception using errcode='P0002',message='POS_SALE_NOT_FOUND';end if;
 if v_sale.payment_method<>p_payment_method then raise exception using errcode='23514',message='POS_TENDER_METHOD_MISMATCH';end if;
 if p_payment_method in ('bank_transfer','qris') then
  if v_account_type is distinct from 'reseller' or p_manual_approval_id is null or p_manual_approved_by is null then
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
end $$;
revoke all on function public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text) to service_role;

```

---

## 20261129145823 — pos_midtrans_duplicate_success_guard

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `2d20b6a46faa2a6dca60323ff015c159`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if v_sale.payment_status not in ('pending','paid') then raise exception using errcode='23514',message='POS_SALE_NOT_PAYABLE';end if;
  if v_sale.payment_status='pending' then
   update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  end if;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$old$;
 v_new := $new$if v_sale.payment_method is distinct from 'midtrans' then
   raise exception using errcode='23514',message='POS_SALE_NOT_MIDTRANS';
  end if;
  if v_sale.payment_status='paid' then
   if exists(select 1 from public.pos_sale_tenders t where t.sale_id=p_sale_id and t.payment_method='midtrans'
      and t.reference=left(p_provider_transaction_id,120)) then
    update public.pos_payment_intents set status='paid',updated_at=now() where id=v_intent.id;
    return jsonb_build_object('status','duplicate','eventId',p_event_id,'saleId',p_sale_id,'paymentStatus','paid');
   end if;
   raise exception using errcode='23514',message='POS_SALE_ALREADY_PAID_BY_DIFFERENT_TENDER';
  end if;
  if v_sale.payment_status<>'pending' then raise exception using errcode='23514',message='POS_SALE_NOT_PAYABLE';end if;
  update public.pos_sales set payment_status='paid' where id=p_sale_id and branch_id=p_branch_id;
  select * into v_sale from public.pos_sales where id=p_sale_id and branch_id=p_branch_id for update;
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;$new$;
 if position(v_old in v_def)=0 then raise exception 'MIDTRANS_DOUBLE_TENDER_GUARD_POINT_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

```

---

## 20261129150019 — pos_payment_ledger_fk_indexes

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `bb649c252dc11efc0375e84db1a0a4d3`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create index if not exists pos_provider_events_sale_received_idx on public.pos_provider_events(sale_id,received_at desc);
create index if not exists pos_manual_payment_submissions_branch_created_idx on public.pos_manual_payment_submissions(branch_id,created_at desc);
create index if not exists pos_manual_payment_submissions_sale_created_idx on public.pos_manual_payment_submissions(sale_id,created_at desc);
create index if not exists pos_manual_payment_decisions_branch_created_idx on public.pos_manual_payment_decisions(branch_id,created_at desc);
```

---

## 20261129150426 — pos_manual_proof_object_validation

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `523eb27a8667cb79e26446ee02449887`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then$old$;
 v_new := $new$if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not exists(select 1 from storage.objects o where o.bucket_id='dlice-payment-proofs'
   and o.name=btrim(p_proof_storage_path) and o.archived_at is null and o.is_delete_marker=false) then
  raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_PROOF_NOT_FOUND';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then$new$;
 if position(v_old in v_def)=0 then raise exception 'MANUAL_PAYMENT_PROOF_CHECK_INSERTION_POINT_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;
```

---

## 20261129150921 — pos_midtrans_settlement_finance_reconciliation

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `d5f04978f637d88bf0a752f977b312dc`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
alter table public.payment_settlements
 add column if not exists tenant_id uuid references public.tenants(id) on delete restrict;
alter table public.payment_settlements drop constraint if exists payment_settlements_payment_method_check;
alter table public.payment_settlements add constraint payment_settlements_payment_method_check
 check(payment_method in ('bank_transfer','qris','midtrans'));
create index if not exists payment_settlements_tenant_created_idx
 on public.payment_settlements(tenant_id,created_at desc);
create unique index if not exists finance_journal_pos_settlement_source_uidx
 on public.finance_journal_entries(source_type,source_id,debit_account) where source_type='pos_midtrans_settlement';

create or replace function public.pos_reconcile_settlement_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_settlement_id uuid,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
 v_settlement public.payment_settlements%rowtype;
 v_item jsonb; v_sale_id uuid; v_amount bigint; v_actual bigint; v_branch_id uuid;
 v_role text; v_result jsonb; v_variance bigint;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>500 then
  raise exception using errcode='22023',message='POS_SETTLEMENT_ITEMS_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
  where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role not in ('tenant_owner','tenant_admin','finance_manager','finance_head') and not exists(
  select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner'
 ) then
  raise exception using errcode='42501',message='POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED';
 end if;
 select * into v_settlement from public.payment_settlements
  where id=p_settlement_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='POS_SETTLEMENT_NOT_FOUND';
 end if;
 if v_settlement.payment_method<>'midtrans' or v_settlement.status not in ('pending','disputed') then
  raise exception using errcode='23514',message='POS_SETTLEMENT_NOT_MATCHABLE';
 end if;
 if v_settlement.net_amount_idr is null or v_settlement.net_amount_idr<>v_settlement.gross_amount_idr-v_settlement.fee_amount_idr
  or v_settlement.received_amount_idr is null then
  v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
  update public.payment_settlements set status='disputed',reconciled_by=p_actor_user_id,reconciled_at=now() where id=p_settlement_id;
  return jsonb_build_object('matched',false,'varianceIdr',v_variance,'tenantId',p_tenant_id,'settlementId',p_settlement_id,'status','disputed');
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
  select s.total_idr,s.branch_id into v_actual,v_branch_id
   from public.pos_sales s join public.branches b on b.id=s.branch_id
   where s.id=v_sale_id and b.tenant_id=p_tenant_id and s.payment_status='paid';
  if not found or v_actual<>v_amount then raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_AMOUNT_OR_TENANT_MISMATCH';end if;
  if not exists(select 1 from public.pos_sale_tenders t where t.sale_id=v_sale_id and t.payment_method='midtrans' and t.amount_idr=v_amount)
   or not exists(select 1 from public.pos_provider_events e where e.sale_id=v_sale_id and e.tenant_id=p_tenant_id
     and e.applied=true and e.amount_idr=v_amount and lower(e.transaction_status) in ('settlement','capture')) then
   raise exception using errcode='23514',message='POS_SETTLEMENT_SALE_HAS_NO_VERIFIED_MIDTRANS_EVENT';
  end if;
 end loop;
 v_result:=public.erp_match_payment_settlement(p_settlement_id,p_items,p_actor_user_id);
 select * into v_settlement from public.payment_settlements where id=p_settlement_id for update;
 if v_settlement.status='matched' then
  insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
  values(left('MTRX-'||v_settlement.settlement_code||'-NET',60),null,'pos_midtrans_settlement',p_settlement_id,
   v_settlement.settlement_date,'Bank Account','Midtrans Clearing',v_settlement.net_amount_idr,
   'Midtrans settlement net receipt '||v_settlement.settlement_code,'posted',p_actor_user_id)
  on conflict(entry_code) do nothing;
  if v_settlement.fee_amount_idr>0 then
   insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
   values(left('MTRX-'||v_settlement.settlement_code||'-FEE',60),null,'pos_midtrans_settlement',p_settlement_id,
    v_settlement.settlement_date,'Payment Processing Fees','Midtrans Clearing',v_settlement.fee_amount_idr,
    'Midtrans processing fee '||v_settlement.settlement_code,'posted',p_actor_user_id)
   on conflict(entry_code) do nothing;
  end if;
 end if;
 v_variance:=coalesce(v_settlement.received_amount_idr,0)-coalesce(v_settlement.net_amount_idr,0);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_midtrans_settlement_reconciled','payment_settlement',p_settlement_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'status',v_settlement.status,'gross_amount_idr',v_settlement.gross_amount_idr,
   'fee_amount_idr',v_settlement.fee_amount_idr,'net_amount_idr',v_settlement.net_amount_idr,
   'received_amount_idr',v_settlement.received_amount_idr,'variance_idr',v_variance,'match_result',v_result));
 return jsonb_build_object('matched',v_settlement.status='matched','varianceIdr',v_variance,'tenantId',p_tenant_id,
  'settlementId',p_settlement_id,'status',v_settlement.status,'grossMatchedIdr',v_settlement.gross_amount_idr);
end $$;
revoke all on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) to service_role;

```

---

## 20261129151238 — pos_refund_void_compensation_atomic

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `1019383ec39ebd9d5d57f53148acaa46`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- POS refunds, unpaid-sale void and compensation, plus partial-refund recognition.
alter table public.refund_records
 add column if not exists tenant_id uuid references public.tenants(id) on delete restrict;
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

```

---

## 20261129151338 — pos_refund_ledger_immutability_and_limits

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `3970cc1fdb71eb70bb240b304857a72f`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
drop trigger if exists pos_refund_items_immutable on public.pos_refund_items;
create trigger pos_refund_items_immutable before update or delete on public.pos_refund_items
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_refund_process_requests_immutable on public.pos_refund_process_requests;
create trigger pos_refund_process_requests_immutable before update or delete on public.pos_refund_process_requests
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();
drop trigger if exists pos_sale_void_requests_immutable on public.pos_sale_void_requests;
create trigger pos_sale_void_requests_immutable before update or delete on public.pos_sale_void_requests
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;$old$;
 v_new := $new$declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_line_total bigint; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_DECLARATION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select quantity into v_sold_qty from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;$old$;
 v_new := $new$select quantity,line_total_idr into v_sold_qty,v_line_total from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_ITEM_VALUE_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;$old$;
 v_new := $new$if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  if v_line_amount>floor(v_line_total::numeric*v_qty/v_sold_qty)::bigint then raise exception using errcode='23514',message='POS_REFUND_ITEM_AMOUNT_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_ITEM_AMOUNT_GUARD_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure) into v_def;
 v_old := $old$declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text;$old$;
 v_new := $new$declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text; v_role text;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_PROCESS_DECLARATION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_fp:=$old$;
 v_new := $new$if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,array['tenant_owner','tenant_admin','finance_manager','finance_head']);
 if v_role is null then raise exception using errcode='42501',message='POS_REFUND_PROCESSOR_ROLE_REQUIRED';end if;
 v_fp:=$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_PROCESS_ROLE_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

```

---

## 20261129151410 — pos_payment_success_dispatch_kds

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `3ce1309d3460a366b550207034e4ae22`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
drop trigger if exists pos_sales_payment_success_kds_dispatch on public.pos_sales;
create trigger pos_sales_payment_success_kds_dispatch
after update of payment_status on public.pos_sales
for each row
when (old.payment_status is distinct from new.payment_status and new.payment_status='paid')
execute function public.dlice_dispatch_kitchen_ticket();
```

---

## 20261129151614 — pos_refund_requires_verified_tender

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `86cce747b9fd5a2f2b49fac2ce6ef4d3`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));$old$;
 v_new := $new$if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 if (select coalesce(sum(t.amount_idr),0) from public.pos_sale_tenders t where t.sale_id=p_sale_id)<>v_sale.total_idr then
  raise exception using errcode='23514',message='POS_REFUND_REQUIRES_FULL_VERIFIED_TENDER';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_TENDER_EVIDENCE_GUARD_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;
```

---

## 20261129152426 — pos_midtrans_snap_transaction_persistence

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `eb4da1a7748af61d6e89ee0dece6bda7`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
alter table public.pos_payment_intents
 add column if not exists snap_token text,
 add column if not exists redirect_url text,
 add column if not exists provider_response_hash text,
 add column if not exists snap_created_at timestamptz;
alter table public.pos_payment_intents
 drop constraint if exists pos_payment_intents_provider_response_hash_check;
alter table public.pos_payment_intents
 add constraint pos_payment_intents_provider_response_hash_check
 check(provider_response_hash is null or provider_response_hash ~ '^[0-9a-f]{64}$');

create or replace function public.pos_attach_midtrans_snap_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_intent_id uuid,
 p_snap_token text,p_redirect_url text,p_provider_response_hash text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_intent public.pos_payment_intents%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_snap_token is null or length(btrim(p_snap_token)) not between 8 and 500
  or p_redirect_url is null or p_redirect_url not like 'https://app.sandbox.midtrans.com/snap/v2/vtweb/%'
  or p_provider_response_hash is null or p_provider_response_hash !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='MIDTRANS_SNAP_RESPONSE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_intent from public.pos_payment_intents
 where id=p_intent_id and tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id
  and provider_id='midtrans' for update;
 if not found or v_intent.status<>'pending' then raise exception using errcode='P0002',message='POS_PENDING_MIDTRANS_INTENT_NOT_FOUND';end if;
 if v_intent.snap_token is not null then
  return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
   'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',true);
 end if;
 update public.pos_payment_intents set snap_token=btrim(p_snap_token),redirect_url=p_redirect_url,
  provider_response_hash=p_provider_response_hash,snap_created_at=now(),updated_at=now()
 where id=v_intent.id returning * into v_intent;
 return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
  'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',false);
end $$;
revoke all on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) to service_role;

```

---

## 20261129152910 — pos_refund_approval_version_and_claim_context

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `f7d6be55752957c689d39e296c1de652`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer)'::regprocedure) into v_def;
 v_old := $old$if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then$old$;
 v_new := $new$if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 perform set_config('request.jwt.claim.role','service_role',true);
 if p_expected_version is null or p_expected_version<1 then raise exception using errcode='22023',message='POS_REFUND_EXPECTED_VERSION_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_DECISION_AUTH_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$ v_approval_id uuid; v_existing public.refund_records%rowtype;$old$;
 v_new := $new$ v_approval_id uuid; v_approval_version integer; v_existing public.refund_records%rowtype;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_APPROVAL_VERSION_DECL_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select id into v_approval_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);$old$;
 v_new := $new$select id,version into v_approval_id,v_approval_version from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'approvalVersion',v_approval_version,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_REPLAY_VERSION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select id into v_approval_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;$old$;
 v_new := $new$select id,version into v_approval_id,v_approval_version from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_NEW_VERSION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);$old$;
 v_new := $new$return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'approvalVersion',v_approval_version,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_RETURN_VERSION_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

```

---

## 20261129153253 — pos_reseller_hq_payment_instructions

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `c8c9e897c8791109b35883fd4dab997e`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create table if not exists public.reseller_payment_instructions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 version integer not null check(version>0),
 bank_name text not null check(length(btrim(bank_name)) between 2 and 120),
 account_holder text not null check(length(btrim(account_holder)) between 2 and 120),
 account_number_masked text not null check(length(btrim(account_number_masked)) between 4 and 32),
 bank_account_secret_id uuid not null references vault.secrets(id) on delete restrict,
 qris_storage_path text not null check(length(btrim(qris_storage_path)) between 1 and 500),
 effective_from timestamptz not null default now(),
 effective_until timestamptz,
 idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 120),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(tenant_id,version),
 unique(tenant_id,idempotency_key),
 check(effective_until is null or effective_until>effective_from)
);
create index if not exists reseller_payment_instructions_tenant_effective_idx
 on public.reseller_payment_instructions(tenant_id,effective_from desc,version desc);
create index if not exists reseller_payment_instructions_creator_idx
 on public.reseller_payment_instructions(created_by,created_at desc);
alter table public.reseller_payment_instructions enable row level security;
drop policy if exists reseller_payment_instructions_deny_direct_client_access on public.reseller_payment_instructions;
create policy reseller_payment_instructions_deny_direct_client_access on public.reseller_payment_instructions
 for all to anon,authenticated using(false) with check(false);
revoke all on public.reseller_payment_instructions from public,anon,authenticated;
grant all on public.reseller_payment_instructions to service_role;
drop trigger if exists reseller_payment_instructions_immutable on public.reseller_payment_instructions;
create trigger reseller_payment_instructions_immutable before update or delete on public.reseller_payment_instructions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

create or replace function public.pos_set_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_bank_name text,p_account_holder text,p_account_number_masked text,
 p_bank_account_secret_id uuid,p_qris_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_version integer;v_id uuid;v_account_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner') then
  raise exception using errcode='42501',message='POS_PLATFORM_OWNER_REQUIRED';
 end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 if p_bank_name is null or length(btrim(p_bank_name)) not between 2 and 120
  or p_account_holder is null or length(btrim(p_account_holder)) not between 2 and 120
  or p_account_number_masked is null or length(btrim(p_account_number_masked)) not between 4 and 32
  or p_bank_account_secret_id is null or p_qris_storage_path is null
  or split_part(p_qris_storage_path,'/',1)<>p_tenant_id::text
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_INVALID';
 end if;
 if not exists(select 1 from vault.decrypted_secrets where id=p_bank_account_secret_id and length(decrypted_secret)>0) then
  raise exception using errcode='P0002',message='POS_BANK_ACCOUNT_VAULT_SECRET_NOT_FOUND';
 end if;
 if not exists(select 1 from storage.objects where bucket_id='dlice-payment-assets' and name=btrim(p_qris_storage_path) and archived_at is null and is_delete_marker=false) then
  raise exception using errcode='P0002',message='POS_QRIS_ASSET_NOT_FOUND';
 end if;
 if exists(select 1 from public.reseller_payment_instructions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key) then
  select id,version into v_id,v_version from public.reseller_payment_instructions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
  return jsonb_build_object('instructionId',v_id,'tenantId',p_tenant_id,'version',v_version,'idempotentReplay',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':payment-instructions',0));
 select coalesce(max(version),0)+1 into v_version from public.reseller_payment_instructions where tenant_id=p_tenant_id;
 insert into public.reseller_payment_instructions(tenant_id,version,bank_name,account_holder,account_number_masked,
  bank_account_secret_id,qris_storage_path,idempotency_key,created_by)
 values(p_tenant_id,v_version,btrim(p_bank_name),btrim(p_account_holder),btrim(p_account_number_masked),
  p_bank_account_secret_id,btrim(p_qris_storage_path),btrim(p_idempotency_key),p_actor_user_id)
 returning id into v_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'reseller_payment_instructions_published','reseller_payment_instructions',v_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'version',v_version,'bank_name',btrim(p_bank_name),
   'account_number_masked',btrim(p_account_number_masked),'qris_storage_path',btrim(p_qris_storage_path)));
 return jsonb_build_object('instructionId',v_id,'tenantId',p_tenant_id,'version',v_version,'idempotentReplay',false);
end $$;
revoke all on function public.pos_set_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_set_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,uuid,text,text) to service_role;

create or replace function public.pos_get_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_account_type text;v_instruction public.reseller_payment_instructions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 select * into v_instruction from public.reseller_payment_instructions
 where tenant_id=p_tenant_id and effective_from<=now() and (effective_until is null or effective_until>now())
 order by version desc limit 1;
 if not found then raise exception using errcode='P0002',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_NOT_CONFIGURED';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'version',v_instruction.version,
  'bankName',v_instruction.bank_name,'accountHolder',v_instruction.account_holder,
  'accountNumberMasked',v_instruction.account_number_masked,'bankAccountSecretId',v_instruction.bank_account_secret_id,
  'qrisStoragePath',v_instruction.qris_storage_path);
end $$;
revoke all on function public.pos_get_reseller_payment_instructions_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.pos_get_reseller_payment_instructions_atomic(uuid,uuid,uuid) to service_role;

create or replace function public.pos_get_reseller_bank_account_number_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid
) returns text
language plpgsql security definer set search_path=''
as $$
declare v_instruction public.reseller_payment_instructions%rowtype;v_account_type text;v_secret text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 select * into v_instruction from public.reseller_payment_instructions
 where tenant_id=p_tenant_id and effective_from<=now() and (effective_until is null or effective_until>now())
 order by version desc limit 1;
 if not found then raise exception using errcode='P0002',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_NOT_CONFIGURED';end if;
 select decrypted_secret into v_secret from vault.decrypted_secrets where id=v_instruction.bank_account_secret_id;
 if v_secret is null or length(v_secret)=0 then raise exception using errcode='P0002',message='POS_BANK_ACCOUNT_SECRET_UNAVAILABLE';end if;
 return v_secret;
end $$;
revoke all on function public.pos_get_reseller_bank_account_number_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.pos_get_reseller_bank_account_number_atomic(uuid,uuid,uuid) to service_role;

```

---

## 20261129153402 — pos_reseller_payment_instruction_vault_publish

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `0394e31d1c8eaaff5eaf7e6c2a249e15`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create or replace function public.pos_publish_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_bank_name text,p_account_holder text,p_account_number text,
 p_qris_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_secret_id uuid;v_masked text;v_existing public.reseller_payment_instructions%rowtype;v_secret_name text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner') then
  raise exception using errcode='42501',message='POS_PLATFORM_OWNER_REQUIRED';
 end if;
 if p_account_number is null or p_account_number !~ '^[0-9]{8,24}$' then
  raise exception using errcode='22023',message='POS_BANK_ACCOUNT_NUMBER_INVALID';
 end if;
 select * into v_existing from public.reseller_payment_instructions
  where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
 if found then return jsonb_build_object('instructionId',v_existing.id,'tenantId',p_tenant_id,'version',v_existing.version,'idempotentReplay',true);end if;
 v_secret_name:='reseller-bank-account-'||p_tenant_id::text||'-'||substr(encode(extensions.digest(p_idempotency_key,'sha256'),'hex'),1,16);
 v_secret_id:=vault.create_secret(p_account_number,v_secret_name,'HQ-managed Reseller bank account number for tenant '||p_tenant_id::text,null);
 v_masked:=repeat('•',greatest(length(p_account_number)-4,0))||right(p_account_number,4);
 return public.pos_set_reseller_payment_instructions_atomic(p_tenant_id,p_actor_user_id,p_bank_name,p_account_holder,
  v_masked,v_secret_id,p_qris_storage_path,p_idempotency_key);
end $$;
revoke all on function public.pos_publish_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_publish_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,text,text) to service_role;

```

---

## 20261129163650 — pos_manual_approval_atomic_tender_finalize

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `4ebb0615f45b29ebf1b8a2d850b2dd06`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Finalize approved Reseller manual payment as one transaction: decision, tender,
-- payment recognition, immutable receipt, Finance journal and audit.
create or replace function public.pos_decide_manual_payment_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_submission_id uuid,p_decision text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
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
 v_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,
  array['tenant_owner','tenant_admin','branch_manager','finance_manager','finance_head']);
 if v_role is null then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_APPROVER_ROLE_REQUIRED';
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
end $$;
revoke all on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

```

---

## 20261129165134 — pos_unified_manual_midtrans_settlement_reconciliation

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `7955faa55ded9fd05a417588e412cfb2`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create or replace function public.pos_reconcile_settlement_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_settlement_id uuid,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
 v_settlement public.payment_settlements%rowtype;
 v_item jsonb; v_sale_id uuid; v_amount bigint; v_actual bigint; v_branch_id uuid;
 v_role text; v_result jsonb; v_variance bigint; v_total bigint:=0;
 v_sale_method text; v_account_type text; v_source_type text; v_clearing_account text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>500 then
  raise exception using errcode='22023',message='POS_SETTLEMENT_ITEMS_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
  where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role not in ('tenant_owner','tenant_admin','finance_manager','finance_head') and not exists(
  select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner'
 ) then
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
  select account_type into v_account_type from public.tenants where id=p_tenant_id;
  if v_account_type is distinct from 'reseller' then
   raise exception using errcode='42501',message='POS_MANUAL_SETTLEMENT_RESELLER_ONLY';
  end if;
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
   where s.id=v_sale_id and b.tenant_id=p_tenant_id and s.payment_status='paid';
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
end $$;
revoke all on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) to service_role;
```

---

## 20261129165214 — pos_settlement_actor_authorization_null_guard

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `5460b7cd3a31aedb7d3234aa945b39be`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
create or replace function public.pos_reconcile_settlement_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_settlement_id uuid,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
 v_settlement public.payment_settlements%rowtype;
 v_item jsonb; v_sale_id uuid; v_amount bigint; v_actual bigint; v_branch_id uuid;
 v_role text; v_result jsonb; v_variance bigint; v_total bigint:=0;
 v_sale_method text; v_account_type text; v_source_type text; v_clearing_account text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>500 then
  raise exception using errcode='22023',message='POS_SETTLEMENT_ITEMS_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
  where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','finance_manager','finance_head') and not exists(
  select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner'
 ) then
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
  select account_type into v_account_type from public.tenants where id=p_tenant_id;
  if v_account_type is distinct from 'reseller' then
   raise exception using errcode='42501',message='POS_MANUAL_SETTLEMENT_RESELLER_ONLY';
  end if;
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
   where s.id=v_sale_id and b.tenant_id=p_tenant_id and s.payment_status='paid';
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
end $$;
revoke all on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) to service_role;
```

---

## 20261129171431 — pos_cash_tender_receipt_finance_finalization

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `a5723b6d31b97849b5e0b8de40306738`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Cash POS sales use the same atomic tender, immutable receipt, Finance and audit finalizer.
CREATE OR REPLACE FUNCTION public.pos_create_order_with_fulfillment_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_shift_id uuid, p_idempotency_key text, p_items jsonb, p_payment_method text, p_discount_idr bigint, p_customer_reference text, p_notes text, p_tenders jsonb, p_fulfillment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_branch public.branches%rowtype;
 v_account_type text;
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
 select t.account_type into v_account_type from public.tenants t where t.id=p_tenant_id;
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
$function$

```

---

## 20261129171529 — kds_ticket_item_tenant_scope

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `cef0ce5f2cafbe4fff1424f2109628e1`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- KDS ticket items carry explicit tenant and branch scope for POS and Order dispatch.
CREATE OR REPLACE FUNCTION public.dlice_dispatch_kitchen_ticket()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare ticket_id uuid; v_tenant_id uuid;
begin
  if tg_table_name = 'pos_sales' then
    if new.payment_status <> 'paid' then return new; end if;
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,pos_sale_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,pos_sale_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.pos_sale_items i where i.sale_id=new.id;
    end if;
    return new;
  end if;

  if new.payment_status = 'paid'
     and (new.operational_status in ('confirmed','preparing')
       or new.fulfillment_status in ('accepted','preparing')) then
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,order_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,order_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.order_items i where i.order_id=new.id;
    end if;
  end if;
  return new;
end;
$function$

```

---

## 20261129172109 — admin_profile_audited_security_definer_owner_guard

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `b03a6db0466a7e71d6530e6132979131`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Allow the service-role-backed Edge Function to invoke the audited profile RPC
-- without granting service_role broad SELECT access to auth.users.
-- The RPC remains service_role-only and requires an active Platform Owner identity.
CREATE OR REPLACE FUNCTION public.dlice_create_admin_profile_audited(p_actor_user_id uuid, p_target_user_id uuid, p_username text, p_display_name text, p_permissions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_next_permissions jsonb;
  v_existing public.admin_profiles%ROWTYPE;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.admin_profiles ap
       JOIN auth.users u ON u.id=ap.user_id
       WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
         AND u.raw_app_meta_data->'platform_owner' = 'true'::jsonb
     )
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_target_user_id)
     OR p_username IS NULL OR length(p_username) < 3 OR length(p_username) > 32
     OR p_username !~ '^[a-z0-9._-]+$'
     OR p_display_name IS NULL OR length(trim(p_display_name)) < 1 OR length(p_display_name) > 120
  THEN
    RAISE EXCEPTION 'invalid_admin_profile_details' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_permissions) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_permissions) > 13
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(p_permissions) AS item(value)
       WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'string'
         OR item.value #>> '{}' NOT IN (
           'orders','catalog','finance','reports','settings','staff','branches',
           'inventory','procurement','pos','audit','hr','production'
         )
     )
  THEN
    RAISE EXCEPTION 'invalid_permissions' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(permission ORDER BY permission),'[]'::jsonb)
    INTO v_next_permissions
  FROM (
    SELECT DISTINCT value AS permission
    FROM jsonb_array_elements_text(p_permissions) AS permissions(value)
  ) normalized;

  SELECT * INTO v_existing
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.username=p_username
       AND v_existing.role='sales_admin'
       AND v_existing.display_name=p_display_name
       AND v_existing.is_active IS TRUE
       AND coalesce(v_existing.permissions,'[]'::jsonb)=v_next_permissions
    THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'user_id',p_target_user_id);
    END IF;
    RAISE EXCEPTION 'admin_profile_conflict' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.admin_profiles
    (user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  VALUES
    (p_target_user_id,p_username,'sales_admin',p_display_name,true,v_next_permissions,now(),now());

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'create_admin_account','admin_profile',p_target_user_id::text,
     jsonb_build_object('before',NULL,'after',jsonb_build_object(
       'username',p_username,'role','sales_admin','display_name',p_display_name,
       'is_active',true,'permissions',v_next_permissions)));

  RETURN jsonb_build_object('ok',true,'changed',true,'user_id',p_target_user_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) TO service_role;
```

---

## 20261129172425 — 20261130102000_pos_cash_tender_receipt_finance_finalization

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `a5723b6d31b97849b5e0b8de40306738`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Cash POS sales use the same atomic tender, immutable receipt, Finance and audit finalizer.
CREATE OR REPLACE FUNCTION public.pos_create_order_with_fulfillment_atomic(p_tenant_id uuid, p_branch_id uuid, p_actor_user_id uuid, p_shift_id uuid, p_idempotency_key text, p_items jsonb, p_payment_method text, p_discount_idr bigint, p_customer_reference text, p_notes text, p_tenders jsonb, p_fulfillment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_branch public.branches%rowtype;
 v_account_type text;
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
 select t.account_type into v_account_type from public.tenants t where t.id=p_tenant_id;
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
$function$

```

---

## 20261129172429 — 20261130102500_kds_ticket_item_tenant_scope

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `cef0ce5f2cafbe4fff1424f2109628e1`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- KDS ticket items carry explicit tenant and branch scope for POS and Order dispatch.
CREATE OR REPLACE FUNCTION public.dlice_dispatch_kitchen_ticket()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare ticket_id uuid; v_tenant_id uuid;
begin
  if tg_table_name = 'pos_sales' then
    if new.payment_status <> 'paid' then return new; end if;
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,pos_sale_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,pos_sale_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.pos_sale_items i where i.sale_id=new.id;
    end if;
    return new;
  end if;

  if new.payment_status = 'paid'
     and (new.operational_status in ('confirmed','preparing')
       or new.fulfillment_status in ('accepted','preparing')) then
    select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
    if v_tenant_id is null then raise exception using errcode='23503',message='KITCHEN_TICKET_TENANT_SCOPE_UNRESOLVED'; end if;
    insert into public.kitchen_tickets(branch_id,order_id)
    values(new.branch_id,new.id)
    on conflict do nothing
    returning id into ticket_id;
    if ticket_id is not null then
      insert into public.kitchen_ticket_items(tenant_id,branch_id,kitchen_ticket_id,order_item_id,product_id,product_name_snapshot,quantity,modifier_snapshot,substitution_snapshot)
      select v_tenant_id,new.branch_id,ticket_id,i.id,i.product_id,i.product_name_snapshot,i.quantity,i.modifier_snapshot,i.substitution_snapshot
      from public.order_items i where i.order_id=new.id;
    end if;
  end if;
  return new;
end;
$function$

```

---

## 20261129172431 — 20261130103000_admin_profile_audited_security_definer_owner_guard

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `b03a6db0466a7e71d6530e6132979131`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Allow the service-role-backed Edge Function to invoke the audited profile RPC
-- without granting service_role broad SELECT access to auth.users.
-- The RPC remains service_role-only and requires an active Platform Owner identity.
CREATE OR REPLACE FUNCTION public.dlice_create_admin_profile_audited(p_actor_user_id uuid, p_target_user_id uuid, p_username text, p_display_name text, p_permissions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_next_permissions jsonb;
  v_existing public.admin_profiles%ROWTYPE;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.admin_profiles ap
       JOIN auth.users u ON u.id=ap.user_id
       WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
         AND u.raw_app_meta_data->'platform_owner' = 'true'::jsonb
     )
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_target_user_id)
     OR p_username IS NULL OR length(p_username) < 3 OR length(p_username) > 32
     OR p_username !~ '^[a-z0-9._-]+$'
     OR p_display_name IS NULL OR length(trim(p_display_name)) < 1 OR length(p_display_name) > 120
  THEN
    RAISE EXCEPTION 'invalid_admin_profile_details' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_permissions) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_permissions) > 13
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(p_permissions) AS item(value)
       WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'string'
         OR item.value #>> '{}' NOT IN (
           'orders','catalog','finance','reports','settings','staff','branches',
           'inventory','procurement','pos','audit','hr','production'
         )
     )
  THEN
    RAISE EXCEPTION 'invalid_permissions' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(permission ORDER BY permission),'[]'::jsonb)
    INTO v_next_permissions
  FROM (
    SELECT DISTINCT value AS permission
    FROM jsonb_array_elements_text(p_permissions) AS permissions(value)
  ) normalized;

  SELECT * INTO v_existing
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.username=p_username
       AND v_existing.role='sales_admin'
       AND v_existing.display_name=p_display_name
       AND v_existing.is_active IS TRUE
       AND coalesce(v_existing.permissions,'[]'::jsonb)=v_next_permissions
    THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'user_id',p_target_user_id);
    END IF;
    RAISE EXCEPTION 'admin_profile_conflict' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.admin_profiles
    (user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  VALUES
    (p_target_user_id,p_username,'sales_admin',p_display_name,true,v_next_permissions,now(),now());

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'create_admin_account','admin_profile',p_target_user_id::text,
     jsonb_build_object('before',NULL,'after',jsonb_build_object(
       'username',p_username,'role','sales_admin','display_name',p_display_name,
       'is_active',true,'permissions',v_next_permissions)));

  RETURN jsonb_build_object('ok',true,'changed',true,'user_id',p_target_user_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb) TO service_role;
```

---

## 20261129172434 — 20261130110000_tenant_invite_auth_lookup_security_definer

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `aa25bb55650a658d3e448a7eaffe3cc1`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Keep Auth user lookups inside tightly scoped service-role RPCs.
-- SECURITY DEFINER avoids granting broad SELECT on auth.users to service_role.
-- Every function already pins an empty search_path and performs explicit actor/tenant authorization.
ALTER FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) SECURITY DEFINER;
ALTER FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) SECURITY DEFINER;
ALTER FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) SECURITY DEFINER;

REVOKE ALL ON FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_accept_tenant_invite_atomic(uuid,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) TO service_role;

```

---

## 20261129191152 — pos_midtrans_snap_v4_redirect_allowlist

- Source: `supabase_migrations.schema_migrations.statements` from staging read-only query
- SQL MD5: `d4a8b55744492400d6e22daba4630855`
- Statements: 1
- Archive status: recovered; not restored to executable migration directory

```sql
-- Midtrans Snap v4 returns /snap/v4/redirection/{token}; the provider
-- adapter validates this allowlisted sandbox URL before persisting the token.
create or replace function public.pos_attach_midtrans_snap_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_intent_id uuid,
 p_snap_token text,p_redirect_url text,p_provider_response_hash text
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_intent public.pos_payment_intents%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';
 end if;
 if p_snap_token is null or length(btrim(p_snap_token)) not between 8 and 500
  or p_redirect_url is null
  or not (
    left(p_redirect_url,length('https://app.sandbox.midtrans.com/snap/v2/vtweb/'))='https://app.sandbox.midtrans.com/snap/v2/vtweb/'
    or left(p_redirect_url,length('https://app.sandbox.midtrans.com/snap/v4/redirection/'))='https://app.sandbox.midtrans.com/snap/v4/redirection/'
  )
  or p_provider_response_hash is null or p_provider_response_hash !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='MIDTRANS_SNAP_RESPONSE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_intent from public.pos_payment_intents
 where id=p_intent_id and tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id
  and provider_id='midtrans' for update;
 if not found or v_intent.status<>'pending' then
  raise exception using errcode='P0002',message='POS_PENDING_MIDTRANS_INTENT_NOT_FOUND';
 end if;
 if v_intent.snap_token is not null then
  return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
   'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',true);
 end if;
 update public.pos_payment_intents set snap_token=btrim(p_snap_token),redirect_url=p_redirect_url,
  provider_response_hash=p_provider_response_hash,snap_created_at=now(),updated_at=now()
 where id=v_intent.id returning * into v_intent;
 return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
  'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',false);
end;
$function$;
revoke all on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) to service_role;

```



## Applied-version bodies that diverge from same-name source files

These three records have filename-equivalent source files, but their stored applied SQL differs from the current source file. The exact applied bodies are preserved here for provenance; they are not executable migrations and must not be bulk-applied.

### Applied 20261129104739 — `20261128102000_executive_approval_center`

- Current source alias: `supabase/migrations/20261128102000_executive_approval_center.sql`
- Applied body MD5 (database statement array): `bd75433760ba1938004e8c4a0b97a0ca`
- Stored statement count: 1
- Potential credential-pattern scan: no obvious credential pattern detected

```sql
-- T02 / D01-F07: unified approval inbox with source-entity transitions.
-- Source migration. Apply only to the staging project after review.
begin;
create table if not exists public.executive_approval_policies(
 tenant_id uuid not null references public.tenants(id) on delete restrict,category text not null check(category in ('procurement','finance','hr','branch_ops')),
 required_roles text[] not null check(cardinality(required_roles)>0),allow_self_approval boolean not null default false,
 expiry_after interval not null default interval '48 hours' check(expiry_after>interval '0 seconds' and expiry_after<=interval '30 days'),
 enabled boolean not null default true,updated_by uuid references auth.users(id),updated_at timestamptz not null default now(),
 primary key(tenant_id,category)
);
create table if not exists public.executive_approval_requests(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 category text not null check(category in ('procurement','finance','hr','branch_ops')),entity_type text not null,
 entity_id uuid not null,branch_id uuid,created_by uuid not null references auth.users(id) on delete restrict,
 amount_idr bigint not null default 0 check(amount_idr>=0),reason text,required_roles text[] not null,
 allow_self_approval boolean not null default false,source_version bigint not null default 1,
 status text not null default 'pending' check(status in ('pending','claimed','approved','rejected','expired')),
 expires_at timestamptz not null,claimed_by uuid references auth.users(id),claimed_at timestamptz,claim_expires_at timestamptz,
 decided_by uuid references auth.users(id),decided_at timestamptz,decision_reason text,version integer not null default 1 check(version>0),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 unique(tenant_id,entity_type,entity_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict
);
create index if not exists executive_approval_inbox_idx on public.executive_approval_requests(tenant_id,status,expires_at,category,branch_id);
create table if not exists public.executive_approval_delegations(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 delegator_user_id uuid not null references auth.users(id) on delete restrict,delegate_user_id uuid not null references auth.users(id) on delete restrict,
 category text not null check(category in ('procurement','finance','hr','branch_ops')),branch_id uuid,
 starts_at timestamptz not null,ends_at timestamptz not null,approved_by uuid references auth.users(id),approved_at timestamptz,
 revoked_at timestamptz,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 check(delegator_user_id<>delegate_user_id),check(ends_at>starts_at)
);
create index if not exists executive_approval_delegation_lookup_idx on public.executive_approval_delegations(tenant_id,delegate_user_id,category,starts_at,ends_at) where revoked_at is null;
create table if not exists public.executive_approval_decisions(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 approval_id uuid not null references public.executive_approval_requests(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,decision text not null check(decision in ('approve','reject')),
 reason text not null,source_version bigint not null,delegated_by uuid references auth.users(id),created_at timestamptz not null default now()
);
create index if not exists executive_approval_decisions_history_idx on public.executive_approval_decisions(tenant_id,approval_id,created_at);

alter table public.executive_approval_policies enable row level security;
alter table public.executive_approval_policies force row level security;
alter table public.executive_approval_requests enable row level security;
alter table public.executive_approval_requests force row level security;
alter table public.executive_approval_delegations enable row level security;
alter table public.executive_approval_delegations force row level security;
alter table public.executive_approval_decisions enable row level security;
alter table public.executive_approval_decisions force row level security;
do $$ declare t text; begin
 foreach t in array array['executive_approval_policies','executive_approval_requests','executive_approval_delegations','executive_approval_decisions'] loop
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update,delete on public.%I to service_role',t);
 end loop;
end $$;

insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
select t.id,p.category,p.roles,false from public.tenants t cross join (values
 ('procurement',array['tenant_owner','branch_manager']::text[]),
 ('finance',array['tenant_owner']::text[]),
 ('hr',array['tenant_owner']::text[]),
 ('branch_ops',array['tenant_owner','branch_manager']::text[])
) p(category,roles)
on conflict(tenant_id,category) do nothing;

create or replace function public.trg_seed_executive_approval_policies()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
 values
 (new.id,'procurement',array['tenant_owner','branch_manager']::text[],false),
 (new.id,'finance',array['tenant_owner']::text[],false),
 (new.id,'hr',array['tenant_owner']::text[],false),
 (new.id,'branch_ops',array['tenant_owner','branch_manager']::text[],false)
 on conflict(tenant_id,category) do nothing;
 return new;
end $$;
drop trigger if exists seed_executive_approval_policies on public.tenants;
create trigger seed_executive_approval_policies after insert on public.tenants
for each row execute function public.trg_seed_executive_approval_policies();

-- Existing tenants predate this trigger; seed their approval policies explicitly.
insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
select t.id,p.category,p.required_roles,false
from public.tenants t
cross join (values
 ('procurement',array['tenant_owner','branch_manager']::text[]),
 ('finance',array['tenant_owner']::text[]),
 ('hr',array['tenant_owner']::text[]),
 ('branch_ops',array['tenant_owner','branch_manager']::text[])
) as p(category,required_roles)
on conflict(tenant_id,category) do nothing;

create or replace function public.enqueue_executive_approval(
 p_tenant_id uuid,p_category text,p_entity_type text,p_entity_id uuid,p_branch_id uuid,p_created_by uuid,p_amount_idr bigint,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $fn$
declare v_policy public.executive_approval_policies%rowtype;v_id uuid;v_source_version bigint;
begin
 select * into v_policy from public.executive_approval_policies where tenant_id=p_tenant_id and category=p_category and enabled;
 if not found then return null;end if;
 if p_entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.purchase_requisitions r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='submitted';
 elsif p_entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.refund_records r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='requested';
 elsif p_entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.hr_payroll_runs r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.branch_ops_compliance_checks r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_source_version is null then raise exception using errcode='40001',message='APPROVAL_SOURCE_NOT_SUBMITTED_OR_SCOPE_MISMATCH';end if;
 insert into public.executive_approval_requests(tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,
  required_roles,allow_self_approval,source_version,expires_at)
 values(p_tenant_id,p_category,p_entity_type,p_entity_id,p_branch_id,p_created_by,greatest(coalesce(p_amount_idr,0),0),
  left(coalesce(p_reason,''),1000),v_policy.required_roles,v_policy.allow_self_approval,v_source_version,now()+v_policy.expiry_after)
 on conflict(tenant_id,entity_type,entity_id) do update set
  status='pending',created_by=excluded.created_by,amount_idr=excluded.amount_idr,reason=excluded.reason,
  required_roles=excluded.required_roles,allow_self_approval=excluded.allow_self_approval,
  expires_at=excluded.expires_at,claimed_by=null,claimed_at=null,claim_expires_at=null,decided_by=null,decided_at=null,
  decision_reason=null,source_version=excluded.source_version,
  version=public.executive_approval_requests.version+1,updated_at=now()
 where public.executive_approval_requests.status in ('rejected','expired')
 returning id into v_id;
 if v_id is null then select id into v_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type=p_entity_type and entity_id=p_entity_id;end if;
 return v_id;
end $fn$;

create or replace function public.trg_enqueue_purchase_requisition_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ declare v_tenant_id uuid;begin
 if new.status='submitted' and (tg_op='INSERT' or old.status is distinct from new.status) then
  select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
  if v_tenant_id is not null then
   perform public.enqueue_executive_approval(v_tenant_id,'procurement','purchase_requisition',new.id,new.branch_id,new.requested_by,new.estimated_total_idr,new.purpose);
  end if;
 end if;return new;end $$;
drop trigger if exists enqueue_purchase_requisition_approval on public.purchase_requisitions;
create trigger enqueue_purchase_requisition_approval after insert or update of status on public.purchase_requisitions
for each row execute function public.trg_enqueue_purchase_requisition_approval();

create or replace function public.trg_enqueue_refund_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ declare v_branch uuid;v_tenant uuid;begin
 if new.status='requested' and (tg_op='INSERT' or old.status is distinct from new.status) then
  v_branch:=new.branch_id;
  if v_branch is null and new.pos_sale_id is not null then select s.branch_id into v_branch from public.pos_sales s where s.id=new.pos_sale_id;end if;
  if v_branch is null and new.order_id is not null then select o.branch_id into v_branch from public.orders o where o.id=new.order_id;end if;
  select b.tenant_id into v_tenant from public.branches b where b.id=v_branch;
  if v_tenant is not null then perform public.enqueue_executive_approval(v_tenant,'finance','refund_record',new.id,v_branch,new.requested_by,new.amount_idr,new.reason);end if;
 end if;return new;end $$;
drop trigger if exists enqueue_refund_approval on public.refund_records;
create trigger enqueue_refund_approval after insert or update of status on public.refund_records
for each row execute function public.trg_enqueue_refund_approval();

create or replace function public.trg_enqueue_payroll_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 if new.status='submitted' and (tg_op='INSERT' or old.status is distinct from new.status) then
  perform public.enqueue_executive_approval(new.tenant_id,'hr','hr_payroll_run',new.id,new.branch_id,new.created_by,
   coalesce(new.net_amount_idr,new.gross_amount_idr),'Payroll approval '||new.period_start::text||' - '||new.period_end::text);
 end if;return new;end $$;
drop trigger if exists enqueue_payroll_approval on public.hr_payroll_runs;
create trigger enqueue_payroll_approval after insert or update of status on public.hr_payroll_runs
for each row execute function public.trg_enqueue_payroll_approval();

create or replace function public.trg_enqueue_branch_compliance_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 if new.status='submitted' and new.result in ('pass','fail','not_applicable') and (tg_op='INSERT' or old.status is distinct from new.status or old.result is distinct from new.result) then
  perform public.enqueue_executive_approval(new.tenant_id,'branch_ops','branch_ops_compliance_check',new.id,new.branch_id,new.created_by,0,new.check_key||': '||new.title);
 end if;return new;end $$;
drop trigger if exists enqueue_branch_compliance_approval on public.branch_ops_compliance_checks;
create trigger enqueue_branch_compliance_approval after insert or update of status on public.branch_ops_compliance_checks
for each row execute function public.trg_enqueue_branch_compliance_approval();

create or replace function public.executive_approval_actor_role(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_id uuid,p_required_roles text[]
) returns text language sql security definer set search_path=''
as $fn$
 select coalesce(
  (select tm.role from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id and tm.status='active'
    and tm.role=any(coalesce(p_required_roles,'{}'::text[])) limit 1),
  (select jp.code from public.branch_assignments ba
   join public.branches b on b.id=ba.branch_id and b.tenant_id=p_tenant_id
   join public.job_positions jp on jp.id=ba.job_position_id
   where p_branch_id is not null and ba.branch_id=p_branch_id and ba.user_id=p_actor_user_id
    and ba.employment_status='active' and ba.starts_on<=current_date
    and (ba.ends_on is null or ba.ends_on>=current_date)
    and jp.code=any(coalesce(p_required_roles,'{}'::text[]))
   order by ba.starts_on desc limit 1)
 );
$fn$;
revoke all on function public.executive_approval_actor_role(uuid,uuid,uuid,text[]) from public,anon,authenticated;
grant execute on function public.executive_approval_actor_role(uuid,uuid,uuid,text[]) to service_role;

create or replace function public.list_pending_approvals(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_categories text[] default null
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_rows jsonb;v_role text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id))
  then raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';end if;
 with expired as (
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
  where tenant_id=p_tenant_id and status in ('pending','claimed') and expires_at<=now()
   and ((branch_id is not null and branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) or (branch_id is null and v_role='tenant_owner'))
  returning id,entity_type,entity_id,branch_id
 )
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 select p_actor_user_id,'executive.approval.expired',e.entity_type,e.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',e.id,'branch_id',e.branch_id)
 from expired e;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'tenant_id',a.tenant_id,'category',a.category,'source_entity',a.entity_type,
  'source_entity_id',a.entity_id,'branch_id',a.branch_id,'created_by',a.created_by,'amount_idr',a.amount_idr,'status',a.status,
  'source_version',a.source_version,'version',a.version,'expires_at',a.expires_at,'claimed_by',a.claimed_by,
  'claim_expires_at',a.claim_expires_at,'required_roles',a.required_roles,'reason',a.reason)
  order by a.expires_at asc,a.amount_idr desc),'[]'::jsonb) into v_rows
 from public.executive_approval_requests a
 where a.tenant_id=p_tenant_id and a.status in ('pending','claimed')
  and ((a.branch_id is not null and a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) or (a.branch_id is null and v_role='tenant_owner'))
  and (p_categories is null or a.category=any(p_categories))
  and (public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null or exists(
   select 1 from public.executive_approval_delegations d
   where d.tenant_id=a.tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
    and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
    and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
    and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  ));
 return jsonb_build_object('approvals',v_rows);
end $$;

create or replace function public.claim_approval(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid,p_expected_version integer
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.executive_approval_requests%rowtype;v_role text;v_effective_role text;v_delegator uuid;v_delegator_role text;v_limit bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])))) or (a.branch_id is null and v_role<>'tenant_owner') then raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning * into a;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version,'source','claim'));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';end if;
 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;
 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id)
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status='claimed' and a.claimed_by<>p_actor_user_id and a.claim_expires_at>now() then raise exception using errcode='55P03',message='APPROVAL_CLAIMED_BY_OTHER';end if;
 update public.executive_approval_requests set status='claimed',claimed_by=p_actor_user_id,claimed_at=now(),
  claim_expires_at=least(expires_at,now()+interval '5 minutes'),version=version+1,updated_at=now()
 where id=a.id returning * into a;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.claimed','executive_approval_request',a.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'source_entity',a.entity_type,'source_entity_id',a.entity_id,
   'version',a.version,'delegated_by',v_delegator,'claim_expires_at',a.claim_expires_at));
 return jsonb_build_object('approval_id',a.id,'claimed_by',a.claimed_by,'claim_expires_at',a.claim_expires_at,'version',a.version,'delegated_by',v_delegator);
end $$;











create or replace function public.list_approval_delegations(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[]
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_rows jsonb;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'delegator_user_id',d.delegator_user_id,'delegate_user_id',d.delegate_user_id,
  'category',d.category,'branch_id',d.branch_id,'starts_at',d.starts_at,'ends_at',d.ends_at,'approved_by',d.approved_by,
  'approved_at',d.approved_at,'revoked_at',d.revoked_at,'created_at',d.created_at) order by d.created_at desc),'[]'::jsonb)
 into v_rows from public.executive_approval_delegations d where d.tenant_id=p_tenant_id
 and (v_role='tenant_owner' or d.delegator_user_id=p_actor_user_id or d.delegate_user_id=p_actor_user_id)
 and (d.branch_id is null and v_role='tenant_owner' or d.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])));
 return jsonb_build_object('delegations',v_rows);
end $$;


create or replace function public.decide_approval(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 a public.executive_approval_requests%rowtype;
 v_role text;v_effective_role text;v_delegator uuid;v_delegator_role text;v_limit bigint;v_updated integer:=0;v_source_version bigint;v_current_source_version bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version is null or p_expected_version<1 then
  raise exception using errcode='22023',message='APPROVAL_DECISION_INPUT_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
 where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x
  where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id)) then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))))
  or (a.branch_id is null and v_role is distinct from 'tenant_owner') then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then
  raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';
 end if;
 if a.entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.purchase_requisitions r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.refund_records r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='requested' for update;
 elsif a.entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.hr_payroll_runs r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.branch_ops_compliance_checks r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 end if;
 if v_current_source_version is null or v_current_source_version<>a.source_version then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_VERSION_MISMATCH';
 end if;
 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator
  from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now()>=d.starts_at and now()<d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;
 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id) and tm.status='active'
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status<>'claimed' or a.claimed_by is distinct from p_actor_user_id
   or a.claim_expires_at is null or a.claim_expires_at<=now() then
  raise exception using errcode='42501',message='APPROVAL_CLAIM_REQUIRED';
 end if;
 if a.entity_type='purchase_requisition' then
  -- Reuse the authoritative Procurement transition so its state machine and
  -- domain audit remain intact; the approval request and source change share
  -- this transaction.
  perform public.erp_transition_purchase_requisition(
   a.entity_id,case when p_decision='approve' then 'approved' else 'rejected' end,p_actor_user_id,null
  );
  v_updated:=1;
 elsif a.entity_type='refund_record' then
  update public.refund_records set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   reviewed_by=p_actor_user_id,reviewed_at=now()
  where id=a.entity_id and status='requested';
  get diagnostics v_updated=row_count;
 elsif a.entity_type='hr_payroll_run' then
  if p_decision='approve' then
   -- The existing payroll RPC independently checks creator/generated/submitted actors.
   perform public.hr_approve_payroll_run(a.entity_id,p_actor_user_id);
   v_updated:=1;
  else
   update public.hr_payroll_runs set status='cancelled',updated_at=now()
   where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
   get diagnostics v_updated=row_count;
  end if;
 elsif a.entity_type='branch_ops_compliance_check' then
  update public.branch_ops_compliance_checks set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else approved_by end,
   approved_at=case when p_decision='approve' then now() else approved_at end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_updated<>1 then raise exception using errcode='40001',message='APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED';end if;
 v_source_version:=a.source_version+1;
 update public.executive_approval_requests set status=case when p_decision='approve' then 'approved' else 'rejected' end,
  decided_by=p_actor_user_id,decided_at=now(),decision_reason=left(p_reason,1000),source_version=v_source_version,
  version=version+1,updated_at=now() where id=a.id returning version into a.version;
 insert into public.executive_approval_decisions(tenant_id,approval_id,actor_user_id,decision,reason,source_version,delegated_by)
 values(p_tenant_id,a.id,p_actor_user_id,p_decision,left(p_reason,1000),v_source_version,v_delegator);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.'||p_decision,a.entity_type,a.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'source_version',v_source_version,'delegated_by',v_delegator,'reason',left(p_reason,1000)));
 return jsonb_build_object('approval_id',a.id,'decision',p_decision,'source_version',v_source_version,'version',a.version);
end $$;

create or replace function public.list_approval_decision_history(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.executive_approval_requests%rowtype;v_role text;v_rows jsonb;v_effective_role text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id;
 if v_role is null or not found then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 if a.branch_id is null then
  if v_role is distinct from 'tenant_owner' then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 else
  if not a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])) then
   raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';
  end if;
  v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
  if v_effective_role is null and not exists(
   select 1 from public.executive_approval_delegations d
   where d.tenant_id=a.tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
    and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
    and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
    and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  ) then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'decision',d.decision,'reason',d.reason,'actor_user_id',d.actor_user_id,
  'source_version',d.source_version,'delegated_by',d.delegated_by,'created_at',d.created_at) order by d.created_at),'[]'::jsonb)
 into v_rows from public.executive_approval_decisions d where d.tenant_id=p_tenant_id and d.approval_id=p_approval_id;
 return v_rows;
end $$;

create or replace function public.create_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_delegate_user_id uuid,p_category text,p_branch_id uuid,p_starts_at timestamptz,p_ends_at timestamptz
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_id uuid;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 if p_category not in ('procurement','finance','hr','branch_ops') or p_ends_at<=p_starts_at or p_ends_at<=now() or p_ends_at-p_starts_at>interval '30 days' then
  raise exception using errcode='22023',message='APPROVAL_DELEGATION_INPUT_INVALID';end if;
 select public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,p.required_roles)
 into v_role from public.executive_approval_policies p
 where p.tenant_id=p_tenant_id and p.category=p_category and p.enabled;
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_DELEGATOR_ROLE_DENIED';end if;
 if p_branch_id is not null and not (p_branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) then raise exception using errcode='42501',message='APPROVAL_DELEGATION_BRANCH_DENIED';end if;
 if not exists(select 1 from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_delegate_user_id and status='active') then raise exception using errcode='42501',message='APPROVAL_DELEGATE_NOT_MEMBER';end if;
 insert into public.executive_approval_delegations(tenant_id,delegator_user_id,delegate_user_id,category,branch_id,starts_at,ends_at)
 values(p_tenant_id,p_actor_user_id,p_delegate_user_id,p_category,p_branch_id,p_starts_at,p_ends_at) returning id into v_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.created','executive_approval_delegations',v_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'delegate_user_id',p_delegate_user_id,'category',p_category,'branch_id',p_branch_id,'starts_at',p_starts_at,'ends_at',p_ends_at));
 return jsonb_build_object('delegation_id',v_id,'status','awaiting_owner_approval');
end $$;

create or replace function public.approve_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_delegation_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_row public.executive_approval_delegations%rowtype;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is distinct from 'tenant_owner' then raise exception using errcode='42501',message='APPROVAL_DELEGATION_OWNER_REQUIRED';end if;
 select * into v_row from public.executive_approval_delegations where id=p_delegation_id and tenant_id=p_tenant_id for update;
 if not found or v_row.revoked_at is not null or v_row.ends_at<=now() then raise exception using errcode='P0002',message='APPROVAL_DELEGATION_NOT_ACTIVE';end if;
 if v_row.delegator_user_id=p_actor_user_id then raise exception using errcode='42501',message='APPROVAL_DELEGATION_SELF_APPROVAL_DENIED';end if;
 if v_row.branch_id is not null and not (v_row.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) then raise exception using errcode='42501',message='APPROVAL_DELEGATION_BRANCH_DENIED';end if;
 update public.executive_approval_delegations set approved_by=p_actor_user_id,approved_at=now() where id=p_delegation_id returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.approved','executive_approval_delegations',v_row.id::text,jsonb_build_object('tenant_id',p_tenant_id,'delegator_user_id',v_row.delegator_user_id,'delegate_user_id',v_row.delegate_user_id));
 return jsonb_build_object('delegation_id',v_row.id,'status','approved');
end $$;

create or replace function public.revoke_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_delegation_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_row public.executive_approval_delegations%rowtype;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 select * into v_row from public.executive_approval_delegations where id=p_delegation_id and tenant_id=p_tenant_id for update;
 if not found or (v_row.delegator_user_id<>p_actor_user_id and v_role is distinct from 'tenant_owner') then raise exception using errcode='42501',message='APPROVAL_DELEGATION_REVOKE_DENIED';end if;
 update public.executive_approval_delegations set revoked_at=now() where id=p_delegation_id and revoked_at is null;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.revoked','executive_approval_delegations',v_row.id::text,jsonb_build_object('tenant_id',p_tenant_id));
 return jsonb_build_object('delegation_id',v_row.id,'status','revoked');
end $$;


revoke all on function public.trg_seed_executive_approval_policies() from public,anon,authenticated;
revoke all on function public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text) from public,anon,authenticated;
revoke all on function public.trg_enqueue_purchase_requisition_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_refund_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_payroll_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_branch_compliance_approval() from public,anon,authenticated;
revoke all on function public.list_pending_approvals(uuid,uuid,uuid[],text[]) from public,anon,authenticated;
revoke all on function public.claim_approval(uuid,uuid,uuid[],uuid,integer) from public,anon,authenticated;
revoke all on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) from public,anon,authenticated;
revoke all on function public.list_approval_decision_history(uuid,uuid,uuid[],uuid) from public,anon,authenticated;
revoke all on function public.list_approval_delegations(uuid,uuid,uuid[]) from public,anon,authenticated;
revoke all on function public.create_approval_delegation(uuid,uuid,uuid[],uuid,text,uuid,timestamptz,timestamptz) from public,anon,authenticated;
revoke all on function public.approve_approval_delegation(uuid,uuid,uuid[],uuid) from public,anon,authenticated;
revoke all on function public.revoke_approval_delegation(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.list_pending_approvals(uuid,uuid,uuid[],text[]) to service_role;
grant execute on function public.claim_approval(uuid,uuid,uuid[],uuid,integer) to service_role;
grant execute on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) to service_role;
grant execute on function public.list_approval_decision_history(uuid,uuid,uuid[],uuid) to service_role;
grant execute on function public.list_approval_delegations(uuid,uuid,uuid[]) to service_role;
grant execute on function public.create_approval_delegation(uuid,uuid,uuid[],uuid,text,uuid,timestamptz,timestamptz) to service_role;
grant execute on function public.approve_approval_delegation(uuid,uuid,uuid[],uuid) to service_role;
grant execute on function public.revoke_approval_delegation(uuid,uuid,uuid) to service_role;
commit;

```

### Applied 20261129104911 — `20261128103500_order_state_transition_atomic`

- Current source alias: `supabase/migrations/20261128103500_order_state_transition_atomic.sql`
- Applied body MD5 (database statement array): `107c20754723c59cb69a96de3bee9ca7`
- Stored statement count: 1
- Potential credential-pattern scan: no obvious credential pattern detected

```sql
-- T09 / D02-F13: keep order, payment and fulfillment state machines independent and atomic.
begin;

alter table public.orders
 add column if not exists state_version integer not null default 1;

alter table public.orders drop constraint if exists orders_payment_status_check;
alter table public.orders add constraint orders_payment_status_check
 check(payment_status in ('unpaid','pending_verification','paid','rejected','partially_refunded','refunded'));

create table if not exists public.order_state_transition_events(
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,
 order_id uuid not null references public.orders(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 domain text not null check(domain in ('order','payment','fulfillment')),
 previous_status text not null,
 next_status text not null,
 expected_version integer not null check(expected_version>0),
 version integer not null check(version>expected_version),
 idempotency_key text not null check(length(idempotency_key) between 8 and 120),
 payload_fingerprint text not null,
 reason text,
 evidence jsonb not null default '{}'::jsonb,
 result jsonb not null,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,actor_user_id,idempotency_key)
);
create index if not exists order_state_transition_history_idx
 on public.order_state_transition_events(tenant_id,order_id,created_at desc);

alter table public.order_state_transition_events enable row level security;
alter table public.order_state_transition_events force row level security;
drop policy if exists service_role_only on public.order_state_transition_events;
create policy service_role_only on public.order_state_transition_events
 for all to service_role using(true) with check(true);
revoke all on public.order_state_transition_events from public,anon,authenticated;
grant select,insert on public.order_state_transition_events to service_role;

create or replace function public.pos_transition_order_state_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid,p_domain text,p_next_status text,
 p_expected_version integer,p_idempotency_key text,p_payment_evidence_type text default null,
 p_handover_acknowledgement text default null,p_reason text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $fn$
declare
 v_order public.orders%rowtype;
 v_payment public.payment_records%rowtype;
 v_current_status text;
 v_fingerprint text;
 v_existing public.order_state_transition_events%rowtype;
 v_event_id uuid:=gen_random_uuid();
 v_version integer;
 v_refund_total bigint;v_paid_total bigint;
 v_history_type text;
 v_reason text:=left(coalesce(p_reason,''),500);
 v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='ORDER_STATE_SERVICE_ROLE_REQUIRED';
 end if;
 if p_domain not in ('order','payment','fulfillment') or p_expected_version is null or p_expected_version<1
   or p_idempotency_key is null or length(trim(p_idempotency_key))<8 or length(p_idempotency_key)>120 then
  raise exception using errcode='22023',message='ORDER_STATE_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='ORDER_STATE_BRANCH_SCOPE_DENIED';
 end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('order_id',p_order_id,'branch_id',p_branch_id,
  'domain',p_domain,'next_status',p_next_status,'expected_version',p_expected_version,
  'payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement,
  'reason',v_reason)::text,'sha256'),'hex');
 select * into v_existing from public.order_state_transition_events
 where tenant_id=p_tenant_id and actor_user_id=p_actor_user_id and idempotency_key=p_idempotency_key
 for update;
 if found then
  if v_existing.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='ORDER_STATE_IDEMPOTENCY_PAYLOAD_MISMATCH';
  end if;
  return v_existing.result||jsonb_build_object('idempotent_replay',true);
 end if;
 select o.* into v_order from public.orders o
 join public.branches b on b.id=o.branch_id and b.tenant_id=p_tenant_id
 where o.id=p_order_id and o.branch_id=p_branch_id
 for update of o;
 if not found then raise exception using errcode='P0002',message='ORDER_STATE_ORDER_NOT_FOUND';end if;
 if v_order.state_version<>p_expected_version then
  raise exception using errcode='40001',message='ORDER_STATE_STALE_VERSION';
 end if;
 v_version:=v_order.state_version+1;
 v_history_type:=case p_domain when 'order' then 'operational' else p_domain end;

 if p_domain='order' then
  v_current_status:=v_order.operational_status;
  if not (
   (v_current_status='received' and p_next_status in ('confirmed','cancelled')) or
   (v_current_status='confirmed' and p_next_status in ('preparing','cancelled')) or
   (v_current_status='preparing' and p_next_status in ('ready_for_pickup','waiting_for_courier','in_delivery','cancelled')) or
   (v_current_status='ready_for_pickup' and p_next_status in ('completed','cancelled')) or
   (v_current_status='waiting_for_courier' and p_next_status in ('in_delivery','delivery_issue','cancelled')) or
   (v_current_status='in_delivery' and p_next_status in ('completed','delivery_issue')) or
   (v_current_status='delivery_issue' and p_next_status in ('in_delivery','cancelled'))
  ) then raise exception using errcode='55000',message='ORDER_STATE_TRANSITION_INVALID';end if;
  if p_next_status in ('preparing','ready_for_pickup','waiting_for_courier','in_delivery','completed')
    and v_order.payment_status<>'paid' then
   raise exception using errcode='55000',message='ORDER_PAYMENT_NOT_SETTLED';
  end if;
  if p_next_status in ('cancelled','delivery_issue') and length(btrim(v_reason))<4 then
   raise exception using errcode='22023',message='ORDER_STATE_REASON_REQUIRED';
  end if;
  if v_order.payment_status='paid' and p_next_status<>v_current_status and not exists(
   select 1 from public.notification_log n where n.order_id=p_order_id
    and n.notification_type='payment_verified_whatsapp' and n.status='sent'
  ) then raise exception using errcode='55000',message='ORDER_PAYMENT_NOTIFICATION_NOT_SENT';end if;
  update public.orders set operational_status=p_next_status,state_version=v_version,updated_at=now()
  where id=p_order_id and state_version=p_expected_version;

 elsif p_domain='payment' then
  v_current_status:=v_order.payment_status;
  if not (
   (v_current_status='unpaid' and p_next_status in ('pending_verification','paid','rejected')) or
   (v_current_status='pending_verification' and p_next_status in ('paid','rejected')) or
   (v_current_status='paid' and p_next_status in ('partially_refunded','refunded')) or
   (v_current_status='partially_refunded' and p_next_status='refunded')
  ) then raise exception using errcode='55000',message='ORDER_PAYMENT_TRANSITION_INVALID';end if;
  if p_next_status in ('pending_verification','paid','rejected') then
   select * into v_payment from public.payment_records where order_id=p_order_id
   order by created_at desc,id desc limit 1 for update;
   if not found then raise exception using errcode='55000',message='ORDER_PAYMENT_RECORD_REQUIRED';end if;
   if p_next_status='pending_verification' then
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_PROOF_PENDING_REQUIRED';end if;
    update public.orders set payment_status='pending_verification',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
   elsif p_next_status='paid' then
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_VERIFICATION_REQUIRED';end if;
    if p_payment_evidence_type='cash_tender' then
     if v_payment.method<>'cash' then raise exception using errcode='42501',message='ORDER_CASH_TENDER_EVIDENCE_MISMATCH';end if;
    elsif p_payment_evidence_type='verified_provider_event' then
     if v_payment.method='cash' or nullif(v_payment.proof_storage_path,'') is null then
      raise exception using errcode='42501',message='ORDER_PROVIDER_PROOF_REQUIRED';
     end if;
    else raise exception using errcode='42501',message='ORDER_PAYMENT_PROOF_REQUIRED';end if;
    update public.payment_records set status='paid',verified_by=p_actor_user_id,verified_at=now()
     where id=v_payment.id and status='pending_verification';
    update public.orders set payment_status='paid',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
    update public.order_reservations set status='consumed'
     where order_id=p_order_id and status in ('held_for_verification','active');
   else
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_VERIFICATION_REQUIRED';end if;
    update public.payment_records set status='rejected',verified_by=p_actor_user_id,verified_at=now(),
     admin_note=nullif(v_reason,'') where id=v_payment.id and status='pending_verification';
    update public.orders set payment_status='rejected',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
    update public.order_reservations set status='released',released_at=now()
     where order_id=p_order_id and status in ('held_for_verification','active');
   end if;
  else
   select coalesce(sum(p.amount_idr),0)::bigint into v_paid_total
   from public.payment_records p where p.order_id=p_order_id and p.status in ('paid','refunded');
   select coalesce(sum(r.amount_idr),0)::bigint into v_refund_total
   from public.refund_records r where r.order_id=p_order_id and r.status='processed';
   if v_paid_total<=0 then
    raise exception using errcode='55000',message='ORDER_PAID_PAYMENT_TOTAL_REQUIRED';
   elsif p_next_status='partially_refunded' and (v_refund_total<=0 or v_refund_total>=v_paid_total) then
    raise exception using errcode='23514',message='ORDER_PARTIAL_REFUND_TOTAL_INVALID';
   elsif p_next_status='refunded' and v_refund_total<v_paid_total then
    raise exception using errcode='23514',message='ORDER_FULL_REFUND_TOTAL_REQUIRED';
   end if;
   update public.orders set payment_status=p_next_status,state_version=v_version,updated_at=now()
    where id=p_order_id and state_version=p_expected_version;
  end if;

 else
  v_current_status:=v_order.fulfillment_status;
  if not (
   (v_current_status='unassigned' and p_next_status in ('queued','cancelled')) or
   (v_current_status='queued' and p_next_status in ('accepted','cancelled')) or
   (v_current_status='accepted' and p_next_status in ('preparing','failed','cancelled')) or
   (v_current_status='preparing' and p_next_status in ('ready','failed','cancelled')) or
   (v_current_status='ready' and p_next_status in ('dispatched','fulfilled','cancelled')) or
   (v_current_status='dispatched' and p_next_status in ('fulfilled','failed')) or
   (v_current_status='failed' and p_next_status in ('queued','cancelled'))
  ) then raise exception using errcode='55000',message='ORDER_FULFILLMENT_TRANSITION_INVALID';end if;
  if p_next_status in ('dispatched','fulfilled') and v_order.payment_status not in ('paid','partially_refunded') then
   raise exception using errcode='55000',message='ORDER_PAYMENT_NOT_SETTLED';
  end if;
  if p_next_status='dispatched' and length(btrim(coalesce(p_handover_acknowledgement,'')))<4 then
   raise exception using errcode='22023',message='ORDER_HANDOVER_ACK_REQUIRED';
  end if;
  update public.orders set fulfillment_status=p_next_status,fulfillment_notes=coalesce(nullif(v_reason,''),fulfillment_notes),
   fulfilled_at=case when p_next_status='fulfilled' then now() else fulfilled_at end,
   state_version=v_version,updated_at=now()
  where id=p_order_id and state_version=p_expected_version;
 end if;

 insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
 values(p_order_id,v_history_type,v_current_status,p_next_status,p_actor_user_id,
  coalesce(nullif(v_reason,''),nullif(p_handover_acknowledgement,''),'Atomic state transition'));
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'order.state.'||p_domain||'.'||p_next_status,'order',p_order_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'previous_status',v_current_status,
   'next_status',p_next_status,'expected_version',p_expected_version,'version',v_version,
   'payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement));
 v_result:=jsonb_build_object('orderId',p_order_id,'tenantId',p_tenant_id,'branchId',p_branch_id,
  'domain',p_domain,'status',p_next_status,'version',v_version,'transitionEventId',v_event_id);
 insert into public.order_state_transition_events(id,tenant_id,branch_id,order_id,actor_user_id,domain,previous_status,next_status,
  expected_version,version,idempotency_key,payload_fingerprint,reason,evidence,result)
 values(v_event_id,p_tenant_id,p_branch_id,p_order_id,p_actor_user_id,p_domain,v_current_status,p_next_status,
  p_expected_version,v_version,p_idempotency_key,v_fingerprint,nullif(v_reason,''),
  jsonb_build_object('payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement),v_result);
 return v_result||jsonb_build_object('idempotent_replay',false);
end;
$fn$;

revoke all on function public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)
 from public,anon,authenticated;
grant execute on function public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)
 to service_role;

commit;

```

### Applied 20261129104916 — `20261129050000_menu_recipe_workflows`

- Current source alias: `supabase/migrations/20261129050000_menu_recipe_workflows.sql`
- Applied body MD5 (database statement array): `affeb3d7ca446d8762f6574d0013589c`
- Stored statement count: 1
- Potential credential-pattern scan: no obvious credential pattern detected

```sql
-- Official Menu/Recipe tenant workflow migration; depends on tenant foundation.
-- D05-F01/F02/F03/F04/F06/F09/F10: tenant catalog, branch availability, pricing, BOM and recipe rollout.
-- Product master is currently global; tenant_product_catalog is required before tenant-specific rollout.
begin;

-- The legacy product master is global. Tenant membership is established only by an explicit
-- tenant-owner-approved mapping; transaction history is never used as an implicit catalog claim.
create table if not exists public.tenant_product_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,
 catalog_version integer not null default 1 check(catalog_version>0),
 is_active boolean not null default false,
 mapping_status text not null default 'pending_approval' check(mapping_status in ('pending_approval','approved','rejected')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 primary key(tenant_id,product_id),
 unique(tenant_id,product_id,catalog_version)
);
create table if not exists public.tenant_product_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 product_id uuid not null,
 catalog_version integer not null check(catalog_version>0),
 event_type text not null check(event_type in ('source_discovered','mapped','approved','republished')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists tenant_product_catalog_mapping_events_history_idx
 on public.tenant_product_catalog_mapping_events(tenant_id,product_id,created_at desc);

-- Safe source discovery only: a branch capacity row proves a branch/tenant association,
-- but it does not grant catalog publication. Keep the discovered mapping pending owner approval.
with discovered as (
 insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,
  mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,c.product_id,1,false,'pending_approval','existing_branch_product_capacity',
  'branch_product_capacity:'||c.branch_id::text||':'||c.service_date::text
 from public.branch_product_capacity c
 join public.branches b on b.id=c.branch_id
 on conflict(tenant_id,product_id) do nothing
 returning tenant_id,product_id,catalog_version,mapping_source,mapping_evidence_reference
)
insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
 mapping_source,evidence_reference,actor_user_id)
select tenant_id,product_id,catalog_version,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.tenant_product_categories (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 category_code text not null,name text not null,parent_id uuid,
 sort_order integer not null default 0,is_active boolean not null default true,
 unique(tenant_id,category_code),unique(tenant_id,id),
 foreign key(tenant_id,parent_id) references public.tenant_product_categories(tenant_id,id) on delete restrict
);
create table if not exists public.tenant_product_modifier_options (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,modifier_group text not null,modifier_code text not null,
 name text not null,price_delta_idr bigint not null default 0 check(price_delta_idr>=0),is_required boolean not null default false,
 is_active boolean not null default true,unique(tenant_id,product_id,modifier_group,modifier_code),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create table if not exists public.branch_product_availability (
 tenant_id uuid not null references public.tenants(id) on delete restrict,branch_id uuid not null,product_id uuid not null,
 is_available boolean not null default true,starts_at timestamptz,ends_at timestamptz,reason text not null,
 version integer not null default 1 check(version>0),updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now(),primary key(tenant_id,branch_id,product_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check(ends_at is null or starts_at is null or ends_at>starts_at)
);
create table if not exists public.tenant_regions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 region_code text not null,name text not null,is_active boolean not null default true,unique(tenant_id,region_code)
);
alter table public.branches add column if not exists region_id uuid;
create unique index if not exists tenant_regions_tenant_id_id_uidx on public.tenant_regions(tenant_id,id);
do $region_fk$ begin
 if not exists(select 1 from pg_constraint where conname='branches_tenant_region_scope_fk' and conrelid='public.branches'::regclass) then
  alter table public.branches add constraint branches_tenant_region_scope_fk
   foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict;
 end if;
end $region_fk$;
create table if not exists public.pricing_policies (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,
 product_id uuid not null references public.products(id) on delete restrict,price_idr bigint not null check(price_idr>=0),
 effective_from timestamptz not null,effective_to timestamptz,approval_id uuid,
 version integer not null default 1 check(version>0),created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),check(effective_to is null or effective_to>effective_from),
 check((scope='central' and branch_id is null and region_id is null) or
  (scope='regional' and branch_id is null and region_id is not null) or
  (scope='branch' and branch_id is not null and region_id is null)),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists pricing_policy_resolution_idx on public.pricing_policies(tenant_id,product_id,effective_from desc);
-- Legacy recipes/products are global. Tenant ownership is established through the tenant catalog association,
-- while this composite FK proves the scoped recipe belongs to exactly that catalog product.
create unique index if not exists recipes_id_product_id_scope_uidx on public.recipes(id,product_id);
create table if not exists public.tenant_recipe_scopes (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 recipe_id uuid not null,product_id uuid not null,
 is_active boolean not null default true,
 approved_by uuid not null references auth.users(id) on delete restrict,
 approved_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id),
 foreign key(recipe_id,product_id) references public.recipes(id,product_id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
-- Legacy inventory_items are global; tenant ownership is derived only from existing branch stock
-- relations or an explicit owner-approved mapping. Branch balances remain branch-scoped.
create table if not exists public.tenant_inventory_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
 is_active boolean not null default true,
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 primary key(tenant_id,inventory_item_id)
);
create table if not exists public.tenant_inventory_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 inventory_item_id uuid not null,
 event_type text not null check(event_type in ('source_discovered','mapped','disabled','enabled')),
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);
create index if not exists tenant_inventory_catalog_mapping_events_history_idx
 on public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,created_at desc);

-- Existing branch_inventory rows are an authoritative branch-to-tenant inventory relationship.
-- Backfill only those observed relations; never assign all global inventory items to every tenant.
with discovered as (
 insert into public.tenant_inventory_catalog(tenant_id,inventory_item_id,is_active,mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,bi.inventory_item_id,true,'existing_branch_inventory','branch_inventory:'||bi.branch_id::text
 from public.branch_inventory bi join public.branches b on b.id=bi.branch_id
 on conflict(tenant_id,inventory_item_id) do nothing
 returning tenant_id,inventory_item_id,mapping_source,mapping_evidence_reference
)
insert into public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,event_type,mapping_source,evidence_reference,actor_user_id)
select tenant_id,inventory_item_id,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.recipe_bom_versions (
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null check(version>0),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 effective_from date,
 effective_to date,
 payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 created_by uuid not null references auth.users(id) on delete restrict,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id,version),
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(effective_to is null or effective_from is null or effective_to>=effective_from),
 check((status='active' and approved_by is not null and approved_at is not null and effective_from is not null)
    or status<>'active')
);
create unique index if not exists recipe_bom_one_active_version_uidx
 on public.recipe_bom_versions(tenant_id,recipe_id) where status='active';
create table if not exists public.recipe_bom_lines (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null,
 inventory_item_id uuid,
 child_recipe_id uuid,
 quantity numeric(14,4) not null check(quantity>0),
 unit text not null check(length(btrim(unit)) between 1 and 32),
 position integer not null default 0,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,recipe_id,version) references public.recipe_bom_versions(tenant_id,recipe_id,version) on delete restrict,
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
 foreign key(tenant_id,child_recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(num_nonnulls(inventory_item_id,child_recipe_id)=1),
 check(child_recipe_id is null or child_recipe_id<>recipe_id)
);
create unique index if not exists recipe_bom_inventory_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id) where inventory_item_id is not null;
create unique index if not exists recipe_bom_child_recipe_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,child_recipe_id) where child_recipe_id is not null;
create index if not exists recipe_bom_lines_version_position_idx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,position,id);

create table if not exists public.recipe_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,recipe_id uuid not null,
 created_by uuid not null references auth.users(id) on delete restrict,change_set jsonb not null check(jsonb_typeof(change_set)='object'),
 costing_snapshot jsonb,status text not null default 'draft' check(status in ('draft','pending_approval','approved','rejected','rolling_out','completed','failed')),
 version integer not null default 1,idempotency_key text not null,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
alter table public.recipe_change_requests add column if not exists reason text;
alter table public.recipe_change_requests add column if not exists effective_from date;
alter table public.recipe_change_requests add column if not exists proposed_bom_version integer;
alter table public.recipe_change_requests add column if not exists approved_by uuid references auth.users(id) on delete restrict;
alter table public.recipe_change_requests add column if not exists approved_at timestamptz;
alter table public.recipe_change_requests add column if not exists decision_reason text;
create table if not exists public.recipe_change_rollout_branches (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 request_id uuid not null,branch_id uuid not null,
 status text not null default 'pending' check(status in ('pending','published','acknowledged','failed')),
 error text,updated_at timestamptz not null default now(),foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,request_id) references public.recipe_change_requests(tenant_id,id) on delete cascade,
 unique(request_id,branch_id)
);



create table if not exists public.pricing_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,product_id uuid not null,
 price_idr bigint not null check(price_idr>=0),effective_from date not null,
 reason text not null check(length(btrim(reason)) between 8 and 1000),
 status text not null default 'pending_approval' check(status in ('pending_approval','approved','rejected','cancelled')),
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 requested_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check((scope='central' and branch_id is null and region_id is null) or
 (scope='regional' and branch_id is null and region_id is not null) or
 (scope='branch' and branch_id is not null and region_id is null)),
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
create table if not exists public.menu_stock_availability_quotes (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 result jsonb not null,created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,idempotency_key)
);
do $extra_rls$ declare t text; begin
 foreach t in array array['pricing_change_requests','menu_stock_availability_quotes'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.menu_stock_availability_quotes from service_role;
 grant select,insert on public.menu_stock_availability_quotes to service_role;
end $extra_rls$;

create or replace function public.map_tenant_inventory_item(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_inventory_item_id uuid,p_evidence_reference text
) returns jsonb language plpgsql security invoker set search_path=''
as $map_tenant_inventory_item$
declare v_existing public.tenant_inventory_catalog%rowtype;v_event_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_SERVICE_ROLE_REQUIRED';
 end if;
 if not exists(select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id) then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_BRANCH_SCOPE_DENIED';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id and tm.tenant_id=p_tenant_id
   and tm.status='active' and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_OWNER_REQUIRED';
 end if;
 if p_inventory_item_id is null or length(btrim(coalesce(p_evidence_reference,''))) not between 1 and 240
  or not exists(select 1 from public.inventory_items ii where ii.id=p_inventory_item_id) then
  raise exception using errcode='22023',message='TENANT_INVENTORY_MAP_INPUT_INVALID';
 end if;
 select * into v_existing from public.tenant_inventory_catalog
 where tenant_id=p_tenant_id and inventory_item_id=p_inventory_item_id for update;
 if found and v_existing.is_active and v_existing.mapping_source='owner_approved_explicit'
  and v_existing.mapping_evidence_reference=p_evidence_reference then
  return jsonb_build_object('tenantId',p_tenant_id,'inventoryItemId',p_inventory_item_id,
   'mappingSource','owner_approved_explicit','replayed',true);
 end if;
 v_event_type:=case when not found then 'mapped' when not v_existing.is_active then 'enabled' else 'mapped' end;
 insert into public.tenant_inventory_catalog(tenant_id,inventory_item_id,is_active,mapping_source,
  mapping_evidence_reference,mapped_by,mapped_at)
 values(p_tenant_id,p_inventory_item_id,true,'owner_approved_explicit',left(btrim(p_evidence_reference),240),p_actor_user_id,now())
 on conflict(tenant_id,inventory_item_id) do update set is_active=true,mapping_source='owner_approved_explicit',
  mapping_evidence_reference=excluded.mapping_evidence_reference,mapped_by=excluded.mapped_by,mapped_at=now();
 insert into public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,event_type,
  mapping_source,evidence_reference,actor_user_id)
 values(p_tenant_id,p_inventory_item_id,v_event_type,'owner_approved_explicit',
  left(btrim(p_evidence_reference),240),p_actor_user_id);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_inventory_item_mapped','tenant_inventory_catalog',p_inventory_item_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'mapping_source','owner_approved_explicit',
   'evidence_reference',left(btrim(p_evidence_reference),240)));
 return jsonb_build_object('tenantId',p_tenant_id,'inventoryItemId',p_inventory_item_id,
  'mappingSource','owner_approved_explicit','replayed',false);
end;
$map_tenant_inventory_item$;
revoke all on function public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text) to service_role;

create or replace function public.map_tenant_recipe_scope(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_product_id uuid,p_evidence_reference text
) returns jsonb language plpgsql security invoker set search_path=''
as $map_tenant_recipe_scope$
declare v_existing public.tenant_recipe_scopes%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_SERVICE_ROLE_REQUIRED';
 end if;
 if not exists(select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id) then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_BRANCH_DENIED';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id and tm.tenant_id=p_tenant_id
   and tm.status='active' and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_OWNER_REQUIRED';
 end if;
 if p_recipe_id is null or p_product_id is null or length(btrim(coalesce(p_evidence_reference,''))) not between 1 and 240
  or not exists(select 1 from public.tenant_product_catalog tpc where tpc.tenant_id=p_tenant_id
   and tpc.product_id=p_product_id and tpc.is_active and tpc.mapping_status='approved')
  or not exists(select 1 from public.recipes r where r.id=p_recipe_id and r.product_id=p_product_id and r.status='active') then
  raise exception using errcode='22023',message='TENANT_RECIPE_SCOPE_INPUT_INVALID';
 end if;
 select * into v_existing from public.tenant_recipe_scopes
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id for update;
 if found then
  if v_existing.product_id<>p_product_id then
   raise exception using errcode='23505',message='TENANT_RECIPE_SCOPE_PRODUCT_COLLISION';
  end if;
  if v_existing.is_active then
   return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,'productId',p_product_id,'replayed',true);
  end if;
  update public.tenant_recipe_scopes set is_active=true,approved_by=p_actor_user_id,approved_at=now()
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 else
  insert into public.tenant_recipe_scopes(tenant_id,recipe_id,product_id,is_active,approved_by,approved_at)
  values(p_tenant_id,p_recipe_id,p_product_id,true,p_actor_user_id,now());
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_recipe_scope_mapped','tenant_recipe_scope',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'product_id',p_product_id,
   'evidence_reference',left(btrim(p_evidence_reference),240)));
 return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,'productId',p_product_id,'replayed',false);
end;
$map_tenant_recipe_scope$;
revoke all on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text) to service_role;

create or replace function public.publish_product_catalog(
 p_tenant_id uuid,p_actor_user_id uuid,p_version integer,p_products jsonb,p_categories jsonb,p_branch_ids uuid[]
) returns jsonb language plpgsql security invoker set search_path=''
as $catalog$
declare
 v_item jsonb;v_category jsonb;v_product_id uuid;v_product public.products%rowtype;
 v_product_ids uuid[]:='{}'::uuid[];v_skus text[]:='{}'::text[];
 v_branch_ids uuid[]:='{}'::uuid[];v_branch_id uuid;v_category_code text;v_category_name text;
 v_evidence text;v_mapped_count integer:=0;v_was_mapped boolean;v_prior_status text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';
 end if;
 if p_version is null or p_version<1 or coalesce(jsonb_typeof(p_products),'')<>'array'
  or jsonb_array_length(p_products)<1 or jsonb_array_length(p_products)>500
  or coalesce(jsonb_typeof(p_categories),'array')<>'array'
  or coalesce(cardinality(p_branch_ids),0)>500 then
  raise exception using errcode='22023',message='CATALOG_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id
  and tm.tenant_id=p_tenant_id and tm.status='active'
  and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true) then
  raise exception using errcode='42501',message='CATALOG_TENANT_OWNER_REQUIRED';
 end if;
 for v_category in select value from jsonb_array_elements(coalesce(p_categories,'[]'::jsonb)) loop
  v_category_code:=nullif(left(btrim(coalesce(v_category->>'code','')),80),'');
  v_category_name:=nullif(left(btrim(coalesce(v_category->>'name','')),120),'');
  if v_category_code is null or v_category_name is null then
   raise exception using errcode='22023',message='CATALOG_CATEGORY_INVALID';
  end if;
  insert into public.tenant_product_categories(tenant_id,category_code,name,parent_id,sort_order,is_active)
  values(p_tenant_id,v_category_code,v_category_name,nullif(v_category->>'parentId','')::uuid,
   coalesce((v_category->>'sortOrder')::integer,0),true)
  on conflict(tenant_id,category_code) do update set name=excluded.name,parent_id=excluded.parent_id,
   sort_order=excluded.sort_order,is_active=true;
 end loop;
 foreach v_branch_id in array coalesce(p_branch_ids,'{}'::uuid[]) loop
  if v_branch_id=any(v_branch_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_BRANCH';end if;
  if not exists(select 1 from public.branches b where b.id=v_branch_id and b.tenant_id=p_tenant_id) then
   raise exception using errcode='42501',message='CATALOG_BRANCH_SCOPE_DENIED';
  end if;
  v_branch_ids:=array_append(v_branch_ids,v_branch_id);
 end loop;
 for v_item in select value from jsonb_array_elements(p_products) loop
  v_product_id:=nullif(v_item->>'productId','')::uuid;
  v_evidence:=nullif(left(btrim(coalesce(v_item#>>'{mappingEvidence,reference}','')),240),'');
  if v_product_id is null or v_evidence is null
   or coalesce(v_item#>>'{mappingEvidence,source}','')<>'owner_approved_explicit' then
   raise exception using errcode='22023',message='CATALOG_MAPPING_EVIDENCE_REQUIRED';
  end if;
  if v_product_id=any(v_product_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_PRODUCT';end if;
  select * into v_product from public.products where id=v_product_id for share;
  if not found or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
   raise exception using errcode='23503',message='CATALOG_GLOBAL_PRODUCT_MISMATCH';
  end if;
  if v_product.slug=any(v_skus) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_SKU';end if;
  select tpc.mapping_status into v_prior_status from public.tenant_product_catalog tpc
   where tpc.tenant_id=p_tenant_id and tpc.product_id=v_product_id for update;
  v_was_mapped:=found;
  insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
   mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at)
  values(p_tenant_id,v_product_id,p_version,true,'approved','owner_approved_explicit',v_evidence,p_actor_user_id,p_actor_user_id,now(),p_actor_user_id,now())
  on conflict(tenant_id,product_id) do update set catalog_version=excluded.catalog_version,is_active=true,
   mapping_status='approved',mapping_source=excluded.mapping_source,mapping_evidence_reference=excluded.mapping_evidence_reference,
   mapped_by=coalesce(public.tenant_product_catalog.mapped_by,excluded.mapped_by),mapped_at=coalesce(public.tenant_product_catalog.mapped_at,now()),
   approved_by=excluded.mapped_by,approved_at=now(),published_by=excluded.published_by,published_at=now();
  insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
   mapping_source,evidence_reference,actor_user_id)
  values(p_tenant_id,v_product_id,p_version,
   case when not v_was_mapped then 'mapped' when v_prior_status='pending_approval' then 'approved' else 'republished' end,
   'owner_approved_explicit',v_evidence,p_actor_user_id);
  v_product_ids:=array_append(v_product_ids,v_product_id);v_skus:=array_append(v_skus,v_product.slug);
  v_mapped_count:=v_mapped_count+1;
 end loop;
 foreach v_branch_id in array v_branch_ids loop
  foreach v_product_id in array v_product_ids loop
   insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,reason,version,updated_by)
   values(p_tenant_id,v_branch_id,v_product_id,true,'catalog_published',1,p_actor_user_id)
   on conflict(tenant_id,branch_id,product_id) do nothing;
  end loop;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_product_catalog_published','tenant_product_catalog',p_tenant_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'catalog_version',p_version,'product_ids',to_jsonb(v_product_ids),
   'branch_ids',to_jsonb(v_branch_ids),'mapping_count',v_mapped_count));
 return jsonb_build_object('tenantId',p_tenant_id,'catalogVersion',p_version,
  'mappedProductIds',to_jsonb(v_product_ids),'publishedBranches',to_jsonb(v_branch_ids),
  'exceptions','[]'::jsonb,'mappingSource','owner_approved_explicit');
end $catalog$;
revoke all on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) from public,anon,authenticated;
grant execute on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) to service_role;

do $policy$ declare t text; begin
 foreach t in array array['tenant_product_catalog','tenant_product_catalog_mapping_events','tenant_product_categories','tenant_product_modifier_options','branch_product_availability',
  'tenant_regions','pricing_policies','tenant_recipe_scopes','tenant_inventory_catalog','tenant_inventory_catalog_mapping_events',
  'recipe_bom_versions','recipe_bom_lines','recipe_change_requests','recipe_change_rollout_branches'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.tenant_product_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_product_catalog_mapping_events to service_role;
 revoke update,delete on public.tenant_inventory_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_inventory_catalog_mapping_events to service_role;
 revoke update,delete on public.recipe_bom_lines from service_role;
 grant select,insert on public.recipe_bom_lines to service_role;
end $policy$;

create or replace function public.save_recipe_bom(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_lines jsonb,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $save_bom$
declare
 v_latest integer;v_existing public.recipe_bom_versions%rowtype;v_line jsonb;
 v_inventory_item_id uuid;v_child_recipe_id uuid;v_quantity numeric;v_unit text;v_position integer;
 v_payload_sha256 text;v_line_count integer:=0;v_cycle boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='RECIPE_BOM_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='RECIPE_BOM_BRANCH_SCOPE_DENIED';
 end if;
 if p_version is null or p_version<1 or p_expected_version is null or p_expected_version<0
  or p_version<>p_expected_version+1 or coalesce(jsonb_typeof(p_lines),'')<>'array'
  or jsonb_array_length(p_lines)<1 or jsonb_array_length(p_lines)>200 then
  raise exception using errcode='22023',message='RECIPE_BOM_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_recipe_scopes s
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_BOM_TENANT_RECIPE_SCOPE_DENIED';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-bom',0));
 v_payload_sha256:=encode(extensions.digest(p_lines::text,'sha256'),'hex');
 select * into v_existing from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if found then
  if v_existing.payload_sha256<>v_payload_sha256 then
   raise exception using errcode='23505',message='RECIPE_BOM_VERSION_PAYLOAD_MISMATCH';
  end if;
  select count(*)::integer into v_line_count from public.recipe_bom_lines
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
  return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status',v_existing.status,
   'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',true);
 end if;
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 if v_latest<>p_expected_version then
  raise exception using errcode='40001',message='RECIPE_BOM_STALE_VERSION';
 end if;
 insert into public.recipe_bom_versions(tenant_id,recipe_id,version,status,payload_sha256,created_by)
 values(p_tenant_id,p_recipe_id,p_version,'draft',v_payload_sha256,p_actor_user_id);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_inventory_item_id:=nullif(v_line->>'inventoryItemId','')::uuid;
  v_child_recipe_id:=nullif(v_line->>'childRecipeId','')::uuid;
  v_quantity:=nullif(v_line->>'quantity','')::numeric;
  v_unit:=nullif(left(btrim(coalesce(v_line->>'unit','')),32),'');
  v_position:=coalesce(nullif(v_line->>'position','')::integer,0);
  if num_nonnulls(v_inventory_item_id,v_child_recipe_id)<>1 or v_quantity is null or v_quantity<=0
   or v_unit is null or v_position<0 then
   raise exception using errcode='22023',message='RECIPE_BOM_LINE_INVALID';
  end if;
  if v_inventory_item_id is not null and not exists(select 1 from public.tenant_inventory_catalog ic
   where ic.tenant_id=p_tenant_id and ic.inventory_item_id=v_inventory_item_id and ic.is_active) then
   raise exception using errcode='42501',message='RECIPE_BOM_INVENTORY_SCOPE_DENIED';
  end if;
  if v_child_recipe_id is not null then
   if not exists(select 1 from public.tenant_recipe_scopes s where s.tenant_id=p_tenant_id
    and s.recipe_id=v_child_recipe_id and s.is_active) then
    raise exception using errcode='42501',message='RECIPE_BOM_CHILD_RECIPE_SCOPE_DENIED';
   end if;
   if not exists(select 1 from public.recipe_bom_versions v where v.tenant_id=p_tenant_id
    and v.recipe_id=v_child_recipe_id and v.status='active') then
    raise exception using errcode='23503',message='RECIPE_BOM_CHILD_RECIPE_NOT_ACTIVE';
   end if;
   with recursive recipe_tree(recipe_id) as (
    select v_child_recipe_id
    union
    select l.child_recipe_id
    from recipe_tree t
    join public.recipe_bom_versions v on v.tenant_id=p_tenant_id and v.recipe_id=t.recipe_id and v.status='active'
    join public.recipe_bom_lines l on l.tenant_id=v.tenant_id and l.recipe_id=v.recipe_id and l.version=v.version
    where l.child_recipe_id is not null
   )
   select exists(select 1 from recipe_tree where recipe_id=p_recipe_id) into v_cycle;
   if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  end if;
  insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,child_recipe_id,quantity,unit,position)
  values(p_tenant_id,p_recipe_id,p_version,v_inventory_item_id,v_child_recipe_id,v_quantity,v_unit,v_position);
  v_line_count:=v_line_count+1;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe_bom_draft_saved','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,
   'expected_version',p_expected_version,'line_count',v_line_count,'payload_sha256',v_payload_sha256));
 return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status','draft',
  'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',false);
end;
$save_bom$;
revoke all on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) from public,anon,authenticated;
grant execute on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) to service_role;

drop function if exists public.resolve_effective_product_price(uuid,uuid,uuid,timestamptz);
create or replace function public.resolve_effective_product_price(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_price public.pricing_policies%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='PRICING_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found or not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_PRODUCT_SCOPE_DENIED';end if;
 select * into v_price from public.pricing_policies p where p.tenant_id=p_tenant_id and p.product_id=p_product_id
  and p.effective_from<=p_business_at and (p.effective_to is null or p.effective_to>p_business_at)
  and (p.scope='branch' and p.branch_id=p_branch_id or p.scope='regional' and p.region_id=v_branch.region_id or p.scope='central')
 order by case p.scope when 'branch' then 1 when 'regional' then 2 else 3 end,p.effective_from desc limit 1;
 if not found then raise exception 'effective_price_not_found';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,'priceIdr',v_price.price_idr,
  'scope',v_price.scope,'policyVersion',v_price.version,'effectiveFrom',v_price.effective_from);
end $$;
revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) to service_role;

create or replace function public.set_branch_product_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_available boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_version integer;v_row public.branch_product_availability%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='BRANCH_PRODUCT_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active) then raise exception using errcode='42501',message='TENANT_PRODUCT_SCOPE_DENIED';end if;
 select version into v_version from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id for update;
 if not found then v_version:=0;end if;
 if v_version<>p_expected_version then raise exception using errcode='40001',message='BRANCH_AVAILABILITY_STALE_VERSION';end if;
 insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,version,updated_by)
 values(p_tenant_id,p_branch_id,p_product_id,p_available,p_starts_at,p_ends_at,left(p_reason,500),v_version+1,p_actor_user_id)
 on conflict(tenant_id,branch_id,product_id) do update set is_available=excluded.is_available,starts_at=excluded.starts_at,
  ends_at=excluded.ends_at,reason=excluded.reason,version=excluded.version,updated_by=excluded.updated_by,updated_at=now()
 returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'branch_product_availability_changed','product',p_product_id::text,jsonb_build_object('branch_id',p_branch_id,'available',p_available,'version',v_row.version,'reason',p_reason));
 return jsonb_build_object('productId',v_row.product_id,'branchId',v_row.branch_id,'available',v_row.is_available,'version',v_row.version);
end $$;
revoke all on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) from public,anon,authenticated;
grant execute on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) to service_role;

create or replace function public.request_product_price_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_scope text,p_branch_id uuid,p_region_id uuid,p_product_id uuid,
 p_price_idr bigint,p_effective_from date,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.pricing_change_requests%rowtype;v_role text;v_hash text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if p_scope not in ('central','regional','branch') or p_price_idr is null or p_price_idr<0 or p_effective_from is null
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='PRICING_CHANGE_INPUT_INVALID';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') then raise exception using errcode='42501',message='PRICING_CHANGE_ROLE_DENIED';end if;
 if (p_scope='central' and (p_branch_id is not null or p_region_id is not null))
  or (p_scope='regional' and (p_branch_id is not null or p_region_id is null))
  or (p_scope='branch' and (p_branch_id is null or p_region_id is not null)) then
  raise exception using errcode='22023',message='PRICING_CHANGE_SCOPE_INVALID';end if;
 if p_branch_id is not null and not exists(select 1 from public.branches where id=p_branch_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_BRANCH_SCOPE_DENIED';end if;
 if p_region_id is not null and not exists(select 1 from public.tenant_regions where id=p_region_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_REGION_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_CHANGE_PRODUCT_SCOPE_DENIED';end if;
 v_hash:=encode(extensions.digest(jsonb_build_object('scope',p_scope,'branch',p_branch_id,'region',p_region_id,
  'product',p_product_id,'price',p_price_idr,'effective',p_effective_from,'reason',btrim(p_reason))::text,'sha256'),'hex');
 insert into public.pricing_change_requests(tenant_id,scope,branch_id,region_id,product_id,price_idr,effective_from,reason,idempotency_key,payload_sha256,requested_by)
 values(p_tenant_id,p_scope,p_branch_id,p_region_id,p_product_id,p_price_idr,p_effective_from,left(btrim(p_reason),1000),p_idempotency_key,v_hash,p_actor_user_id)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.pricing_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.payload_sha256<>v_hash then raise exception using errcode='23505',message='PRICING_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pricing.change.requested','pricing_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'scope',p_scope,'branch_id',p_branch_id,'region_id',p_region_id,'product_id',p_product_id,'price_idr',p_price_idr));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','pending_approval','replayed',false);
end $$;
revoke all on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) from public,anon,authenticated;
grant execute on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) to service_role;

create or replace function public.activate_recipe_version(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_effective_from date,
 p_expected_active_version integer,p_approval_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_active integer;v_target public.recipe_bom_versions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ACTIVATION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_ACTIVATION_BRANCH_SCOPE_DENIED';end if;
 select * into v_req from public.recipe_change_requests where id=p_approval_id and tenant_id=p_tenant_id and recipe_id=p_recipe_id
  and branch_id=p_branch_id and status='rolling_out' and approved_by=p_actor_user_id and proposed_bom_version=p_version for update;
 if not found then raise exception using errcode='42501',message='RECIPE_ACTIVATION_APPROVAL_REQUIRED';end if;
 if p_effective_from is null or p_expected_active_version is null or p_expected_active_version<0 then raise exception using errcode='22023',message='RECIPE_ACTIVATION_INPUT_INVALID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-activate',0));
 select version into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' for update;
 v_active:=coalesce(v_active,0);
 if v_active<>p_expected_active_version then raise exception using errcode='40001',message='RECIPE_ACTIVE_VERSION_STALE';end if;
 select * into v_target from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if not found or v_target.status<>'draft' then raise exception using errcode='55000',message='RECIPE_DRAFT_VERSION_NOT_FOUND';end if;
 if exists(select 1 from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' and effective_from>=p_effective_from)
  then raise exception using errcode='22023',message='RECIPE_EFFECTIVE_DATE_NOT_AFTER_ACTIVE_VERSION';end if;
 update public.recipe_bom_versions set status='retired',effective_to=p_effective_from-1 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active';
 update public.recipe_bom_versions set status='active',effective_from=p_effective_from,effective_to=null,approved_by=p_actor_user_id,approved_at=now()
  where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.version.activated','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,'previous_active_version',v_active,'effective_from',p_effective_from,'approval_id',p_approval_id));
 return jsonb_build_object('recipeId',p_recipe_id,'activeVersion',p_version,'effectiveFrom',p_effective_from,'historicalVersionsImmutable',true);
end $$;
revoke all on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) from public,anon,authenticated;
grant execute on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) to service_role;

create or replace function public.quote_menu_stock_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_service_date date,p_items jsonb,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_item jsonb;v_product uuid;v_qty integer;v_recipe uuid;v_bom integer;v_capacity numeric;
 v_rows jsonb:='[]'::jsonb;v_available boolean:=true;v_hash text;v_saved public.menu_stock_availability_quotes%rowtype;v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='MENU_STOCK_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='MENU_STOCK_BRANCH_SCOPE_DENIED';end if;
 if p_service_date is null or coalesce(jsonb_typeof(p_items),'')<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100
  then raise exception using errcode='22023',message='MENU_STOCK_INPUT_INVALID';end if;
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  v_hash:=encode(extensions.digest(jsonb_build_object('serviceDate',p_service_date,'items',p_items)::text,'sha256'),'hex');
  select * into v_saved from public.menu_stock_availability_quotes where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
  if found then if v_saved.payload_sha256<>v_hash then raise exception using errcode='23505',message='MENU_STOCK_IDEMPOTENCY_MISMATCH';end if;
   return v_saved.result||jsonb_build_object('replayed',true);end if;
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_product:=nullif(v_item->>'productId','')::uuid;v_qty:=nullif(v_item->>'quantity','')::integer;
  if v_product is null or v_qty is null or v_qty<1 then raise exception using errcode='22023',message='MENU_STOCK_ITEM_INVALID';end if;
  v_capacity:=0;
  if exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=v_product and is_active)
   and exists(select 1 from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=v_product
    and is_available and (starts_at is null or starts_at<=p_service_date::timestamptz) and (ends_at is null or ends_at>p_service_date::timestamptz)) then
   select r.id,bv.version into v_recipe,v_bom from public.recipes r
    join public.tenant_recipe_scopes s on s.recipe_id=r.id and s.product_id=r.product_id and s.tenant_id=p_tenant_id and s.is_active
    join public.recipe_bom_versions bv on bv.tenant_id=s.tenant_id and bv.recipe_id=s.recipe_id and bv.status='active'
     and bv.effective_from<=p_service_date and (bv.effective_to is null or bv.effective_to>=p_service_date)
    where r.product_id=v_product and r.status='active' and r.effective_from<=p_service_date and (r.effective_to is null or r.effective_to>=p_service_date)
    order by r.version desc,bv.version desc limit 1;
   if found then
    with recursive expanded(recipe_id,bom_version,output_qty,depth,path) as (
     select v_recipe,v_bom,1::numeric,0,array[v_recipe]::uuid[]
     union all
     select l.child_recipe_id,cb.version,e.output_qty*l.quantity/pr.yield_quantity,e.depth+1,e.path||l.child_recipe_id
     from expanded e join public.recipes pr on pr.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.recipe_bom_versions cb on cb.tenant_id=p_tenant_id and cb.recipe_id=l.child_recipe_id and cb.status='active'
      and cb.effective_from<=p_service_date and (cb.effective_to is null or cb.effective_to>=p_service_date)
     where l.child_recipe_id is not null and e.depth<16 and not l.child_recipe_id=any(e.path)
    ), ingredients as (
     select l.inventory_item_id,sum(e.output_qty*l.quantity/r.yield_quantity)::numeric required_qty,l.unit,ii.unit base_unit
     from expanded e join public.recipes r on r.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.inventory_items ii on ii.id=l.inventory_item_id where l.inventory_item_id is not null
     group by l.inventory_item_id,l.unit,ii.unit
    )
    select coalesce(min(case when ing.unit<>ing.base_unit and cv.factor is null then 0
     else floor(greatest(coalesce(bi.on_hand,0)-coalesce(rv.reserved,0),0)/nullif(ing.required_qty*coalesce(cv.factor,1),0)) end),0)
    into v_capacity from ingredients ing
    left join public.branch_inventory bi on bi.branch_id=p_branch_id and bi.inventory_item_id=ing.inventory_item_id
    left join lateral(select c.factor from public.inventory_uom_conversions c where c.tenant_id=p_tenant_id
     and c.inventory_item_id=ing.inventory_item_id and c.from_unit=ing.unit and c.to_unit=ing.base_unit
     and c.effective_from<=p_service_date and (c.effective_to is null or c.effective_to>=p_service_date)
     order by c.effective_from desc limit 1) cv on true
    left join lateral(select sum(r.planned_quantity) reserved from public.production_prep_plan_reservations r
     where r.tenant_id=p_tenant_id and r.branch_id=p_branch_id and r.inventory_item_id=ing.inventory_item_id and r.status='reserved') rv on true;
   end if;
  end if;
  v_capacity:=coalesce(v_capacity,0);v_rows:=v_rows||jsonb_build_array(jsonb_build_object('productId',v_product,'requestedQuantity',v_qty,'availableQuantity',v_capacity));
  if v_capacity<v_qty then v_available:=false;end if;
 end loop;
 v_result:=jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'serviceDate',p_service_date,'available',v_available,'items',v_rows,'replayed',false);
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  insert into public.menu_stock_availability_quotes(tenant_id,branch_id,idempotency_key,payload_sha256,result,created_by)
  values(p_tenant_id,p_branch_id,p_idempotency_key,v_hash,v_result,p_actor_user_id) on conflict(tenant_id,branch_id,idempotency_key) do nothing;
 end if;
 return v_result;
end $$;
revoke all on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) from public,anon,authenticated;
grant execute on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) to service_role;

create or replace function public.request_recipe_change(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_change_set jsonb,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.recipe_change_requests%rowtype;v_lines jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_CHANGE_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_CHANGE_BRANCH_SCOPE_DENIED';end if;
 v_lines:=coalesce(p_change_set->'lines',p_change_set->'ingredients');
 if coalesce(jsonb_typeof(p_change_set),'')<>'object' or coalesce(jsonb_typeof(v_lines),'')<>'array' or jsonb_array_length(v_lines)<1
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='RECIPE_CHANGE_INPUT_INVALID';end if;
 if not exists(select 1 from public.tenant_recipe_scopes s join public.tenant_product_catalog c
  on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_CHANGE_RECIPE_SCOPE_DENIED';end if;
 insert into public.recipe_change_requests(tenant_id,branch_id,recipe_id,created_by,change_set,reason,effective_from,status,version,idempotency_key)
 values(p_tenant_id,p_branch_id,p_recipe_id,p_actor_user_id,p_change_set,left(btrim(p_reason),1000),
  coalesce(nullif(p_change_set->>'effectiveFrom','')::date,current_date),'draft',1,p_idempotency_key)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.recipe_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.recipe_id<>p_recipe_id or v_row.branch_id<>p_branch_id or v_row.change_set<>p_change_set then
   raise exception using errcode='23505',message='RECIPE_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'version',v_row.version,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.requested','recipe_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'recipe_id',p_recipe_id,'reason',p_reason));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','draft','version',1,'replayed',false);
end $$;
revoke all on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) from public,anon,authenticated;
grant execute on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) to service_role;

create or replace function public.approve_and_rollout_recipe_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_request_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_role text;v_lines jsonb;v_latest integer;v_active integer;v_new integer;v_ack jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ROLLOUT_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version<1 then
  raise exception using errcode='22023',message='RECIPE_ROLLOUT_INPUT_INVALID';end if;
 select * into v_req from public.recipe_change_requests where id=p_request_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='RECIPE_CHANGE_REQUEST_NOT_FOUND';end if;
 if (v_req.status='rolling_out' and p_decision='approve' and v_req.approved_by=p_actor_user_id)
  or (v_req.status='rejected' and p_decision='reject' and v_req.approved_by=p_actor_user_id) then
  select coalesce(jsonb_agg(jsonb_build_object('branchId',branch_id,'status',status) order by branch_id),'[]'::jsonb)
   into v_ack from public.recipe_change_rollout_branches where tenant_id=p_tenant_id and request_id=p_request_id;
  return jsonb_build_object('requestId',p_request_id,'status',v_req.status,'version',v_req.version,
   'bomVersion',v_req.proposed_bom_version,'branchAcknowledgements',coalesce(v_ack,'[]'::jsonb),'replayed',true);
 end if;
 if v_req.version<>p_expected_version then raise exception using errcode='40001',message='RECIPE_CHANGE_STALE_VERSION';end if;
 if v_req.status<>'draft' then raise exception using errcode='55000',message='RECIPE_CHANGE_NOT_PENDING';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') or v_req.created_by=p_actor_user_id then
  raise exception using errcode='42501',message='RECIPE_CHANGE_APPROVER_REQUIRED';end if;
 if p_decision='reject' then
  update public.recipe_change_requests set status='rejected',approved_by=p_actor_user_id,approved_at=now(),
   decision_reason=left(p_reason,1000),version=version+1 where id=p_request_id returning * into v_req;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'recipe.change.rejected','recipe_change_request',p_request_id::text,jsonb_build_object('tenant_id',p_tenant_id,'reason',p_reason));
  return jsonb_build_object('requestId',p_request_id,'status','rejected','version',v_req.version,'branchAcknowledgements','[]'::jsonb);
 end if;
 v_lines:=coalesce(v_req.change_set->'lines',v_req.change_set->'ingredients');
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id;
 select coalesce(max(version),0) into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id and status='active';
 v_new:=v_latest+1;
 update public.recipe_change_requests set status='rolling_out',approved_by=p_actor_user_id,approved_at=now(),
  decision_reason=left(p_reason,1000),proposed_bom_version=v_new,version=version+1 where id=p_request_id returning * into v_req;
 perform public.save_recipe_bom(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,v_lines,v_latest);
 perform public.activate_recipe_version(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,
  coalesce(v_req.effective_from,current_date),v_active,p_request_id);
 insert into public.recipe_change_rollout_branches(tenant_id,request_id,branch_id,status)
 select p_tenant_id,p_request_id,b.id,'pending' from public.branches b where b.tenant_id=p_tenant_id
 on conflict(request_id,branch_id) do nothing;
 select coalesce(jsonb_agg(jsonb_build_object('branchId',branch_id,'status',status) order by branch_id),'[]'::jsonb)
 into v_ack from public.recipe_change_rollout_branches where tenant_id=p_tenant_id and request_id=p_request_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.rollout.started','recipe_change_request',p_request_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'bom_version',v_new,'branch_acknowledgements',v_ack));
 return jsonb_build_object('requestId',p_request_id,'status','rolling_out','version',v_req.version,
  'bomVersion',v_new,'branchAcknowledgements',v_ack,'replayed',false);
end $$;
revoke all on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) to service_role;


-- The legacy global product master must not be directly enumerable or mutable through
-- anon/authenticated Data API roles while PUBLIC_TENANT_ROUTING_RELEASED remains false.
-- Server-side Edge Functions continue to use the explicitly granted service_role.
drop policy if exists "Public can read active Dlice products" on public.products;
revoke all privileges on table public.products from public,anon,authenticated;
revoke all privileges (id,slug,name,description,unit_price_idr,is_active,created_at,updated_at,image_path,category,display_order,badge,stock_tracking_enabled)
 on table public.products from public,anon,authenticated;

commit;

```
