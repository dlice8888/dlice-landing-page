-- Inventory UOM conversion request and independent approval lifecycle.
-- Direct writes to inventory_uom_conversions remain unavailable to application roles.
begin;

create table if not exists public.inventory_uom_conversion_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  inventory_item_id uuid not null,
  from_unit text not null check (length(btrim(from_unit)) between 1 and 24),
  to_unit text not null check (length(btrim(to_unit)) between 1 and 24),
  factor numeric(20,10) not null check (factor > 0 and factor < 1000000000),
  effective_from date not null,
  effective_to date,
  status text not null default 'pending' check (status in ('pending','approved','rejected','cancelled')),
  requested_by uuid not null references auth.users(id) on delete restrict,
  requested_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  review_note text,
  conversion_id uuid references public.inventory_uom_conversions(id) on delete restrict,
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 160),
  payload_fingerprint text not null check (payload_fingerprint ~ '^[0-9a-f]{64}$'),
  constraint inventory_uom_request_branch_fk
    foreign key (tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_uom_request_item_fk
    foreign key (tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint inventory_uom_request_dates_check
    check (effective_to is null or effective_to >= effective_from),
  constraint inventory_uom_request_units_differ
    check (lower(from_unit) <> lower(to_unit)),
  constraint inventory_uom_request_idempotency unique (tenant_id,idempotency_key),
  constraint inventory_uom_request_review_state check (
    (status='pending' and reviewed_by is null and reviewed_at is null and conversion_id is null)
    or (status='approved' and reviewed_by is not null and reviewed_at is not null and conversion_id is not null)
    or (status in ('rejected','cancelled') and reviewed_by is not null and reviewed_at is not null)
  )
);

create index if not exists inventory_uom_requests_scope_status_idx
  on public.inventory_uom_conversion_requests(tenant_id,branch_id,status,requested_at desc);

create table if not exists public.inventory_uom_conversion_request_events (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.inventory_uom_conversion_requests(id) on delete restrict,
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  event_type text not null check (event_type in ('requested','approved','rejected','cancelled')),
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.inventory_uom_conversion_requests enable row level security;
alter table public.inventory_uom_conversion_requests force row level security;
alter table public.inventory_uom_conversion_request_events enable row level security;
alter table public.inventory_uom_conversion_request_events force row level security;

drop policy if exists deny_direct_client_access on public.inventory_uom_conversion_requests;
create policy deny_direct_client_access on public.inventory_uom_conversion_requests
  for all to anon,authenticated using (false) with check (false);
drop policy if exists service_role_only on public.inventory_uom_conversion_requests;
create policy service_role_only on public.inventory_uom_conversion_requests
  for all to service_role using (true) with check (true);
drop policy if exists deny_direct_client_access on public.inventory_uom_conversion_request_events;
create policy deny_direct_client_access on public.inventory_uom_conversion_request_events
  for all to anon,authenticated using (false) with check (false);
drop policy if exists service_role_only on public.inventory_uom_conversion_request_events;
create policy service_role_only on public.inventory_uom_conversion_request_events
  for all to service_role using (true) with check (true);

create or replace function public.inventory_uom_request_conversion(
  p_tenant_id uuid, p_branch_id uuid, p_inventory_item_id uuid,
  p_from_unit text, p_to_unit text, p_factor numeric,
  p_effective_from date, p_effective_to date,
  p_actor_user_id uuid, p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path = ''
as $function$
declare
  v_id uuid;
  v_existing public.inventory_uom_conversion_requests%rowtype;
  v_fingerprint text;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_branch_id is null or p_inventory_item_id is null or p_actor_user_id is null
     or p_from_unit is null or length(btrim(p_from_unit)) not between 1 and 24
     or p_to_unit is null or length(btrim(p_to_unit)) not between 1 and 24
     or lower(btrim(p_from_unit))=lower(btrim(p_to_unit))
     or p_factor is null or p_factor<=0 or p_factor>=1000000000
     or p_effective_from is null or (p_effective_to is not null and p_effective_to<p_effective_from)
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160 then
    raise exception using errcode='22023',message='INVENTORY_UOM_REQUEST_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_UOM_BRANCH_SCOPE_DENIED';
  end if;
  if not exists(select 1 from public.tenant_inventory_catalog c
    where c.tenant_id=p_tenant_id and c.inventory_item_id=p_inventory_item_id and c.is_active) then
    raise exception using errcode='42501',message='INVENTORY_UOM_ITEM_NOT_MAPPED';
  end if;
  v_fingerprint:=encode(extensions.digest(jsonb_build_object(
    'tenant',p_tenant_id,'branch',p_branch_id,'item',p_inventory_item_id,
    'from',lower(btrim(p_from_unit)),'to',lower(btrim(p_to_unit)),'factor',p_factor,
    'effective_from',p_effective_from,'effective_to',p_effective_to
  )::text,'sha256'),'hex');
  select * into v_existing from public.inventory_uom_conversion_requests
    where tenant_id=p_tenant_id and idempotency_key=btrim(p_idempotency_key) for update;
  if found then
    if v_existing.payload_fingerprint<>v_fingerprint then
      raise exception using errcode='23505',message='INVENTORY_UOM_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('id',v_existing.id,'status',v_existing.status,'replayed',true);
  end if;
  insert into public.inventory_uom_conversion_requests(
    tenant_id,branch_id,inventory_item_id,from_unit,to_unit,factor,
    effective_from,effective_to,requested_by,idempotency_key,payload_fingerprint
  ) values (
    p_tenant_id,p_branch_id,p_inventory_item_id,btrim(p_from_unit),btrim(p_to_unit),p_factor,
    p_effective_from,p_effective_to,p_actor_user_id,btrim(p_idempotency_key),v_fingerprint
  ) returning id into v_id;
  insert into public.inventory_uom_conversion_request_events(request_id,tenant_id,event_type,actor_user_id,event_payload)
  values(v_id,p_tenant_id,'requested',p_actor_user_id,jsonb_build_object(
    'inventory_item_id',p_inventory_item_id,'from_unit',btrim(p_from_unit),'to_unit',btrim(p_to_unit),
    'factor',p_factor,'effective_from',p_effective_from,'effective_to',p_effective_to
  ));
  return jsonb_build_object('id',v_id,'status','pending','replayed',false);
end;
$function$;

create or replace function public.inventory_uom_review_conversion(
  p_request_id uuid, p_approver_user_id uuid, p_decision text, p_review_note text default null
) returns jsonb
language plpgsql security definer set search_path = ''
as $function$
declare
  v_request public.inventory_uom_conversion_requests%rowtype;
  v_conversion_id uuid;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_request_id is null or p_approver_user_id is null or p_decision not in ('approve','reject') then
    raise exception using errcode='22023',message='INVENTORY_UOM_REVIEW_INPUT_INVALID';
  end if;
  select * into v_request from public.inventory_uom_conversion_requests
    where id=p_request_id for update;
  if not found then
    raise exception using errcode='P0002',message='INVENTORY_UOM_REQUEST_NOT_FOUND';
  end if;
  if v_request.status<>'pending' then
    raise exception using errcode='55000',message='INVENTORY_UOM_REQUEST_NOT_PENDING';
  end if;
  if p_approver_user_id=v_request.requested_by
     or not public.pos_actor_can_access_branch(p_approver_user_id,v_request.tenant_id,v_request.branch_id) then
    raise exception using errcode='42501',message='INVENTORY_UOM_APPROVAL_SOD_OR_SCOPE_DENIED';
  end if;
  if p_decision='reject' then
    update public.inventory_uom_conversion_requests set status='rejected',reviewed_by=p_approver_user_id,
      reviewed_at=now(),review_note=nullif(left(btrim(coalesce(p_review_note,'')),1000),'')
    where id=p_request_id;
    insert into public.inventory_uom_conversion_request_events(request_id,tenant_id,event_type,actor_user_id,event_payload)
    values(p_request_id,v_request.tenant_id,'rejected',p_approver_user_id,
      jsonb_build_object('review_note',nullif(left(btrim(coalesce(p_review_note,'')),1000),'')));
    return jsonb_build_object('id',p_request_id,'status','rejected','replayed',false);
  end if;

  perform pg_advisory_xact_lock(hashtextextended(concat_ws(':',v_request.tenant_id,
    v_request.inventory_item_id,lower(v_request.from_unit),lower(v_request.to_unit)),0));
  if exists(select 1 from public.inventory_uom_conversions c
    where c.tenant_id=v_request.tenant_id and c.inventory_item_id=v_request.inventory_item_id
      and lower(c.from_unit)=lower(v_request.from_unit) and lower(c.to_unit)=lower(v_request.to_unit)
      and daterange(c.effective_from,coalesce(c.effective_to,'infinity'::date),'[]')
        && daterange(v_request.effective_from,coalesce(v_request.effective_to,'infinity'::date),'[]')) then
    raise exception using errcode='23P01',message='INVENTORY_UOM_EFFECTIVE_DATE_OVERLAP';
  end if;
  insert into public.inventory_uom_conversions(
    tenant_id,inventory_item_id,from_unit,to_unit,factor,effective_from,effective_to,approved_by
  ) values (
    v_request.tenant_id,v_request.inventory_item_id,v_request.from_unit,v_request.to_unit,
    v_request.factor,v_request.effective_from,v_request.effective_to,p_approver_user_id
  ) returning id into v_conversion_id;
  update public.inventory_uom_conversion_requests set status='approved',reviewed_by=p_approver_user_id,
    reviewed_at=now(),review_note=nullif(left(btrim(coalesce(p_review_note,'')),1000),''),
    conversion_id=v_conversion_id where id=p_request_id;
  insert into public.inventory_uom_conversion_request_events(request_id,tenant_id,event_type,actor_user_id,event_payload)
  values(p_request_id,v_request.tenant_id,'approved',p_approver_user_id,
    jsonb_build_object('conversion_id',v_conversion_id,'review_note',nullif(left(btrim(coalesce(p_review_note,'')),1000),'')));
  return jsonb_build_object('id',p_request_id,'status','approved','conversion_id',v_conversion_id,'replayed',false);
end;
$function$;

create or replace function public.inventory_uom_request_event_reject_mutation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
  raise exception using errcode='55000',message='INVENTORY_UOM_REQUEST_EVENTS_APPEND_ONLY';
end;
$function$;
drop trigger if exists inventory_uom_request_events_append_only on public.inventory_uom_conversion_request_events;
create trigger inventory_uom_request_events_append_only
before update or delete on public.inventory_uom_conversion_request_events
for each row execute function public.inventory_uom_request_event_reject_mutation();

revoke all on function public.inventory_uom_request_conversion(uuid,uuid,uuid,text,text,numeric,date,date,uuid,text)
  from public,anon,authenticated,service_role;
revoke all on function public.inventory_uom_review_conversion(uuid,uuid,text,text)
  from public,anon,authenticated,service_role;
revoke all on function public.inventory_uom_request_event_reject_mutation() from public,anon,authenticated,service_role;
grant execute on function public.inventory_uom_request_conversion(uuid,uuid,uuid,text,text,numeric,date,date,uuid,text) to service_role;
grant execute on function public.inventory_uom_review_conversion(uuid,uuid,text,text) to service_role;

revoke all on public.inventory_uom_conversion_requests,public.inventory_uom_conversion_request_events from public,anon,authenticated;
grant select,insert,update on public.inventory_uom_conversion_requests to service_role;
grant select,insert on public.inventory_uom_conversion_request_events to service_role;
revoke update,delete,truncate,references,trigger on public.inventory_uom_conversion_request_events from service_role;
-- Conversion rows may only be inserted by the SECURITY DEFINER approval RPC.
revoke insert,update,delete,truncate,references,trigger on public.inventory_uom_conversions from service_role;

commit;
