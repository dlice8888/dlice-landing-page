-- Replenishment suggestions become auditable requests, not automatic purchase orders.
begin;

create table if not exists public.inventory_replenishment_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  warehouse_id uuid not null,
  policy_id uuid not null references public.inventory_replenishment_policies(id) on delete restrict,
  inventory_item_id uuid not null,
  requested_quantity_base numeric(20,6) not null check(requested_quantity_base>0),
  available_quantity_base numeric(20,6) not null check(available_quantity_base>=0),
  min_quantity_base numeric(20,6) not null check(min_quantity_base>=0),
  max_quantity_base numeric(20,6) not null check(max_quantity_base>min_quantity_base),
  reorder_quantity_base numeric(20,6) not null check(reorder_quantity_base>0),
  base_unit text not null check(length(btrim(base_unit)) between 1 and 24),
  lead_time_days integer not null check(lead_time_days between 0 and 365),
  status text not null default 'requested'
    check(status in ('requested','procurement_review','converted','cancelled')),
  requested_by uuid not null references auth.users(id) on delete restrict,
  requested_at timestamptz not null default now(),
  idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 160),
  payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inventory_replenishment_request_idempotency_uq unique(tenant_id,idempotency_key),
  constraint inventory_replenishment_request_branch_fk
    foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_replenishment_request_warehouse_fk
    foreign key(branch_id,warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint inventory_replenishment_request_item_fk
    foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);

create unique index if not exists inventory_replenishment_one_open_request_per_policy
  on public.inventory_replenishment_requests(tenant_id,policy_id)
  where status in ('requested','procurement_review');

create table if not exists public.inventory_replenishment_request_events (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.inventory_replenishment_requests(id) on delete restrict,
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  from_status text,
  to_status text not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_note text,
  created_at timestamptz not null default now()
);

alter table public.inventory_replenishment_requests enable row level security;
alter table public.inventory_replenishment_requests force row level security;
alter table public.inventory_replenishment_request_events enable row level security;
alter table public.inventory_replenishment_request_events force row level security;

drop policy if exists deny_direct_client_access on public.inventory_replenishment_requests;
create policy deny_direct_client_access on public.inventory_replenishment_requests
  for all to anon,authenticated using(false) with check(false);
drop policy if exists service_role_only on public.inventory_replenishment_requests;
create policy service_role_only on public.inventory_replenishment_requests
  for all to service_role using(true) with check(true);
drop policy if exists deny_direct_client_access on public.inventory_replenishment_request_events;
create policy deny_direct_client_access on public.inventory_replenishment_request_events
  for all to anon,authenticated using(false) with check(false);
drop policy if exists service_role_only on public.inventory_replenishment_request_events;
create policy service_role_only on public.inventory_replenishment_request_events
  for all to service_role using(true) with check(true);

create or replace function public.inventory_replenishment_events_reject_mutation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
  raise exception using errcode='55000',message='INVENTORY_REPLENISHMENT_EVENTS_APPEND_ONLY';
end;
$function$;
drop trigger if exists inventory_replenishment_events_append_only on public.inventory_replenishment_request_events;
create trigger inventory_replenishment_events_append_only
before update or delete on public.inventory_replenishment_request_events
for each row execute function public.inventory_replenishment_events_reject_mutation();

revoke all on public.inventory_replenishment_requests,public.inventory_replenishment_request_events
  from public,anon,authenticated,service_role;
grant select on public.inventory_replenishment_requests,public.inventory_replenishment_request_events to service_role;
revoke all on function public.inventory_replenishment_events_reject_mutation() from public,anon,authenticated,service_role;

create or replace function public.inventory_create_replenishment_request(
  p_tenant_id uuid,p_branch_id uuid,p_policy_id uuid,p_actor_user_id uuid,
  p_idempotency_key text,p_notes text default null
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_suggestion record;
  v_unit text;
  v_fingerprint text;
  v_existing public.inventory_replenishment_requests%rowtype;
  v_request_id uuid;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_branch_id is null or p_policy_id is null or p_actor_user_id is null
    or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160 then
    raise exception using errcode='22023',message='INVENTORY_REPLENISHMENT_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_BRANCH_SCOPE_DENIED';
  end if;
  if not exists(select 1 from public.tenant_memberships tm
    where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id and tm.status='active'
      and (tm.role in ('tenant_owner','tenant_admin')
        or coalesce(tm.permissions,'[]'::jsonb) ? 'inventory'
        or coalesce(tm.permissions,'[]'::jsonb) ? '*')) then
    raise exception using errcode='42501',message='INVENTORY_PERMISSION_REQUIRED';
  end if;

  select s.* into v_suggestion
  from public.inventory_replenishment_suggestions s
  where s.policy_id=p_policy_id and s.tenant_id=p_tenant_id and s.branch_id=p_branch_id
    and s.suggested_replenishment_quantity_base>0;
  if not found then
    raise exception using errcode='23514',message='INVENTORY_REPLENISHMENT_NOT_REQUIRED_OR_POLICY_NOT_FOUND';
  end if;
  select i.unit into v_unit from public.inventory_items i
  where i.id=v_suggestion.inventory_item_id and i.is_active;
  if not found then raise exception using errcode='23503',message='INVENTORY_ITEM_NOT_FOUND_OR_INACTIVE'; end if;

  v_fingerprint:=encode(extensions.digest(jsonb_build_object(
    'tenant',p_tenant_id,'branch',p_branch_id,'policy',p_policy_id,
    'suggested_quantity',v_suggestion.suggested_replenishment_quantity_base,
    'available_quantity',v_suggestion.available_quantity_base,
    'unit',v_unit,'notes',nullif(left(btrim(coalesce(p_notes,'')),500),'')
  )::text,'sha256'),'hex');
  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||btrim(p_idempotency_key),0));
  select * into v_existing from public.inventory_replenishment_requests
  where tenant_id=p_tenant_id and idempotency_key=btrim(p_idempotency_key);
  if found then
    if v_existing.payload_sha256<>v_fingerprint then
      raise exception using errcode='23505',message='INVENTORY_REPLENISHMENT_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('id',v_existing.id,'status',v_existing.status,'replayed',true);
  end if;
  if exists(select 1 from public.inventory_replenishment_requests r
    where r.tenant_id=p_tenant_id and r.policy_id=p_policy_id
      and r.status in ('requested','procurement_review')) then
    raise exception using errcode='23505',message='INVENTORY_REPLENISHMENT_OPEN_REQUEST_EXISTS';
  end if;
  insert into public.inventory_replenishment_requests(
    tenant_id,branch_id,warehouse_id,policy_id,inventory_item_id,
    requested_quantity_base,available_quantity_base,min_quantity_base,max_quantity_base,
    reorder_quantity_base,base_unit,lead_time_days,requested_by,idempotency_key,payload_sha256,notes
  ) values (
    p_tenant_id,p_branch_id,v_suggestion.warehouse_id,v_suggestion.policy_id,v_suggestion.inventory_item_id,
    v_suggestion.suggested_replenishment_quantity_base,v_suggestion.available_quantity_base,
    v_suggestion.min_quantity_base,v_suggestion.max_quantity_base,v_suggestion.reorder_quantity_base,
    v_unit,v_suggestion.lead_time_days,p_actor_user_id,btrim(p_idempotency_key),v_fingerprint,
    nullif(left(btrim(coalesce(p_notes,'')),500),'')
  ) returning id into v_request_id;
  insert into public.inventory_replenishment_request_events(
    request_id,tenant_id,from_status,to_status,actor_user_id,event_note
  ) values(v_request_id,p_tenant_id,null,'requested',p_actor_user_id,nullif(left(btrim(coalesce(p_notes,'')),500),''));
  return jsonb_build_object('id',v_request_id,'status','requested','quantity',v_suggestion.suggested_replenishment_quantity_base,
    'unit',v_unit,'replayed',false);
end;
$function$;

revoke all on function public.inventory_create_replenishment_request(uuid,uuid,uuid,uuid,text,text)
  from public,anon,authenticated,service_role;
grant execute on function public.inventory_create_replenishment_request(uuid,uuid,uuid,uuid,text,text) to service_role;

comment on table public.inventory_replenishment_requests is
  'Audited request generated from a live replenishment suggestion. It is not a purchase requisition or PO; procurement must review and price it.';
commit;
