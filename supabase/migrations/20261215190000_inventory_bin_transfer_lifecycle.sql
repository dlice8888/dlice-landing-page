-- Cross-branch, bin-addressed inventory transfer lifecycle.
-- All quantity changes are immutable Inventory v2 ledger events. Transfers are
-- full-quantity only; partial receipt/discrepancy handling requires a separate
-- controlled exception workflow and is deliberately not inferred here.
begin;

create table if not exists public.inventory_bin_transfers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  transfer_number text not null,
  source_branch_id uuid not null,
  source_warehouse_id uuid not null,
  source_bin_id uuid not null,
  destination_branch_id uuid not null,
  destination_warehouse_id uuid not null,
  destination_bin_id uuid not null,
  status text not null default 'draft'
    check (status in ('draft','approved','picked','shipped','received','reconciled','rejected','cancelled')),
  requested_by uuid not null references auth.users(id) on delete restrict,
  requested_at timestamptz not null default now(),
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  shipped_by uuid references auth.users(id) on delete restrict,
  shipped_at timestamptz,
  received_by uuid references auth.users(id) on delete restrict,
  received_at timestamptz,
  reconciled_by uuid references auth.users(id) on delete restrict,
  reconciled_at timestamptz,
  idempotency_key text not null,
  payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inventory_bin_transfer_number_uq unique(tenant_id,transfer_number),
  constraint inventory_bin_transfer_idempotency_uq unique(tenant_id,idempotency_key),
  constraint inventory_bin_transfer_source_branch_fk
    foreign key(tenant_id,source_branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_bin_transfer_destination_branch_fk
    foreign key(tenant_id,destination_branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_bin_transfer_source_warehouse_fk
    foreign key(source_branch_id,source_warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint inventory_bin_transfer_destination_warehouse_fk
    foreign key(destination_branch_id,destination_warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint inventory_bin_transfer_source_bin_fk
    foreign key(source_warehouse_id,source_bin_id) references public.warehouse_bins(warehouse_id,id) on delete restrict,
  constraint inventory_bin_transfer_destination_bin_fk
    foreign key(destination_warehouse_id,destination_bin_id) references public.warehouse_bins(warehouse_id,id) on delete restrict,
  constraint inventory_bin_transfer_distinct_scope check (
    source_branch_id<>destination_branch_id
    or source_warehouse_id<>destination_warehouse_id
    or source_bin_id<>destination_bin_id
  )
);

create table if not exists public.inventory_bin_transfer_items (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.inventory_bin_transfers(id) on delete restrict,
  tenant_id uuid not null,
  inventory_item_id uuid not null,
  quantity numeric(20,6) not null check(quantity>0),
  unit text not null check(length(btrim(unit)) between 1 and 24),
  created_at timestamptz not null default now(),
  constraint inventory_bin_transfer_item_scope_fk
    foreign key(tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint inventory_bin_transfer_item_unique unique(transfer_id,inventory_item_id)
);

create table if not exists public.inventory_bin_transfer_events (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.inventory_bin_transfers(id) on delete restrict,
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  from_status text,
  to_status text not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_note text,
  created_at timestamptz not null default now()
);

alter table public.inventory_bin_transfers enable row level security;
alter table public.inventory_bin_transfers force row level security;
alter table public.inventory_bin_transfer_items enable row level security;
alter table public.inventory_bin_transfer_items force row level security;
alter table public.inventory_bin_transfer_events enable row level security;
alter table public.inventory_bin_transfer_events force row level security;

drop policy if exists deny_direct_client_access on public.inventory_bin_transfers;
create policy deny_direct_client_access on public.inventory_bin_transfers
  for all to anon,authenticated using(false) with check(false);
drop policy if exists service_role_only on public.inventory_bin_transfers;
create policy service_role_only on public.inventory_bin_transfers
  for all to service_role using(true) with check(true);
drop policy if exists deny_direct_client_access on public.inventory_bin_transfer_items;
create policy deny_direct_client_access on public.inventory_bin_transfer_items
  for all to anon,authenticated using(false) with check(false);
drop policy if exists service_role_only on public.inventory_bin_transfer_items;
create policy service_role_only on public.inventory_bin_transfer_items
  for all to service_role using(true) with check(true);
drop policy if exists deny_direct_client_access on public.inventory_bin_transfer_events;
create policy deny_direct_client_access on public.inventory_bin_transfer_events
  for all to anon,authenticated using(false) with check(false);
drop policy if exists service_role_only on public.inventory_bin_transfer_events;
create policy service_role_only on public.inventory_bin_transfer_events
  for all to service_role using(true) with check(true);

create or replace function public.inventory_bin_transfer_events_reject_mutation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
  raise exception using errcode='55000',message='INVENTORY_TRANSFER_EVENTS_APPEND_ONLY';
end;
$function$;
drop trigger if exists inventory_bin_transfer_events_append_only on public.inventory_bin_transfer_events;
create trigger inventory_bin_transfer_events_append_only
before update or delete on public.inventory_bin_transfer_events
for each row execute function public.inventory_bin_transfer_events_reject_mutation();

revoke all on public.inventory_bin_transfers,public.inventory_bin_transfer_items,public.inventory_bin_transfer_events
  from public,anon,authenticated,service_role;
grant select on public.inventory_bin_transfers,public.inventory_bin_transfer_items,public.inventory_bin_transfer_events
  to service_role;
revoke all on function public.inventory_bin_transfer_events_reject_mutation() from public,anon,authenticated,service_role;

create or replace function public.inventory_create_bin_transfer(
  p_tenant_id uuid,p_source_branch_id uuid,p_source_warehouse_id uuid,p_source_bin_id uuid,
  p_destination_branch_id uuid,p_destination_warehouse_id uuid,p_destination_bin_id uuid,
  p_transfer_number text,p_items jsonb,p_actor_user_id uuid,p_idempotency_key text,p_notes text default null
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_id uuid;
  v_item jsonb;
  v_item_id uuid;
  v_qty numeric;
  v_unit text;
  v_fingerprint text;
  v_existing public.inventory_bin_transfers%rowtype;
  v_count integer:=0;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_source_branch_id is null or p_source_warehouse_id is null or p_source_bin_id is null
    or p_destination_branch_id is null or p_destination_warehouse_id is null or p_destination_bin_id is null
    or p_actor_user_id is null or p_transfer_number is null or length(btrim(p_transfer_number)) not between 1 and 80
    or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160
    or p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0
    or jsonb_array_length(p_items)>500
    or (p_source_branch_id=p_destination_branch_id and p_source_warehouse_id=p_destination_warehouse_id
      and p_source_bin_id=p_destination_bin_id) then
    raise exception using errcode='22023',message='INVENTORY_TRANSFER_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_source_branch_id)
    or not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_destination_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_TRANSFER_BRANCH_SCOPE_DENIED';
  end if;
  if not exists(select 1 from public.warehouses w where w.id=p_source_warehouse_id
    and w.tenant_id=p_tenant_id and w.branch_id=p_source_branch_id and w.is_active)
    or not exists(select 1 from public.warehouse_bins b where b.id=p_source_bin_id
    and b.tenant_id=p_tenant_id and b.branch_id=p_source_branch_id and b.warehouse_id=p_source_warehouse_id and b.is_active)
    or not exists(select 1 from public.warehouses w where w.id=p_destination_warehouse_id
    and w.tenant_id=p_tenant_id and w.branch_id=p_destination_branch_id and w.is_active)
    or not exists(select 1 from public.warehouse_bins b where b.id=p_destination_bin_id
    and b.tenant_id=p_tenant_id and b.branch_id=p_destination_branch_id and b.warehouse_id=p_destination_warehouse_id and b.is_active) then
    raise exception using errcode='42501',message='INVENTORY_TRANSFER_WAREHOUSE_BIN_SCOPE_DENIED';
  end if;
  v_fingerprint:=encode(extensions.digest(jsonb_build_object(
    'tenant',p_tenant_id,'source_branch',p_source_branch_id,'source_warehouse',p_source_warehouse_id,
    'source_bin',p_source_bin_id,'destination_branch',p_destination_branch_id,
    'destination_warehouse',p_destination_warehouse_id,'destination_bin',p_destination_bin_id,
    'transfer_number',p_transfer_number,'items',p_items
  )::text,'sha256'),'hex');
  select * into v_existing from public.inventory_bin_transfers
    where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
  if found then
    if v_existing.payload_sha256<>v_fingerprint then
      raise exception using errcode='23505',message='INVENTORY_TRANSFER_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('id',v_existing.id,'status',v_existing.status,'replayed',true);
  end if;
  insert into public.inventory_bin_transfers(
    tenant_id,transfer_number,source_branch_id,source_warehouse_id,source_bin_id,
    destination_branch_id,destination_warehouse_id,destination_bin_id,
    requested_by,idempotency_key,payload_sha256,notes
  ) values (
    p_tenant_id,btrim(p_transfer_number),p_source_branch_id,p_source_warehouse_id,p_source_bin_id,
    p_destination_branch_id,p_destination_warehouse_id,p_destination_bin_id,
    p_actor_user_id,btrim(p_idempotency_key),v_fingerprint,nullif(btrim(p_notes),'')
  ) returning id into v_id;
  for v_item in select value from jsonb_array_elements(p_items) loop
    begin
      v_item_id:=(v_item->>'inventory_item_id')::uuid;
      v_qty:=(v_item->>'quantity')::numeric;
    exception when others then
      raise exception using errcode='22023',message='INVENTORY_TRANSFER_ITEM_INVALID';
    end;
    v_unit:=btrim(coalesce(v_item->>'unit',''));
    if v_item_id is null or v_qty is null or v_qty<=0 or v_qty>100000000
      or length(v_unit) not between 1 and 24
      or not exists(select 1 from public.tenant_inventory_catalog c
        where c.tenant_id=p_tenant_id and c.inventory_item_id=v_item_id and c.is_active) then
      raise exception using errcode='22023',message='INVENTORY_TRANSFER_ITEM_INVALID';
    end if;
    insert into public.inventory_bin_transfer_items(transfer_id,tenant_id,inventory_item_id,quantity,unit)
      values(v_id,p_tenant_id,v_item_id,v_qty,v_unit);
    v_count:=v_count+1;
  end loop;
  if v_count<>jsonb_array_length(p_items) then
    raise exception using errcode='23505',message='INVENTORY_TRANSFER_DUPLICATE_ITEMS';
  end if;
  insert into public.inventory_bin_transfer_events(transfer_id,tenant_id,from_status,to_status,actor_user_id)
    values(v_id,p_tenant_id,null,'draft',p_actor_user_id);
  return jsonb_build_object('id',v_id,'status','draft','item_count',v_count,'replayed',false);
end;
$function$;

create or replace function public.inventory_transition_bin_transfer(
  p_transfer_id uuid,p_action text,p_actor_user_id uuid,p_note text default null
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_transfer public.inventory_bin_transfers%rowtype;
  v_item record;
  v_next text;
  v_ref text;
  v_result jsonb;
  v_count integer:=0;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  select * into v_transfer from public.inventory_bin_transfers where id=p_transfer_id for update;
  if not found then raise exception using errcode='P0002',message='INVENTORY_TRANSFER_NOT_FOUND'; end if;
  if p_actor_user_id is null
    or not public.pos_actor_can_access_branch(p_actor_user_id,v_transfer.tenant_id,v_transfer.source_branch_id)
    or not public.pos_actor_can_access_branch(p_actor_user_id,v_transfer.tenant_id,v_transfer.destination_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_TRANSFER_BRANCH_SCOPE_DENIED';
  end if;
  if p_action='approve' then v_next:='approved';
  elsif p_action='pick' then v_next:='picked';
  elsif p_action='ship' then v_next:='shipped';
  elsif p_action='receive' then v_next:='received';
  elsif p_action='reconcile' then v_next:='reconciled';
  else
    raise exception using errcode='22023',message='INVENTORY_TRANSFER_ACTION_INVALID';
  end if;
  if exists(select 1 from public.inventory_bin_transfer_events e
    where e.transfer_id=p_transfer_id and e.to_status=v_next) then
    return jsonb_build_object('id',p_transfer_id,'status',v_transfer.status,'replayed',true);
  end if;
  if not ((p_action='approve' and v_transfer.status='draft')
    or (p_action='pick' and v_transfer.status='approved')
    or (p_action='ship' and v_transfer.status='picked')
    or (p_action='receive' and v_transfer.status='shipped')
    or (p_action='reconcile' and v_transfer.status='received')) then
    raise exception using errcode='55000',message='INVENTORY_TRANSFER_INVALID_STATE_TRANSITION';
  end if;
  if p_action='approve' and p_actor_user_id=v_transfer.requested_by then
    raise exception using errcode='42501',message='INVENTORY_TRANSFER_APPROVAL_SOD_DENIED';
  end if;

  for v_item in select * from public.inventory_bin_transfer_items
    where transfer_id=p_transfer_id order by inventory_item_id
  loop
    if p_action='approve' then
      v_ref:='transfer:'||p_transfer_id::text||':reserve:';
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.source_branch_id,
        v_transfer.source_warehouse_id,v_transfer.source_bin_id,v_item.inventory_item_id,
        'available','reservation',-v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':available',p_actor_user_id);
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.source_branch_id,
        v_transfer.source_warehouse_id,v_transfer.source_bin_id,v_item.inventory_item_id,
        'reserved','reservation',v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':reserved',p_actor_user_id);
    elsif p_action='ship' then
      v_ref:='transfer:'||p_transfer_id::text||':ship:';
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.source_branch_id,
        v_transfer.source_warehouse_id,v_transfer.source_bin_id,v_item.inventory_item_id,
        'reserved','transfer_out',-v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':reserved',p_actor_user_id);
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.source_branch_id,
        v_transfer.source_warehouse_id,v_transfer.source_bin_id,v_item.inventory_item_id,
        'in_transit','transfer_in',v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':in_transit',p_actor_user_id);
    elsif p_action='receive' then
      v_ref:='transfer:'||p_transfer_id::text||':receive:';
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.source_branch_id,
        v_transfer.source_warehouse_id,v_transfer.source_bin_id,v_item.inventory_item_id,
        'in_transit','transfer_out',-v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':in_transit',p_actor_user_id);
      v_result:=public.inventory_post_stock_ledger(v_transfer.tenant_id,v_transfer.destination_branch_id,
        v_transfer.destination_warehouse_id,v_transfer.destination_bin_id,v_item.inventory_item_id,
        'available','transfer_in',v_item.quantity,v_item.unit,'inventory_transfer',p_transfer_id,
        v_ref||v_item.inventory_item_id::text||':available',p_actor_user_id);
    end if;
    v_count:=v_count+1;
  end loop;

  update public.inventory_bin_transfers set status=v_next,updated_at=now(),
    approved_by=case when p_action='approve' then p_actor_user_id else approved_by end,
    approved_at=case when p_action='approve' then now() else approved_at end,
    shipped_by=case when p_action='ship' then p_actor_user_id else shipped_by end,
    shipped_at=case when p_action='ship' then now() else shipped_at end,
    received_by=case when p_action='receive' then p_actor_user_id else received_by end,
    received_at=case when p_action='receive' then now() else received_at end,
    reconciled_by=case when p_action='reconcile' then p_actor_user_id else reconciled_by end,
    reconciled_at=case when p_action='reconcile' then now() else reconciled_at end
  where id=p_transfer_id;
  insert into public.inventory_bin_transfer_events(transfer_id,tenant_id,from_status,to_status,actor_user_id,event_note)
    values(p_transfer_id,v_transfer.tenant_id,v_transfer.status,v_next,p_actor_user_id,nullif(btrim(p_note),'' ));
  return jsonb_build_object('id',p_transfer_id,'status',v_next,'items_processed',v_count,'replayed',false);
end;
$function$;

revoke all on function public.inventory_create_bin_transfer(uuid,uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)
  from public,anon,authenticated,service_role;
revoke all on function public.inventory_transition_bin_transfer(uuid,text,uuid,text)
  from public,anon,authenticated,service_role;
grant execute on function public.inventory_create_bin_transfer(uuid,uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)
  to service_role;
grant execute on function public.inventory_transition_bin_transfer(uuid,text,uuid,text)
  to service_role;

comment on table public.inventory_bin_transfers is
  'Cross-branch bin transfer state machine. Approval reserves stock; shipment moves it to in_transit; receipt posts destination availability.';
comment on table public.inventory_bin_transfer_events is
  'Append-only transfer lifecycle audit events.';
commit;
