-- Link KDS ticket items to the production batch responsible for their finished-good output.
alter table public.kitchen_ticket_items
  add column if not exists production_batch_id uuid;

create index if not exists kitchen_ticket_items_production_batch_idx
  on public.kitchen_ticket_items(production_batch_id)
  where production_batch_id is not null;

alter table public.kitchen_ticket_items
  drop constraint if exists kitchen_ticket_items_production_batch_fk;
alter table public.kitchen_ticket_items
  add constraint kitchen_ticket_items_production_batch_fk
  foreign key (production_batch_id)
  references public.production_batches(id) on delete restrict;

create table if not exists public.kitchen_ticket_production_link_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  ticket_item_id uuid not null references public.kitchen_ticket_items(id) on delete restrict,
  production_batch_id uuid not null references public.production_batches(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  source_event_id text not null,
  created_at timestamptz not null default now(),
  foreign key (tenant_id, branch_id) references public.branches(tenant_id,id) on delete restrict,
  unique (tenant_id, source_event_id),
  unique (ticket_item_id)
);

alter table public.kitchen_ticket_production_link_events enable row level security;
alter table public.kitchen_ticket_production_link_events force row level security;
drop policy if exists kitchen_ticket_production_link_events_service_read on public.kitchen_ticket_production_link_events;
create policy kitchen_ticket_production_link_events_service_read
  on public.kitchen_ticket_production_link_events for select to service_role using (true);
revoke all on public.kitchen_ticket_production_link_events from public, anon, authenticated, service_role;
grant select on public.kitchen_ticket_production_link_events to service_role;

create or replace function public.kitchen_guard_ticket_production_batch_link()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_batch_branch uuid;
  v_recipe_product uuid;
  v_item_tenant uuid;
  v_item_branch uuid;
  v_item_product uuid;
  v_ticket_status text;
begin
  if new.production_batch_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.production_batch_id is not null
     and old.production_batch_id is distinct from new.production_batch_id then
    raise exception using errcode='23514', message='KITCHEN_PRODUCTION_BATCH_LINK_IMMUTABLE';
  end if;

  select new.tenant_id, new.branch_id, new.product_id, t.status
    into v_item_tenant, v_item_branch, v_item_product, v_ticket_status
  from public.kitchen_tickets t
  where t.id=new.kitchen_ticket_id and t.branch_id=new.branch_id;

  if v_item_tenant is null or v_item_branch is null or v_item_product is null then
    raise exception using errcode='23514', message='KITCHEN_TICKET_ITEM_SCOPE_INVALID';
  end if;
  if v_ticket_status in ('served','cancelled') then
    raise exception using errcode='23514', message='KITCHEN_TICKET_ALREADY_CLOSED';
  end if;

  select pb.branch_id, r.product_id into v_batch_branch, v_recipe_product
  from public.production_batches pb
  join public.recipes r on r.id=pb.recipe_id
  where pb.id=new.production_batch_id
    and pb.status in ('planned','in_progress','completed');

  if not found then
    raise exception using errcode='23503', message='KITCHEN_PRODUCTION_BATCH_NOT_FOUND_OR_INACTIVE';
  end if;
  if v_batch_branch is distinct from v_item_branch or v_recipe_product is distinct from v_item_product then
    raise exception using errcode='23514', message='KITCHEN_PRODUCTION_BATCH_SCOPE_OR_PRODUCT_MISMATCH';
  end if;
  if not exists (
    select 1 from public.branches b
    join public.tenant_product_catalog tpc on tpc.tenant_id=b.tenant_id
    where b.id=v_item_branch and b.tenant_id=v_item_tenant
      and tpc.product_id=v_item_product and tpc.is_active=true and tpc.mapping_status='approved'
  ) then
    raise exception using errcode='42501', message='KITCHEN_PRODUCTION_PRODUCT_NOT_IN_TENANT_CATALOG';
  end if;
  return new;
end;
$$;

drop trigger if exists kitchen_ticket_item_production_batch_guard on public.kitchen_ticket_items;
create trigger kitchen_ticket_item_production_batch_guard
before insert or update of production_batch_id on public.kitchen_ticket_items
for each row execute function public.kitchen_guard_ticket_production_batch_link();

create or replace function public.kitchen_link_ticket_item_production_batch(
  p_ticket_item_id uuid,
  p_batch_id uuid,
  p_actor_user_id uuid,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_item public.kitchen_ticket_items%rowtype;
  v_ticket public.kitchen_tickets%rowtype;
  v_batch public.production_batches%rowtype;
  v_tenant uuid;
  v_permissions jsonb;
  v_is_owner boolean;
  v_event public.kitchen_ticket_production_link_events%rowtype;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='KITCHEN_PRODUCTION_SERVICE_ROLE_REQUIRED';
  end if;
  if p_ticket_item_id is null or p_batch_id is null or p_actor_user_id is null
     or length(coalesce(p_idempotency_key,'')) < 8 or length(p_idempotency_key)>160 then
    raise exception using errcode='22023', message='KITCHEN_PRODUCTION_LINK_INPUT_INVALID';
  end if;

  select * into v_item from public.kitchen_ticket_items
  where id=p_ticket_item_id for update;
  if not found then raise exception using errcode='P0002', message='KITCHEN_TICKET_ITEM_NOT_FOUND'; end if;

  select * into v_ticket from public.kitchen_tickets
  where id=v_item.kitchen_ticket_id and branch_id=v_item.branch_id for share;
  if not found then raise exception using errcode='23514', message='KITCHEN_TICKET_BRANCH_MISMATCH'; end if;

  select b.tenant_id into v_tenant from public.branches b
  where b.id=v_item.branch_id and b.tenant_id=v_item.tenant_id and b.status='active';
  if v_tenant is null then raise exception using errcode='42501', message='KITCHEN_TICKET_TENANT_SCOPE_DENIED'; end if;

  if not public.pos_actor_can_access_branch(p_actor_user_id,v_tenant,v_item.branch_id) then
    raise exception using errcode='42501', message='KITCHEN_PRODUCTION_BRANCH_ACCESS_DENIED';
  end if;

  select coalesce(tm.permissions,'[]'::jsonb) into v_permissions
  from public.tenant_memberships tm
  where tm.user_id=p_actor_user_id and tm.tenant_id=v_tenant and tm.status='active'
  limit 1;
  v_is_owner := exists (
    select 1 from public.admin_profiles ap
    join auth.users au on au.id=ap.user_id
    where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
      and au.raw_app_meta_data->'platform_owner'='true'::jsonb
  );
  if not v_is_owner and not coalesce((
    v_permissions @> '["production"]'::jsonb or
    v_permissions @> '["*"]'::jsonb
  ), false) then
    raise exception using errcode='42501', message='KITCHEN_PRODUCTION_PERMISSION_DENIED';
  end if;

  select * into v_batch from public.production_batches
  where id=p_batch_id and branch_id=v_item.branch_id for update;
  if not found then raise exception using errcode='42501', message='KITCHEN_PRODUCTION_BATCH_BRANCH_DENIED'; end if;

  if v_item.production_batch_id is not null then
    if v_item.production_batch_id <> p_batch_id then
      raise exception using errcode='23505', message='KITCHEN_TICKET_ITEM_ALREADY_LINKED_TO_BATCH';
    end if;
    select * into v_event from public.kitchen_ticket_production_link_events
    where ticket_item_id=v_item.id;
    return jsonb_build_object('ok',true,'ticketItemId',v_item.id,'productionBatchId',p_batch_id,
      'eventId',v_event.id,'replayed',true);
  end if;

  update public.kitchen_ticket_items
  set production_batch_id=p_batch_id
  where id=v_item.id
  returning * into v_item;

  insert into public.kitchen_ticket_production_link_events(
    tenant_id,branch_id,ticket_item_id,production_batch_id,actor_user_id,source_event_id
  ) values (
    v_tenant,v_item.branch_id,v_item.id,p_batch_id,p_actor_user_id,p_idempotency_key
  ) returning * into v_event;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'kitchen_ticket_item_linked_production_batch','kitchen_ticket_item',v_item.id::text,
    jsonb_build_object('tenant_id',v_tenant,'branch_id',v_item.branch_id,
      'ticket_id',v_item.kitchen_ticket_id,'production_batch_id',p_batch_id,
      'production_batch_status',v_batch.status,'idempotency_key',p_idempotency_key));

  return jsonb_build_object('ok',true,'ticketItemId',v_item.id,'ticketId',v_item.kitchen_ticket_id,
    'tenantId',v_tenant,'branchId',v_item.branch_id,'productionBatchId',p_batch_id,
    'productionBatchStatus',v_batch.status,'eventId',v_event.id,'replayed',false);
end;
$$;

revoke all on function public.kitchen_guard_ticket_production_batch_link() from public,anon,authenticated;
revoke all on function public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text) to service_role;
