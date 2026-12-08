-- Official tenant-scoped Kitchen/Production migration; depends on Menu/Recipe and POS shift foundation.
-- D04-F01/F03/F04/F05/F06/F07/F09: KDS stations, SLA, recipe costing, prep planning and production mode.
-- Depends on POS_SHIFT_CASH_DRAFT.sql for pos_actor_can_access_branch().
begin;
create unique index if not exists kitchen_tickets_branch_id_id_uidx on public.kitchen_tickets(branch_id,id);
create unique index if not exists production_batches_branch_id_id_uidx on public.production_batches(branch_id,id);

create table if not exists public.kitchen_stations (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,code text not null,name text not null,is_active boolean not null default true,
 is_default boolean not null default false,priority integer not null default 100,
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,code),unique(tenant_id,id),unique(tenant_id,branch_id,id)
);
create table if not exists public.kitchen_station_assignments (
 tenant_id uuid not null references public.tenants(id) on delete restrict,station_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,is_active boolean not null default true,
 primary key(station_id,user_id),foreign key(tenant_id,station_id) references public.kitchen_stations(tenant_id,id) on delete restrict
);
create table if not exists public.kitchen_station_product_categories (
 tenant_id uuid not null references public.tenants(id) on delete restrict,station_id uuid not null references public.kitchen_stations(id) on delete restrict,
 product_category text not null,priority integer not null default 100,
 primary key(station_id,product_category),foreign key(tenant_id,station_id) references public.kitchen_stations(tenant_id,id) on delete restrict
);
create table if not exists public.kitchen_ticket_station_assignments (
 tenant_id uuid not null references public.tenants(id) on delete restrict,branch_id uuid not null,
 kitchen_ticket_item_id uuid not null references public.kitchen_ticket_items(id) on delete cascade,
 station_id uuid not null,assigned_at timestamptz not null default now(),
 primary key(kitchen_ticket_item_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,branch_id,station_id) references public.kitchen_stations(tenant_id,branch_id,id) on delete restrict
);
create table if not exists public.kitchen_ticket_events (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,ticket_id uuid not null,
 actor_user_id uuid references auth.users(id) on delete set null,station_id uuid,
 old_status text,new_status text not null,expected_version integer not null,source_event_id text not null,
 handover_receiver text,notes text,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(branch_id,ticket_id) references public.kitchen_tickets(branch_id,id) on delete restrict,
 foreign key(tenant_id,branch_id,station_id) references public.kitchen_stations(tenant_id,branch_id,id) on delete restrict,
 unique(tenant_id,source_event_id)
);
create table if not exists public.kitchen_sla_policies (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,station_id uuid,product_id uuid,target_minutes integer not null check(target_minutes between 1 and 1440),
 escalation_after_minutes integer not null check(escalation_after_minutes>=target_minutes),
 is_active boolean not null default true,created_by uuid not null references auth.users(id) on delete restrict,
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,branch_id,station_id) references public.kitchen_stations(tenant_id,branch_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create table if not exists public.kitchen_sla_escalations (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,ticket_id uuid not null,
 stage text not null,elapsed_minutes integer not null,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(branch_id,ticket_id) references public.kitchen_tickets(branch_id,id) on delete restrict,
 unique(ticket_id,stage)
);
create table if not exists public.inventory_uom_conversions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
 from_unit text not null,to_unit text not null,factor numeric(18,8) not null check(factor>0),
 effective_from date not null,effective_to date,approved_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),check(effective_to is null or effective_to>=effective_from),
 unique(tenant_id,inventory_item_id,from_unit,to_unit,effective_from),
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);
create table if not exists public.inventory_item_costs (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
 cost_per_base_unit_idr bigint not null check(cost_per_base_unit_idr>=0),
 effective_from date not null,effective_to date,source_reference text not null,approved_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),check(effective_to is null or effective_to>=effective_from),
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);
create table if not exists public.production_prep_plans (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,service_date date not null,shift_id uuid not null,demand_reference text not null,
 status text not null default 'planned' check(status in ('planned','reserved','released','completed','cancelled')),
 idempotency_key text not null,
 payload_fingerprint text not null check(length(payload_fingerprint)=64 and payload_fingerprint ~ '^[0-9a-f]{64}$'),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(shift_id,branch_id) references public.pos_shifts(id,branch_id) on delete restrict,
 unique(tenant_id,branch_id,idempotency_key),unique(tenant_id,id),unique(tenant_id,branch_id,id)
);
create table if not exists public.production_prep_plan_items (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,plan_id uuid not null,
 product_id uuid not null,recipe_id uuid not null,bom_version integer not null,
 planned_quantity numeric(14,3) not null check(planned_quantity>0),
 created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id,plan_id) references public.production_prep_plans(tenant_id,branch_id,id) on delete cascade,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 foreign key(tenant_id,recipe_id,bom_version) references public.recipe_bom_versions(tenant_id,recipe_id,version) on delete restrict,
 unique(tenant_id,id),unique(tenant_id,branch_id,id),unique(plan_id,product_id)
);
create table if not exists public.production_prep_plan_reservations (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,
 plan_item_id uuid not null,inventory_item_id uuid not null,
 planned_quantity numeric(14,3) not null check(planned_quantity>0),unit text not null,
 status text not null default 'reserved' check(status in ('reserved','released','consumed')),
 created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,branch_id,plan_item_id) references public.production_prep_plan_items(tenant_id,branch_id,id) on delete cascade,
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
 unique(tenant_id,plan_item_id,inventory_item_id)
);
create table if not exists public.production_mode_policies (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,product_id uuid not null references public.products(id) on delete restrict,
 mode text not null check(mode in ('made_to_order','batch')),min_batch_quantity numeric(14,3) not null default 1 check(min_batch_quantity>0),
 is_active boolean not null default true,updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now(),foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,product_id),foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create table if not exists public.production_jobs (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,product_id uuid not null references public.products(id) on delete restrict,
 order_id uuid references public.orders(id) on delete restrict,quantity numeric(14,3) not null check(quantity>0),
 status text not null default 'queued' check(status in ('queued','in_progress','completed','cancelled')),
 idempotency_key text not null,created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,unique(tenant_id,branch_id,idempotency_key)
);
create table if not exists public.production_batch_outputs (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,batch_id uuid not null references public.production_batches(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,available_quantity numeric(14,3) not null check(available_quantity>=0),
 reserved_quantity numeric(14,3) not null default 0 check(reserved_quantity>=0 and reserved_quantity<=available_quantity),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,unique(batch_id),unique(tenant_id,branch_id,id),
 foreign key(branch_id,batch_id) references public.production_batches(branch_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);


alter table public.kitchen_ticket_items add column if not exists tenant_id uuid;
alter table public.kitchen_ticket_items add column if not exists branch_id uuid;
update public.kitchen_ticket_items i set tenant_id=b.tenant_id,branch_id=t.branch_id
 from public.kitchen_tickets t join public.branches b on b.id=t.branch_id
 where i.kitchen_ticket_id=t.id and (i.tenant_id is null or i.branch_id is null);
alter table public.kitchen_ticket_items alter column tenant_id set not null;
alter table public.kitchen_ticket_items alter column branch_id set not null;
create unique index if not exists kitchen_ticket_items_tenant_branch_id_uidx on public.kitchen_ticket_items(tenant_id,branch_id,id);
alter table public.kitchen_ticket_items add constraint kitchen_ticket_items_branch_ticket_scope_fk
 foreign key(branch_id,kitchen_ticket_id) references public.kitchen_tickets(branch_id,id) on delete cascade;
alter table public.kitchen_ticket_station_assignments add constraint kitchen_ticket_station_assignments_item_scope_fk
 foreign key(tenant_id,branch_id,kitchen_ticket_item_id) references public.kitchen_ticket_items(tenant_id,branch_id,id) on delete cascade;
alter table public.production_jobs add column if not exists payload_fingerprint text;
create table if not exists public.production_batch_reservations (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,
 output_id uuid not null,batch_id uuid not null,product_id uuid not null,
 quantity numeric(14,3) not null check(quantity>0),idempotency_key text not null,
 payload_fingerprint text not null check(payload_fingerprint ~ '^[0-9a-f]{64}$'),
 status text not null default 'reserved' check(status in ('reserved','released','consumed')),
 created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,branch_id,output_id) references public.production_batch_outputs(tenant_id,branch_id,id) on delete restrict,
 foreign key(branch_id,batch_id) references public.production_batches(branch_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 unique(tenant_id,branch_id,idempotency_key)
);

do $$ declare t text; begin
 foreach t in array array['kitchen_stations','kitchen_station_assignments','kitchen_station_product_categories','kitchen_ticket_station_assignments',
  'kitchen_ticket_events','kitchen_sla_policies','kitchen_sla_escalations','inventory_uom_conversions','inventory_item_costs',
  'production_prep_plans','production_prep_plan_items','production_prep_plan_reservations','production_mode_policies',
  'production_jobs','production_batch_outputs','production_batch_reservations'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
end; $$;

create or replace function public.list_kitchen_station_board(p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_station_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_rows jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='KDS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='KDS_BRANCH_SCOPE_DENIED';end if;
 select coalesce(jsonb_agg(jsonb_build_object('stationId',s.id,'code',s.code,'name',s.name,'tickets',
  (select coalesce(jsonb_agg(jsonb_build_object('ticketId',t.id,'ticketNumber',t.ticket_number,'status',t.status,'version',t.version,
   'priority',t.priority,'createdAt',t.created_at,'items',(select coalesce(jsonb_agg(to_jsonb(i)),'[]'::jsonb)
    from public.kitchen_ticket_items i join public.kitchen_ticket_station_assignments a on a.kitchen_ticket_item_id=i.id
    where i.kitchen_ticket_id=t.id and a.station_id=s.id)) order by t.priority desc,t.created_at),'[]'::jsonb)
   from public.kitchen_tickets t where t.branch_id=p_branch_id and t.status not in ('served','cancelled')
    and exists(select 1 from public.kitchen_ticket_station_assignments a join public.kitchen_ticket_items i on i.id=a.kitchen_ticket_item_id
     where a.station_id=s.id and i.kitchen_ticket_id=t.id)) order by s.priority,s.code),'[]'::jsonb)) into v_rows
 from public.kitchen_stations s where s.tenant_id=p_tenant_id and s.branch_id=p_branch_id and s.is_active
  and (p_station_id is null or s.id=p_station_id)
  and exists(select 1 from public.kitchen_station_assignments a where a.station_id=s.id and a.user_id=p_actor_user_id and a.is_active);
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'stations',v_rows);
end; $$;
revoke all on function public.list_kitchen_station_board(uuid,uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.list_kitchen_station_board(uuid,uuid,uuid,uuid) to service_role;

create or replace function public.dispatch_kitchen_ticket_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_source_type text,p_source_id uuid,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_ticket public.kitchen_tickets%rowtype;v_item public.kitchen_ticket_items%rowtype;v_station public.kitchen_stations%rowtype;v_first uuid;v_count integer:=0;v_source_paid boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='KDS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='KDS_BRANCH_SCOPE_DENIED';end if;
 if p_source_type='pos_sale' then
  select payment_status='paid' into v_source_paid from public.pos_sales where id=p_source_id and branch_id=p_branch_id;
  if not coalesce(v_source_paid,false) then raise exception 'kds_source_not_paid';end if;
  select * into v_ticket from public.kitchen_tickets where pos_sale_id=p_source_id for update;
 elsif p_source_type='online_order' then
  select payment_status='paid' into v_source_paid from public.orders where id=p_source_id and branch_id=p_branch_id;
  if not coalesce(v_source_paid,false) then raise exception 'kds_source_not_paid';end if;
  select * into v_ticket from public.kitchen_tickets where order_id=p_source_id for update;
 else raise exception 'kds_source_type_invalid';end if;
 if not found then raise exception 'kds_ticket_not_dispatched_by_source_trigger';end if;
 for v_item in select * from public.kitchen_ticket_items where kitchen_ticket_id=v_ticket.id order by product_id,id for update loop
  if v_item.product_id is not null and not exists(select 1 from public.tenant_product_catalog c
   where c.tenant_id=p_tenant_id and c.product_id=v_item.product_id and c.is_active) then
   raise exception using errcode='42501',message='KDS_PRODUCT_NOT_IN_TENANT_CATALOG';
  end if;
  if not exists(select 1 from public.tenant_product_catalog tpc where tpc.tenant_id=p_tenant_id
   and tpc.product_id=v_item.product_id and tpc.is_active) then
   raise exception using errcode='42501',message='KDS_PRODUCT_NOT_IN_TENANT_CATALOG';
  end if;
  select s.* into v_station from public.kitchen_stations s
   left join public.kitchen_station_product_categories c on c.station_id=s.id
   left join public.products p on p.id=v_item.product_id
   where s.tenant_id=p_tenant_id and s.branch_id=p_branch_id and s.is_active
    and (c.product_category=p.category or s.is_default)
   order by case when c.product_category=p.category then 0 else 1 end,s.priority,s.code limit 1;
  if not found then raise exception 'kitchen_station_not_configured';end if;
  insert into public.kitchen_ticket_station_assignments(tenant_id,branch_id,kitchen_ticket_item_id,station_id)
  values(p_tenant_id,p_branch_id,v_item.id,v_station.id) on conflict(kitchen_ticket_item_id) do nothing;
  v_first:=coalesce(v_first,v_station.id);v_count:=v_count+1;
 end loop;
 insert into public.kitchen_ticket_events(tenant_id,branch_id,ticket_id,actor_user_id,station_id,old_status,new_status,expected_version,source_event_id,notes)
 values(p_tenant_id,p_branch_id,v_ticket.id,p_actor_user_id,v_first,v_ticket.status,v_ticket.status,v_ticket.version,p_idempotency_key,'station assignment')
 on conflict(tenant_id,source_event_id) do nothing;
 return jsonb_build_object('ticketId',v_ticket.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'stationId',v_first,
  'items',(select coalesce(jsonb_agg(to_jsonb(i)),'[]'::jsonb) from public.kitchen_ticket_items i where i.kitchen_ticket_id=v_ticket.id),
  'assignedItemCount',v_count);
end; $$;
revoke all on function public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text) from public,anon,authenticated;
grant execute on function public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text) to service_role;

create or replace function public.transition_kitchen_ticket_scoped(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_ticket_id uuid,p_station_id uuid,p_next_status text,
 p_expected_version integer,p_handover_receiver text,p_notes text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v public.kitchen_tickets%rowtype;v_event public.kitchen_ticket_events%rowtype;v_allowed boolean:=false;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='KDS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='KDS_BRANCH_SCOPE_DENIED';end if;
 if not exists(select 1 from public.kitchen_station_assignments a
  join public.kitchen_stations s on s.tenant_id=a.tenant_id and s.id=a.station_id
  where a.tenant_id=p_tenant_id and a.station_id=p_station_id and a.user_id=p_actor_user_id and a.is_active and s.branch_id=p_branch_id)
  then raise exception using errcode='42501',message='KDS_STATION_ASSIGNMENT_REQUIRED';end if;
 select * into v from public.kitchen_tickets where id=p_ticket_id and branch_id=p_branch_id for update;
 if not found then raise exception 'kitchen_ticket_not_found';end if;
 if v.version<>p_expected_version then raise exception using errcode='40001',message='KDS_STALE_VERSION';end if;
 if p_next_status='served' and length(btrim(coalesce(p_handover_receiver,'')))<2 then raise exception 'KDS_HANDOVER_ACK_REQUIRED';end if;
 v_allowed:=case v.status when 'queued' then p_next_status in ('accepted','cancelled','blocked')
  when 'accepted' then p_next_status in ('preparing','cancelled','blocked')
  when 'preparing' then p_next_status in ('ready','cancelled','blocked')
  when 'ready' then p_next_status in ('served','preparing')
  when 'blocked' then p_next_status in ('accepted','cancelled') else false end;
 if not v_allowed then raise exception 'kitchen_ticket_transition_invalid';end if;
 insert into public.kitchen_ticket_events(tenant_id,branch_id,ticket_id,actor_user_id,station_id,old_status,new_status,expected_version,source_event_id,handover_receiver,notes)
 values(p_tenant_id,p_branch_id,p_ticket_id,p_actor_user_id,p_station_id,v.status,p_next_status,v.version,p_idempotency_key,p_handover_receiver,left(p_notes,500))
 on conflict(tenant_id,source_event_id) do nothing returning * into v_event;
 if not found then return jsonb_build_object('ticketId',p_ticket_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v.status,'version',v.version,'eventId',v_event.id,'duplicate',true);end if;
 update public.kitchen_tickets set status=p_next_status,version=version+1,updated_at=now(),
  accepted_at=case when p_next_status='accepted' then now() else accepted_at end,
  started_at=case when p_next_status='preparing' and started_at is null then now() else started_at end,
  ready_at=case when p_next_status='ready' then now() else ready_at end,
  served_at=case when p_next_status='served' then now() else served_at end,
  cancelled_at=case when p_next_status='cancelled' then now() else cancelled_at end,
  notes=coalesce(nullif(left(trim(coalesce(p_notes,'')),500),''),notes)
 where id=p_ticket_id returning * into v;
 update public.kitchen_ticket_items set status=case when p_next_status='preparing' then 'preparing'
  when p_next_status='ready' then 'ready' when p_next_status='served' then 'served'
  when p_next_status='cancelled' then 'cancelled' else status end where kitchen_ticket_id=p_ticket_id;
 if v.order_id is not null then
  update public.orders set fulfillment_status=case p_next_status when 'accepted' then 'accepted' when 'preparing' then 'preparing'
   when 'ready' then 'ready' when 'served' then 'fulfilled' when 'cancelled' then 'cancelled' else fulfillment_status end,
   fulfilled_at=case when p_next_status='served' then now() else fulfilled_at end,version=version+1,updated_at=now()
  where id=v.order_id and payment_status='paid';
  insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
  values(v.order_id,'fulfillment',v.status,case p_next_status when 'served' then 'fulfilled' else p_next_status end,p_actor_user_id,left(coalesce(p_notes,'KDS update'),500));
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'kitchen_ticket_transition','kitchen_ticket',p_ticket_id::text,jsonb_build_object('branch_id',p_branch_id,'from',v.status,'to',p_next_status,'version',v.version));
 return jsonb_build_object('ticketId',v.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v.status,'version',v.version,'eventId',v_event.id,'handoverReceiver',p_handover_receiver);
end; $$;
revoke all on function public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text) to service_role;

create or replace function public.evaluate_kitchen_prep_sla_atomic(p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_evaluated_at timestamptz,p_limit integer)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_ticket record;v_policy record;v_elapsed integer;v_stage text;v_id uuid;v_tickets jsonb:='[]'::jsonb;v_escalations jsonb:='[]'::jsonb;v_count integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='KDS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='KDS_BRANCH_SCOPE_DENIED';end if;
 for v_ticket in select t.id,t.status,t.created_at,t.started_at,a.station_id,i.product_id
  from public.kitchen_tickets t join public.kitchen_ticket_items i on i.kitchen_ticket_id=t.id
  join public.kitchen_ticket_station_assignments a on a.kitchen_ticket_item_id=i.id
  where t.branch_id=p_branch_id and t.status in ('queued','accepted','preparing')
  order by t.created_at limit p_limit loop
  select * into v_policy from public.kitchen_sla_policies p where p.tenant_id=p_tenant_id and p.branch_id=p_branch_id
   and p.is_active and (p.station_id=v_ticket.station_id or p.station_id is null)
   and (p.product_id=v_ticket.product_id or p.product_id is null)
   order by (p.product_id is not null)::int desc,(p.station_id is not null)::int desc limit 1;
  if not found then continue;end if;
  v_elapsed:=floor(extract(epoch from (p_evaluated_at-coalesce(v_ticket.started_at,v_ticket.created_at)))/60)::integer;
  v_stage:=case when v_elapsed>=v_policy.escalation_after_minutes then 'escalation'
   when v_elapsed>=v_policy.target_minutes then 'overdue' else null end;
  v_tickets:=v_tickets||jsonb_build_array(jsonb_build_object('ticketId',v_ticket.id,'elapsedMinutes',v_elapsed,'stage',v_stage));
  if v_stage is not null then
   insert into public.kitchen_sla_escalations(tenant_id,branch_id,ticket_id,stage,elapsed_minutes)
   values(p_tenant_id,p_branch_id,v_ticket.id,v_stage,v_elapsed) on conflict(ticket_id,stage) do nothing returning id into v_id;
   if v_id is not null then
    v_escalations:=v_escalations||jsonb_build_array(jsonb_build_object('ticketId',v_ticket.id,'escalationId',v_id,'created',true));
    insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
    values(p_actor_user_id,'kitchen_sla_'||v_stage,'kitchen_ticket',v_ticket.id::text,jsonb_build_object('elapsed_minutes',v_elapsed,'target_minutes',v_policy.target_minutes));
   end if;
  end if;
  v_count:=v_count+1;if v_count>=p_limit then exit;end if;
 end loop;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'tickets',v_tickets,'escalations',v_escalations);
end; $$;
revoke all on function public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamptz,integer) from public,anon,authenticated;
grant execute on function public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamptz,integer) to service_role;

create or replace function public.calculate_recipe_yield_cost(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_recipe_version integer,p_desired_good_quantity numeric,p_waste_tolerance_percent numeric,p_effective_date date
) returns jsonb language plpgsql security invoker set search_path=''
as $recipe_cost$
declare v_recipe public.recipes%rowtype;v_item record;v_qty numeric;v_cost bigint;v_total bigint:=0;v_rows jsonb:='[]'::jsonb;v_cycle boolean:=false;v_too_deep boolean:=false;v_missing_child boolean:=false;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_BRANCH_SCOPE_DENIED';end if;
 if p_desired_good_quantity<=0 or p_waste_tolerance_percent<0 or p_waste_tolerance_percent>100
  or p_recipe_version<1 then raise exception 'invalid_recipe_yield_input';end if;
 if p_effective_date is null then raise exception 'recipe_cost_effective_date_required';end if;
 select r.* into v_recipe from public.recipes r
 join public.tenant_recipe_scopes s on s.recipe_id=r.id and s.product_id=r.product_id and s.tenant_id=p_tenant_id and s.is_active
 join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
 join public.recipe_bom_versions bv on bv.tenant_id=s.tenant_id and bv.recipe_id=s.recipe_id
 where r.id=p_recipe_id and r.status in ('draft','active') and bv.version=p_recipe_version and bv.status in ('draft','active')
  and (bv.status='draft' or (bv.effective_from<=p_effective_date and (bv.effective_to is null or bv.effective_to>=p_effective_date)));
 if not found then raise exception 'tenant_recipe_bom_version_not_found';end if;
 with recursive recipe_tree(recipe_id,bom_version,depth,path,cycle_detected) as (
  select p_recipe_id,p_recipe_version,0,array[p_recipe_id]::uuid[],false
  union all
  select l.child_recipe_id,child_bom.version,e.depth+1,e.path||l.child_recipe_id,l.child_recipe_id=any(e.path)
  from recipe_tree e
  join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
  left join public.recipe_bom_versions child_bom on child_bom.tenant_id=p_tenant_id and child_bom.recipe_id=l.child_recipe_id
   and child_bom.status='active' and child_bom.effective_from<=p_effective_date
   and (child_bom.effective_to is null or child_bom.effective_to>=p_effective_date)
  where l.child_recipe_id is not null and not e.cycle_detected and e.depth<17
 )
 select coalesce(bool_or(cycle_detected),false),coalesce(bool_or(depth>16),false),
  coalesce(bool_or(depth>0 and bom_version is null),false)
 into v_cycle,v_too_deep,v_missing_child from recipe_tree;
 if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
 if v_too_deep then raise exception using errcode='22023',message='RECIPE_BOM_DEPTH_LIMIT_EXCEEDED';end if;
 if v_missing_child then raise exception using errcode='23503',message='RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE';end if;
 for v_item in
  with recursive exploded(recipe_id,bom_version,output_quantity,depth,path) as (
   select p_recipe_id,p_recipe_version,p_desired_good_quantity,0,array[p_recipe_id]::uuid[]
   union all
   select l.child_recipe_id,child_bom.version,
    (e.output_quantity*l.quantity/parent_recipe.yield_quantity)::numeric,e.depth+1,e.path||l.child_recipe_id
   from exploded e
   join public.recipes parent_recipe on parent_recipe.id=e.recipe_id
   join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
   join public.recipe_bom_versions child_bom on child_bom.tenant_id=p_tenant_id and child_bom.recipe_id=l.child_recipe_id and child_bom.status='active' and child_bom.effective_from<=p_effective_date
    and (child_bom.effective_to is null or child_bom.effective_to>=p_effective_date)
   where l.child_recipe_id is not null and e.depth<16 and not l.child_recipe_id=any(e.path)
  )
  select l.inventory_item_id,sum(e.output_quantity*l.quantity/r.yield_quantity)::numeric required_quantity,
   l.unit,ii.unit base_unit,
   (select cv.factor from public.inventory_uom_conversions cv where cv.tenant_id=p_tenant_id
    and cv.inventory_item_id=l.inventory_item_id and cv.from_unit=l.unit and cv.to_unit=ii.unit
    and cv.effective_from<=p_effective_date and (cv.effective_to is null or cv.effective_to>=p_effective_date)
    order by cv.effective_from desc limit 1) conversion_factor,
   (select ic.cost_per_base_unit_idr from public.inventory_item_costs ic where ic.tenant_id=p_tenant_id
    and ic.inventory_item_id=l.inventory_item_id and ic.effective_from<=p_effective_date
    and (ic.effective_to is null or ic.effective_to>=p_effective_date) order by ic.effective_from desc limit 1) cost_per_base_unit
  from exploded e
  join public.recipes r on r.id=e.recipe_id
  join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
  join public.inventory_items ii on ii.id=l.inventory_item_id
  where l.inventory_item_id is not null
  group by l.inventory_item_id,l.unit,ii.unit
  order by l.inventory_item_id,l.unit
 loop
  if v_item.unit<>v_item.base_unit and v_item.conversion_factor is null then raise exception 'recipe_uom_conversion_missing';end if;
  if v_item.cost_per_base_unit is null then raise exception 'inventory_cost_snapshot_missing';end if;
  v_qty:=round(v_item.required_quantity*coalesce(v_item.conversion_factor,1),3);
  v_cost:=round(v_qty*v_item.cost_per_base_unit)::bigint;v_total:=v_total+v_cost;
  v_rows:=v_rows||jsonb_build_array(jsonb_build_object('inventoryItemId',v_item.inventory_item_id,'quantity',v_qty,
   'unit',v_item.base_unit,'costIdr',v_cost,'wasteTolerancePercent',p_waste_tolerance_percent));
 end loop;
 return jsonb_build_object('recipeId',p_recipe_id,'recipeVersion',p_recipe_version,'expectedOutputQuantity',p_desired_good_quantity,
  'totalCostIdr',v_total,'ingredients',v_rows,'bomSource','tenant_recipe_bom');
end;
$recipe_cost$;
revoke all on function public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date) from public,anon,authenticated;
grant execute on function public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date) to service_role;

create or replace function public.complete_production_batch_scoped(
 p_tenant_id uuid,p_branch_id uuid,p_batch_id uuid,p_actual_good_quantity numeric,p_waste_quantity numeric,p_actual_consumptions jsonb,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_batch public.production_batches%rowtype;v_result jsonb;v_rows jsonb;v_bad integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='PRODUCTION_BRANCH_SCOPE_DENIED';end if;
 select * into v_batch from public.production_batches where id=p_batch_id and branch_id=p_branch_id for update;
 if not found then raise exception 'production_batch_not_found';end if;
 v_result:=public.erp_complete_production_batch(p_batch_id,p_actual_good_quantity,p_waste_quantity,p_actual_consumptions,p_actor_user_id);
 select count(*) filter(where pc.actual_quantity<>sm.quantity)::integer,
  coalesce(jsonb_agg(jsonb_build_object('inventoryItemId',pc.inventory_item_id,'actualQuantity',pc.actual_quantity,'stockMovementQuantity',sm.quantity,'stockMovementId',sm.id)),'[]'::jsonb)
 into v_bad,v_rows from public.production_consumptions pc join public.stock_movements sm on sm.id=pc.stock_movement_id
 where pc.batch_id=p_batch_id;
 if coalesce(v_bad,0)>0 then raise exception 'production_stock_ledger_mismatch';end if;
 return jsonb_build_object('ok',true,'status','completed','batchId',p_batch_id,'tenantId',p_tenant_id,'branchId',p_branch_id,
  'consumptions',v_rows,'consumptionCount',jsonb_array_length(v_rows));
end; $$;
revoke all on function public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid) to service_role;


-- Production prep-plan, batch-output and production-mode RPCs.
-- D04-F06/F07/F09: prep reservations, batch output and production-mode routing.
-- Depends on KITCHEN_PRODUCTION_WORKFLOWS_DRAFT.sql and MENU_RECIPE_WORKFLOWS_DRAFT.sql (tenant_recipe_scopes).alter table public.production_mode_policies add column if not exists allow_made_to_order_fallback boolean not null default false;

create or replace function public.create_production_prep_plan(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_service_date date,p_shift_id uuid,p_demand_reference text,p_items jsonb,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $prep_plan$
declare
 v_plan public.production_prep_plans%rowtype;v_item jsonb;v_recipe public.recipes%rowtype;v_bom_version integer;v_cycle boolean:=false;v_too_deep boolean:=false;v_missing_child boolean:=false;
 v_plan_item public.production_prep_plan_items%rowtype;v_ing record;v_factor numeric;v_required numeric;
 v_on_hand numeric;v_reserved numeric;v_reservation jsonb:='[]'::jsonb;v_shift public.pos_shifts%rowtype;v_fingerprint text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='PRODUCTION_BRANCH_SCOPE_DENIED';end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>100
  or length(coalesce(p_idempotency_key,''))<8 then raise exception 'prep_plan_items_required';end if;
 select * into v_shift from public.pos_shifts where id=p_shift_id and branch_id=p_branch_id and status='open' for share;
 if not found then raise exception 'prep_plan_open_shift_required';end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
  'service_date',p_service_date,'shift_id',p_shift_id,'demand_reference',p_demand_reference,'items',p_items)::text,'sha256'),'hex');
 insert into public.production_prep_plans(tenant_id,branch_id,service_date,shift_id,demand_reference,status,idempotency_key,payload_fingerprint,created_by)
 values(p_tenant_id,p_branch_id,p_service_date,p_shift_id,left(p_demand_reference,120),'planned',p_idempotency_key,v_fingerprint,p_actor_user_id)
 on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_plan;
 if not found then
  select * into v_plan from public.production_prep_plans where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key;
  if v_plan.payload_fingerprint<>v_fingerprint then raise exception using errcode='23505',message='PREP_PLAN_IDEMPOTENCY_PAYLOAD_MISMATCH';end if;
  return jsonb_build_object('planId',v_plan.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_plan.status,'ingredientReservations','[]'::jsonb,'replayed',true);
 end if;
 for v_item in select value from jsonb_array_elements(p_items) order by value->>'productId' loop
  if coalesce((v_item->>'quantity')::numeric,0)<=0 then raise exception 'prep_plan_quantity_invalid';end if;
  select r.* into v_recipe
  from public.recipes r
  join public.tenant_recipe_scopes ts on ts.recipe_id=r.id and ts.product_id=r.product_id and ts.tenant_id=p_tenant_id and ts.is_active
  join public.tenant_product_catalog tpc on tpc.tenant_id=ts.tenant_id and tpc.product_id=ts.product_id and tpc.is_active
  where r.product_id=(v_item->>'productId')::uuid and r.status='active' and r.effective_from<=p_service_date
   and (r.effective_to is null or r.effective_to>=p_service_date)
   and exists(select 1 from public.recipe_bom_versions bv where bv.tenant_id=ts.tenant_id and bv.recipe_id=ts.recipe_id
    and bv.status='active' and bv.effective_from<=p_service_date and (bv.effective_to is null or bv.effective_to>=p_service_date))
  order by r.version desc limit 1;
  if not found then raise exception 'active_tenant_recipe_bom_not_found';end if;
  select bv.version into v_bom_version from public.recipe_bom_versions bv
   where bv.tenant_id=p_tenant_id and bv.recipe_id=v_recipe.id and bv.status='active'
    and bv.effective_from<=p_service_date and (bv.effective_to is null or bv.effective_to>=p_service_date)
   order by bv.version desc limit 1;
  if not found then raise exception 'active_tenant_recipe_bom_not_found';end if;
  with recursive recipe_tree(recipe_id,bom_version,depth,path,cycle_detected) as (
   select v_recipe.id,v_bom_version,0,array[v_recipe.id]::uuid[],false
   union all
   select l.child_recipe_id,child_bom.version,e.depth+1,e.path||l.child_recipe_id,l.child_recipe_id=any(e.path)
   from recipe_tree e
   join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
   left join public.recipe_bom_versions child_bom on child_bom.tenant_id=p_tenant_id and child_bom.recipe_id=l.child_recipe_id
    and child_bom.status='active' and child_bom.effective_from<=p_service_date
    and (child_bom.effective_to is null or child_bom.effective_to>=p_service_date)
   where l.child_recipe_id is not null and not e.cycle_detected and e.depth<17
  )
  select coalesce(bool_or(cycle_detected),false),coalesce(bool_or(depth>16),false),
   coalesce(bool_or(depth>0 and bom_version is null),false)
  into v_cycle,v_too_deep,v_missing_child from recipe_tree;
  if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  if v_too_deep then raise exception using errcode='22023',message='RECIPE_BOM_DEPTH_LIMIT_EXCEEDED';end if;
  if v_missing_child then raise exception using errcode='23503',message='RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE';end if;
  insert into public.production_prep_plan_items(tenant_id,branch_id,plan_id,product_id,recipe_id,bom_version,planned_quantity)
  values(p_tenant_id,p_branch_id,v_plan.id,(v_item->>'productId')::uuid,v_recipe.id,v_bom_version,(v_item->>'quantity')::numeric)
  returning * into v_plan_item;
  for v_ing in
   with recursive expanded(recipe_id,bom_version,output_quantity,depth,path) as (
    select v_recipe.id,v_bom_version,(v_item->>'quantity')::numeric,0,array[v_recipe.id]::uuid[]
    union all
    select l.child_recipe_id,child_bom.version,
     (e.output_quantity*l.quantity/parent_recipe.yield_quantity)::numeric,e.depth+1,e.path||l.child_recipe_id
    from expanded e
    join public.recipes parent_recipe on parent_recipe.id=e.recipe_id
    join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
    join public.recipe_bom_versions child_bom on child_bom.tenant_id=p_tenant_id and child_bom.recipe_id=l.child_recipe_id
     and child_bom.status='active' and child_bom.effective_from<=p_service_date
     and (child_bom.effective_to is null or child_bom.effective_to>=p_service_date)
    where l.child_recipe_id is not null and e.depth<16 and not l.child_recipe_id=any(e.path)
   )
   select l.inventory_item_id,sum(e.output_quantity*l.quantity/r.yield_quantity)::numeric required_quantity,
    l.unit,ii.unit base_unit
   from expanded e
   join public.recipes r on r.id=e.recipe_id
   join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
   join public.inventory_items ii on ii.id=l.inventory_item_id
   where l.inventory_item_id is not null
   group by l.inventory_item_id,l.unit,ii.unit
   order by l.inventory_item_id,l.unit
  loop
   select c.factor into v_factor from public.inventory_uom_conversions c where c.tenant_id=p_tenant_id
    and c.inventory_item_id=v_ing.inventory_item_id and c.from_unit=v_ing.unit and c.to_unit=v_ing.base_unit
    and c.effective_from<=p_service_date and (c.effective_to is null or c.effective_to>=p_service_date)
    order by c.effective_from desc limit 1;
   if v_ing.unit<>v_ing.base_unit and v_factor is null then raise exception 'prep_plan_uom_conversion_missing';end if;
   v_required:=round(v_ing.required_quantity*coalesce(v_factor,1),3);
   select on_hand into v_on_hand from public.branch_inventory where branch_id=p_branch_id and inventory_item_id=v_ing.inventory_item_id for update;
   if not found then raise exception 'prep_plan_inventory_balance_missing';end if;
   select coalesce(sum(planned_quantity),0) into v_reserved from public.production_prep_plan_reservations
    where tenant_id=p_tenant_id and branch_id=p_branch_id and inventory_item_id=v_ing.inventory_item_id and status='reserved';
   if v_on_hand-v_reserved<v_required then raise exception 'prep_plan_insufficient_stock';end if;
   insert into public.production_prep_plan_reservations(tenant_id,branch_id,plan_item_id,inventory_item_id,planned_quantity,unit,status)
   values(p_tenant_id,p_branch_id,v_plan_item.id,v_ing.inventory_item_id,v_required,v_ing.base_unit,'reserved');
   v_reservation:=v_reservation||jsonb_build_array(jsonb_build_object('inventoryItemId',v_ing.inventory_item_id,'quantity',v_required,'unit',v_ing.base_unit));
  end loop;
 end loop;
 update public.production_prep_plans set status='planned',updated_at=now() where id=v_plan.id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'production_prep_plan_reserved','production_prep_plan',v_plan.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'demand_reference',p_demand_reference));
 return jsonb_build_object('planId',v_plan.id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','planned','ingredientReservations',v_reservation,'replayed',false);
end;
$prep_plan$;
revoke all on function public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text) from public,anon,authenticated;
grant execute on function public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text) to service_role;

create or replace function public.record_production_batch_output()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_tenant uuid;v_product uuid;
begin
 if new.status='completed' and old.status is distinct from 'completed' and coalesce(new.actual_good_quantity,0)>0 then
  select b.tenant_id,r.product_id into v_tenant,v_product from public.branches b join public.recipes r on r.id=new.recipe_id
   where b.id=new.branch_id;
  if v_tenant is null or v_product is null then raise exception 'production_batch_tenant_or_product_missing';end if;
  if not exists(select 1 from public.tenant_product_catalog tpc where tpc.tenant_id=v_tenant and tpc.product_id=v_product and tpc.is_active) then
   raise exception using errcode='42501',message='PRODUCTION_OUTPUT_PRODUCT_NOT_IN_TENANT_CATALOG';
  end if;
  if not exists(select 1 from public.tenant_recipe_scopes trs where trs.tenant_id=v_tenant
   and trs.recipe_id=new.recipe_id and trs.product_id=v_product and trs.is_active) then
   raise exception using errcode='42501',message='PRODUCTION_OUTPUT_RECIPE_NOT_IN_TENANT_SCOPE';
  end if;
  insert into public.production_batch_outputs(tenant_id,branch_id,batch_id,product_id,available_quantity)
  values(v_tenant,new.branch_id,new.id,v_product,new.actual_good_quantity)
  on conflict(batch_id) do nothing;
 end if;
 return new;
end; $$;
revoke all on function public.record_production_batch_output() from public,anon,authenticated;
drop trigger if exists trg_record_production_batch_output on public.production_batches;
create trigger trg_record_production_batch_output after update of status on public.production_batches
for each row execute function public.record_production_batch_output();

create or replace function public.route_production_mode(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_quantity numeric,p_order_id uuid,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_policy public.production_mode_policies%rowtype;v_output public.production_batch_outputs%rowtype;v_job public.production_jobs%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='PRODUCTION_BRANCH_SCOPE_DENIED';end if;
 if p_quantity<=0 then raise exception 'production_quantity_invalid';end if;
 if not exists(select 1 from public.tenant_product_catalog tpc where tpc.tenant_id=p_tenant_id and tpc.product_id=p_product_id and tpc.is_active) then
  raise exception using errcode='42501',message='PRODUCTION_PRODUCT_NOT_IN_TENANT_CATALOG';
 end if;
 select * into v_policy from public.production_mode_policies where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id and is_active;
 if not found then raise exception 'production_mode_policy_missing';end if;
 if v_policy.mode='made_to_order' then
  insert into public.production_jobs(tenant_id,branch_id,product_id,order_id,quantity,status,idempotency_key,created_by)
  values(p_tenant_id,p_branch_id,p_product_id,p_order_id,p_quantity,'queued',p_idempotency_key,p_actor_user_id)
  on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_job;
  if not found then select * into v_job from public.production_jobs where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key;end if;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','made_to_order','productionJobId',v_job.id,'reason','policy_made_to_order');
 end if;
 select * into v_output from public.production_batch_outputs where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id
  and available_quantity-reserved_quantity>=p_quantity order by created_at for update limit 1;
 if found then
  update public.production_batch_outputs set reserved_quantity=reserved_quantity+p_quantity,updated_at=now() where id=v_output.id;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','batch','batchId',v_output.batch_id,'reason','batch_output_reserved');
 end if;
 if v_policy.allow_made_to_order_fallback then
  insert into public.production_jobs(tenant_id,branch_id,product_id,order_id,quantity,status,idempotency_key,created_by)
  values(p_tenant_id,p_branch_id,p_product_id,p_order_id,p_quantity,'queued',p_idempotency_key,p_actor_user_id)
  on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_job;
  if not found then select * into v_job from public.production_jobs where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key;end if;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','made_to_order','productionJobId',v_job.id,'reason','batch_depleted_fallback');
 end if;
 raise exception 'batch_output_insufficient';
end; $$;
revoke all on function public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text) from public,anon,authenticated;
grant execute on function public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text) to service_role;

create or replace function public.reconcile_production_batch_ledger(p_tenant_id uuid,p_branch_id uuid,p_batch_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_rows jsonb;v_bad integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.production_batches pb join public.branches b on b.id=pb.branch_id
  where pb.id=p_batch_id and pb.branch_id=p_branch_id and b.tenant_id=p_tenant_id) then raise exception using errcode='42501',message='PRODUCTION_BATCH_SCOPE_DENIED';end if;
 select count(*) filter(where pc.actual_quantity<>sm.quantity)::integer,
  coalesce(jsonb_agg(jsonb_build_object('inventoryItemId',pc.inventory_item_id,'actualQuantity',pc.actual_quantity,
   'stockMovementQuantity',sm.quantity,'stockMovementId',sm.id)),'[]'::jsonb)
 into v_bad,v_rows from public.production_consumptions pc join public.stock_movements sm on sm.id=pc.stock_movement_id
 where pc.batch_id=p_batch_id;
 if coalesce(v_bad,0)>0 then raise exception 'production_stock_ledger_mismatch';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'ingredients',v_rows);
end; $$;
revoke all on function public.reconcile_production_batch_ledger(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.reconcile_production_batch_ledger(uuid,uuid,uuid) to service_role;


create or replace function public.route_production_mode(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_quantity numeric,p_order_id uuid,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_policy public.production_mode_policies%rowtype;v_output public.production_batch_outputs%rowtype;
 v_job public.production_jobs%rowtype;v_res public.production_batch_reservations%rowtype;v_hash text;v_replayed boolean:=false;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='PRODUCTION_BRANCH_SCOPE_DENIED';end if;
 if p_quantity is null or p_quantity<=0 or length(btrim(coalesce(p_idempotency_key,'')))<8 then raise exception using errcode='22023',message='PRODUCTION_MODE_INPUT_INVALID';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRODUCTION_PRODUCT_NOT_IN_TENANT_CATALOG';end if;
 v_hash:=encode(extensions.digest(jsonb_build_object('productId',p_product_id,'quantity',p_quantity,'orderId',p_order_id)::text,'sha256'),'hex');
 select * into v_res from public.production_batch_reservations where tenant_id=p_tenant_id and branch_id=p_branch_id
  and idempotency_key=p_idempotency_key for update;
 if found then
  if v_res.payload_fingerprint<>v_hash then raise exception using errcode='23505',message='PRODUCTION_MODE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','batch','batchId',v_res.batch_id,'reservationId',v_res.id,'replayed',true);
 end if;
 select * into v_policy from public.production_mode_policies where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id and is_active;
 if not found then raise exception using errcode='P0002',message='PRODUCTION_MODE_POLICY_MISSING';end if;
 if v_policy.mode='made_to_order' then
  insert into public.production_jobs(tenant_id,branch_id,product_id,order_id,quantity,status,idempotency_key,created_by,payload_fingerprint)
  values(p_tenant_id,p_branch_id,p_product_id,p_order_id,p_quantity,'queued',p_idempotency_key,p_actor_user_id,v_hash)
  on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_job;
  if not found then
   v_replayed:=true;select * into v_job from public.production_jobs where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
   if v_job.payload_fingerprint is distinct from v_hash then raise exception using errcode='23505',message='PRODUCTION_JOB_IDEMPOTENCY_MISMATCH';end if;
  end if;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','made_to_order','productionJobId',v_job.id,'replayed',v_replayed);
 end if;
 select * into v_output from public.production_batch_outputs where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id
  and available_quantity-reserved_quantity>=p_quantity order by created_at,id for update limit 1;
 if found then
  insert into public.production_batch_reservations(tenant_id,branch_id,output_id,batch_id,product_id,quantity,idempotency_key,payload_fingerprint,created_by)
  values(p_tenant_id,p_branch_id,v_output.id,v_output.batch_id,p_product_id,p_quantity,p_idempotency_key,v_hash,p_actor_user_id)
  on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_res;
  if not found then
   select * into v_res from public.production_batch_reservations where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
   if v_res.payload_fingerprint<>v_hash then raise exception using errcode='23505',message='PRODUCTION_MODE_IDEMPOTENCY_MISMATCH';end if;
   return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','batch','batchId',v_res.batch_id,'reservationId',v_res.id,'replayed',true);
  end if;
  update public.production_batch_outputs set reserved_quantity=reserved_quantity+p_quantity,updated_at=now() where id=v_output.id;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','batch','batchId',v_output.batch_id,'reservationId',v_res.id,'replayed',false);
 end if;
 if v_policy.allow_made_to_order_fallback then
  insert into public.production_jobs(tenant_id,branch_id,product_id,order_id,quantity,status,idempotency_key,created_by,payload_fingerprint)
  values(p_tenant_id,p_branch_id,p_product_id,p_order_id,p_quantity,'queued',p_idempotency_key,p_actor_user_id,v_hash)
  on conflict(tenant_id,branch_id,idempotency_key) do nothing returning * into v_job;
  if not found then
   v_replayed:=true;select * into v_job from public.production_jobs where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
   if v_job.payload_fingerprint is distinct from v_hash then raise exception using errcode='23505',message='PRODUCTION_JOB_IDEMPOTENCY_MISMATCH';end if;
  end if;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'mode','made_to_order','productionJobId',v_job.id,'reason','batch_depleted_fallback','replayed',v_replayed);
 end if;
 raise exception using errcode='23514',message='BATCH_OUTPUT_INSUFFICIENT';
end; $$;
revoke all on function public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text) from public,anon,authenticated;
grant execute on function public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text) to service_role;

create or replace function public.reconcile_production_batch_ledger(p_tenant_id uuid,p_branch_id uuid,p_batch_id uuid)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_rows jsonb;v_bad integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.production_batches pb join public.branches b on b.id=pb.branch_id
  where pb.id=p_batch_id and pb.branch_id=p_branch_id and b.tenant_id=p_tenant_id) then
  raise exception using errcode='42501',message='PRODUCTION_BATCH_SCOPE_DENIED';end if;
 select count(*) filter(where sm.id is null or pc.actual_quantity is distinct from sm.quantity
  or sm.branch_id<>p_branch_id or sm.inventory_item_id<>pc.inventory_item_id)::integer,
  coalesce(jsonb_agg(jsonb_build_object('inventoryItemId',pc.inventory_item_id,'actualQuantity',pc.actual_quantity,
   'stockMovementQuantity',sm.quantity,'stockMovementId',sm.id)),'[]'::jsonb)
 into v_bad,v_rows from public.production_consumptions pc left join public.stock_movements sm on sm.id=pc.stock_movement_id
 where pc.batch_id=p_batch_id;
 if coalesce(v_bad,0)>0 then raise exception using errcode='23514',message='PRODUCTION_STOCK_LEDGER_MISMATCH';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'batchId',p_batch_id,'ingredients',v_rows,'reconciled',true);
end; $$;
revoke all on function public.reconcile_production_batch_ledger(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.reconcile_production_batch_ledger(uuid,uuid,uuid) to service_role;

create or replace function public.complete_production_batch_scoped(
 p_tenant_id uuid,p_branch_id uuid,p_batch_id uuid,p_actual_good_quantity numeric,p_waste_quantity numeric,p_actual_consumptions jsonb,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_batch public.production_batches%rowtype;v_result jsonb;v_reconciled jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRODUCTION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='PRODUCTION_BRANCH_SCOPE_DENIED';end if;
 if p_actual_good_quantity<0 or p_waste_quantity<0 or coalesce(jsonb_typeof(p_actual_consumptions),'')<>'array' then
  raise exception using errcode='22023',message='PRODUCTION_COMPLETION_INPUT_INVALID';end if;
 select * into v_batch from public.production_batches where id=p_batch_id and branch_id=p_branch_id for update;
 if not found then raise exception using errcode='P0002',message='PRODUCTION_BATCH_NOT_FOUND';end if;
 if not exists(select 1 from public.recipes r join public.tenant_recipe_scopes s on s.recipe_id=r.id and s.product_id=r.product_id
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=v_batch.recipe_id and s.is_active) then
  raise exception using errcode='42501',message='PRODUCTION_RECIPE_SCOPE_DENIED';end if;
 if v_batch.status='completed' then
  v_reconciled:=public.reconcile_production_batch_ledger(p_tenant_id,p_branch_id,p_batch_id);
  return jsonb_build_object('ok',true,'status','completed','batchId',p_batch_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'replayed',true,'ledger',v_reconciled);
 end if;
 v_result:=public.erp_complete_production_batch(p_batch_id,p_actual_good_quantity,p_waste_quantity,p_actual_consumptions,p_actor_user_id);
 v_reconciled:=public.reconcile_production_batch_ledger(p_tenant_id,p_branch_id,p_batch_id);
 return jsonb_build_object('ok',true,'status','completed','batchId',p_batch_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'replayed',false,'result',v_result,'ledger',v_reconciled);
end; $$;
revoke all on function public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid) to service_role;

commit;
