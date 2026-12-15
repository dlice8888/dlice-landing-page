-- Bridge the immutable Finished Goods source ledger to Inventory v2.
-- Product/item/bin mappings are explicit, reviewed and unit-identical; no inferred mapping or opening balance.
begin;

create table if not exists public.finished_goods_inventory_mappings (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  product_id uuid not null,
  inventory_item_id uuid not null,
  warehouse_id uuid not null,
  bin_id uuid not null,
  base_unit text not null check(length(btrim(base_unit)) between 1 and 24),
  approved_by uuid not null references auth.users(id) on delete restrict,
  approved_at timestamptz not null default now(),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint fg_inventory_mapping_branch_fk foreign key(tenant_id,branch_id)
    references public.branches(tenant_id,id) on delete restrict,
  constraint fg_inventory_mapping_product_fk foreign key(tenant_id,product_id)
    references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
  constraint fg_inventory_mapping_item_fk foreign key(tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint fg_inventory_mapping_warehouse_fk foreign key(branch_id,warehouse_id)
    references public.warehouses(branch_id,id) on delete restrict,
  constraint fg_inventory_mapping_bin_fk foreign key(warehouse_id,bin_id)
    references public.warehouse_bins(warehouse_id,id) on delete restrict,
  constraint fg_inventory_mapping_scope_uq unique(tenant_id,branch_id,product_id)
);

create table if not exists public.finished_goods_inventory_mapping_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  product_id uuid not null,
  inventory_item_id uuid not null,
  warehouse_id uuid not null,
  bin_id uuid not null,
  base_unit text not null check(length(btrim(base_unit)) between 1 and 24),
  status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
  requested_by uuid not null references auth.users(id) on delete restrict,
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 160),
  payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  constraint fg_inventory_mapping_request_idempotency_uq unique(tenant_id,idempotency_key),
  constraint fg_inventory_mapping_request_branch_fk foreign key(tenant_id,branch_id)
    references public.branches(tenant_id,id) on delete restrict,
  constraint fg_inventory_mapping_request_product_fk foreign key(tenant_id,product_id)
    references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
  constraint fg_inventory_mapping_request_item_fk foreign key(tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint fg_inventory_mapping_request_warehouse_fk foreign key(branch_id,warehouse_id)
    references public.warehouses(branch_id,id) on delete restrict,
  constraint fg_inventory_mapping_request_bin_fk foreign key(warehouse_id,bin_id)
    references public.warehouse_bins(warehouse_id,id) on delete restrict
);

create table if not exists public.finished_goods_inventory_outbox (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  movement_id uuid not null references public.finished_goods_movements(id) on delete restrict,
  status text not null default 'pending' check(status in ('pending','posted','blocked')),
  mapping_id uuid references public.finished_goods_inventory_mappings(id) on delete restrict,
  inventory_ledger_id uuid references public.inventory_stock_ledger(id) on delete restrict,
  error_code text,
  attempts integer not null default 0 check(attempts>=0),
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  constraint fg_inventory_outbox_movement_uq unique(movement_id),
  constraint fg_inventory_outbox_branch_fk foreign key(tenant_id,branch_id)
    references public.branches(tenant_id,id) on delete restrict
);

create table if not exists public.finished_goods_inventory_mapping_events (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.finished_goods_inventory_mapping_requests(id) on delete restrict,
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  from_status text,
  to_status text not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

alter table public.finished_goods_inventory_mappings enable row level security;
alter table public.finished_goods_inventory_mappings force row level security;
alter table public.finished_goods_inventory_mapping_requests enable row level security;
alter table public.finished_goods_inventory_mapping_requests force row level security;
alter table public.finished_goods_inventory_outbox enable row level security;
alter table public.finished_goods_inventory_outbox force row level security;
alter table public.finished_goods_inventory_mapping_events enable row level security;
alter table public.finished_goods_inventory_mapping_events force row level security;

do $policies$
declare t text;
begin
 foreach t in array array['finished_goods_inventory_mappings','finished_goods_inventory_mapping_requests',
   'finished_goods_inventory_outbox','finished_goods_inventory_mapping_events'] loop
   execute format('drop policy if exists deny_direct_client_access on public.%I',t);
   execute format('create policy deny_direct_client_access on public.%I for all to anon,authenticated using(false) with check(false)',t);
   execute format('drop policy if exists service_role_only on public.%I',t);
   execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
 end loop;
end
$policies$;

revoke all on public.finished_goods_inventory_mappings,public.finished_goods_inventory_mapping_requests,
  public.finished_goods_inventory_outbox,public.finished_goods_inventory_mapping_events
  from public,anon,authenticated,service_role;
grant select on public.finished_goods_inventory_mappings,public.finished_goods_inventory_mapping_requests,
  public.finished_goods_inventory_outbox,public.finished_goods_inventory_mapping_events to service_role;

create or replace function public.finished_goods_inventory_outbox_enqueue()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare v_tenant uuid;
begin
  if new.movement_type not in ('production_output','sale') then return new; end if;
  v_tenant:=new.tenant_id;
  insert into public.finished_goods_inventory_outbox(tenant_id,branch_id,movement_id)
  values(v_tenant,new.branch_id,new.id) on conflict(movement_id) do nothing;
  return new;
end;
$function$;
drop trigger if exists finished_goods_inventory_outbox_enqueue on public.finished_goods_movements;
create trigger finished_goods_inventory_outbox_enqueue
after insert on public.finished_goods_movements
for each row execute function public.finished_goods_inventory_outbox_enqueue();

create or replace function public.finished_goods_inventory_mapping_request(
  p_tenant_id uuid,p_branch_id uuid,p_product_id uuid,p_inventory_item_id uuid,
  p_warehouse_id uuid,p_bin_id uuid,p_base_unit text,p_actor_user_id uuid,p_idempotency_key text
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_id uuid;v_hash text;v_old public.finished_goods_inventory_mapping_requests%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='FG_INVENTORY_SERVICE_ROLE_REQUIRED'; end if;
 if p_tenant_id is null or p_branch_id is null or p_product_id is null or p_inventory_item_id is null
   or p_warehouse_id is null or p_bin_id is null or p_actor_user_id is null
   or length(btrim(coalesce(p_base_unit,''))) not between 1 and 24
   or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 160 then
   raise exception using errcode='22023',message='FG_INVENTORY_MAPPING_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
   raise exception using errcode='42501',message='FG_INVENTORY_BRANCH_SCOPE_DENIED';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.tenant_id=p_tenant_id
   and tm.user_id=p_actor_user_id and tm.status='active'
   and (tm.role in ('tenant_owner','tenant_admin') or coalesce(tm.permissions,'[]'::jsonb) ? 'inventory'
     or coalesce(tm.permissions,'[]'::jsonb) ? '*')) then
   raise exception using errcode='42501',message='FG_INVENTORY_PERMISSION_REQUIRED';
 end if;
 if not exists(select 1 from public.tenant_product_catalog c where c.tenant_id=p_tenant_id
   and c.product_id=p_product_id and c.is_active)
 or not exists(select 1 from public.tenant_inventory_catalog c where c.tenant_id=p_tenant_id
   and c.inventory_item_id=p_inventory_item_id and c.is_active)
 or not exists(select 1 from public.warehouses w where w.id=p_warehouse_id and w.tenant_id=p_tenant_id
   and w.branch_id=p_branch_id and w.is_active)
 or not exists(select 1 from public.warehouse_bins b where b.id=p_bin_id and b.tenant_id=p_tenant_id
   and b.branch_id=p_branch_id and b.warehouse_id=p_warehouse_id and b.is_active)
 or not exists(select 1 from public.inventory_items i where i.id=p_inventory_item_id
   and i.is_active and i.unit=btrim(p_base_unit)) then
   raise exception using errcode='23514',message='FG_INVENTORY_MAPPING_SCOPE_OR_UNIT_INVALID';
 end if;
 v_hash:=encode(extensions.digest(jsonb_build_object('tenant',p_tenant_id,'branch',p_branch_id,
   'product',p_product_id,'item',p_inventory_item_id,'warehouse',p_warehouse_id,'bin',p_bin_id,
   'unit',btrim(p_base_unit))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||btrim(p_idempotency_key),0));
 select * into v_old from public.finished_goods_inventory_mapping_requests
 where tenant_id=p_tenant_id and idempotency_key=btrim(p_idempotency_key);
 if found then
   if v_old.payload_sha256<>v_hash then raise exception using errcode='23505',message='FG_INVENTORY_MAPPING_IDEMPOTENCY_MISMATCH'; end if;
   return jsonb_build_object('id',v_old.id,'status',v_old.status,'replayed',true);
 end if;
 insert into public.finished_goods_inventory_mapping_requests(tenant_id,branch_id,product_id,inventory_item_id,
   warehouse_id,bin_id,base_unit,requested_by,idempotency_key,payload_sha256)
 values(p_tenant_id,p_branch_id,p_product_id,p_inventory_item_id,p_warehouse_id,p_bin_id,
   btrim(p_base_unit),p_actor_user_id,btrim(p_idempotency_key),v_hash) returning id into v_id;
 insert into public.finished_goods_inventory_mapping_events(request_id,tenant_id,to_status,actor_user_id)
 values(v_id,p_tenant_id,'pending',p_actor_user_id);
 return jsonb_build_object('id',v_id,'status','pending','replayed',false);
end;
$function$;

create or replace function public.finished_goods_inventory_mapping_review(
 p_request_id uuid,p_approve boolean,p_actor_user_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_req public.finished_goods_inventory_mapping_requests%rowtype;v_mapping uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='FG_INVENTORY_SERVICE_ROLE_REQUIRED'; end if;
 select * into v_req from public.finished_goods_inventory_mapping_requests where id=p_request_id for update;
 if not found then raise exception using errcode='P0002',message='FG_INVENTORY_MAPPING_REQUEST_NOT_FOUND'; end if;
 if p_actor_user_id is null or p_actor_user_id=v_req.requested_by
   or not public.pos_actor_can_access_branch(p_actor_user_id,v_req.tenant_id,v_req.branch_id) then
   raise exception using errcode='42501',message='FG_INVENTORY_MAPPING_APPROVAL_SOD_OR_SCOPE_DENIED';
 end if;
 if v_req.status<>'pending' then raise exception using errcode='55000',message='FG_INVENTORY_MAPPING_REQUEST_NOT_PENDING'; end if;
 if p_approve then
   if not exists(select 1 from public.tenant_product_catalog c where c.tenant_id=v_req.tenant_id
       and c.product_id=v_req.product_id and c.is_active)
     or not exists(select 1 from public.tenant_inventory_catalog c where c.tenant_id=v_req.tenant_id
       and c.inventory_item_id=v_req.inventory_item_id and c.is_active)
     or not exists(select 1 from public.warehouses w where w.id=v_req.warehouse_id
       and w.tenant_id=v_req.tenant_id and w.branch_id=v_req.branch_id and w.is_active)
     or not exists(select 1 from public.warehouse_bins b where b.id=v_req.bin_id
       and b.tenant_id=v_req.tenant_id and b.branch_id=v_req.branch_id
       and b.warehouse_id=v_req.warehouse_id and b.is_active)
     or not exists(select 1 from public.inventory_items i where i.id=v_req.inventory_item_id
       and i.is_active and i.unit=v_req.base_unit) then
      raise exception using errcode='23514',message='FG_INVENTORY_MAPPING_SCOPE_OR_UNIT_NO_LONGER_VALID';
   end if;
   if exists(select 1 from public.finished_goods_inventory_mappings m where m.tenant_id=v_req.tenant_id
      and m.branch_id=v_req.branch_id and m.product_id=v_req.product_id and m.is_active) then
      raise exception using errcode='23505',message='FG_INVENTORY_MAPPING_ALREADY_ACTIVE';
   end if;
   insert into public.finished_goods_inventory_mappings(tenant_id,branch_id,product_id,inventory_item_id,
      warehouse_id,bin_id,base_unit,approved_by)
   values(v_req.tenant_id,v_req.branch_id,v_req.product_id,v_req.inventory_item_id,
      v_req.warehouse_id,v_req.bin_id,v_req.base_unit,p_actor_user_id) returning id into v_mapping;
   update public.finished_goods_inventory_mapping_requests set status='approved',reviewed_by=p_actor_user_id,reviewed_at=now()
    where id=p_request_id;
   insert into public.finished_goods_inventory_mapping_events(request_id,tenant_id,from_status,to_status,actor_user_id)
    values(p_request_id,v_req.tenant_id,'pending','approved',p_actor_user_id);
   return jsonb_build_object('request_id',p_request_id,'mapping_id',v_mapping,'status','approved');
 else
   update public.finished_goods_inventory_mapping_requests set status='rejected',reviewed_by=p_actor_user_id,reviewed_at=now()
    where id=p_request_id;
   insert into public.finished_goods_inventory_mapping_events(request_id,tenant_id,from_status,to_status,actor_user_id)
    values(p_request_id,v_req.tenant_id,'pending','rejected',p_actor_user_id);
   return jsonb_build_object('request_id',p_request_id,'status','rejected');
 end if;
end;
$function$;

create or replace function public.finished_goods_inventory_post_movement(
 p_movement_id uuid,p_actor_user_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_out public.finished_goods_inventory_outbox%rowtype;v_move public.finished_goods_movements%rowtype;
 v_map public.finished_goods_inventory_mappings%rowtype;v_qty numeric;v_type text;v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='FG_INVENTORY_SERVICE_ROLE_REQUIRED'; end if;
 select * into v_out from public.finished_goods_inventory_outbox where movement_id=p_movement_id for update;
 if not found then raise exception using errcode='P0002',message='FG_INVENTORY_OUTBOX_EVENT_NOT_FOUND'; end if;
 select * into v_move from public.finished_goods_movements where id=p_movement_id;
 if not found or not public.pos_actor_can_access_branch(p_actor_user_id,v_move.tenant_id,v_move.branch_id) then
   raise exception using errcode='42501',message='FG_INVENTORY_MOVEMENT_SCOPE_DENIED';
 end if;
 if v_out.status='posted' then return jsonb_build_object('movement_id',p_movement_id,'status','posted','replayed',true); end if;
 select * into v_map from public.finished_goods_inventory_mappings m
 where m.tenant_id=v_move.tenant_id and m.branch_id=v_move.branch_id and m.product_id=v_move.product_id and m.is_active;
 if not found then
   update public.finished_goods_inventory_outbox set status='blocked',error_code='MAPPING_REQUIRED',attempts=attempts+1
    where id=v_out.id;
   return jsonb_build_object('movement_id',p_movement_id,'status','blocked','reason','MAPPING_REQUIRED');
 end if;
 if v_move.movement_type='production_output' then v_qty:=v_move.quantity;v_type:='production_output';
 elsif v_move.movement_type='sale' then v_qty:=-v_move.quantity;v_type:='issue';
 else
   update public.finished_goods_inventory_outbox set status='blocked',error_code='UNSUPPORTED_MOVEMENT_TYPE',attempts=attempts+1
    where id=v_out.id;
   return jsonb_build_object('movement_id',p_movement_id,'status','blocked','reason','UNSUPPORTED_MOVEMENT_TYPE');
 end if;
 v_result:=public.inventory_post_stock_ledger(v_move.tenant_id,v_move.branch_id,v_map.warehouse_id,
   v_map.bin_id,v_map.inventory_item_id,'available',v_type,v_qty,v_map.base_unit,
   'finished_goods_movement',v_move.id,'finished-goods:'||v_move.id::text,p_actor_user_id);
 update public.finished_goods_inventory_outbox set status='posted',mapping_id=v_map.id,
   inventory_ledger_id=(v_result->>'id')::uuid,error_code=null,attempts=attempts+1,processed_at=now()
 where id=v_out.id;
 return jsonb_build_object('movement_id',p_movement_id,'status','posted','inventory_ledger_id',v_result->>'id',
   'replayed',coalesce((v_result->>'replayed')::boolean,false));
end;
$function$;

create or replace function public.finished_goods_inventory_outbox_reject_mutation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin raise exception using errcode='55000',message='FG_INVENTORY_OUTBOX_AUDIT_ONLY'; end;
$function$;
drop trigger if exists finished_goods_inventory_outbox_immutable on public.finished_goods_inventory_outbox;
create trigger finished_goods_inventory_outbox_immutable before delete on public.finished_goods_inventory_outbox
for each row execute function public.finished_goods_inventory_outbox_reject_mutation();

revoke all on function public.finished_goods_inventory_outbox_enqueue() from public,anon,authenticated,service_role;
revoke all on function public.finished_goods_inventory_outbox_reject_mutation() from public,anon,authenticated,service_role;
revoke all on function public.finished_goods_inventory_mapping_request(uuid,uuid,uuid,uuid,uuid,uuid,text,uuid,text)
 from public,anon,authenticated,service_role;
revoke all on function public.finished_goods_inventory_mapping_review(uuid,boolean,uuid)
 from public,anon,authenticated,service_role;
revoke all on function public.finished_goods_inventory_post_movement(uuid,uuid)
 from public,anon,authenticated,service_role;
grant execute on function public.finished_goods_inventory_mapping_request(uuid,uuid,uuid,uuid,uuid,uuid,text,uuid,text) to service_role;
grant execute on function public.finished_goods_inventory_mapping_review(uuid,boolean,uuid) to service_role;
grant execute on function public.finished_goods_inventory_post_movement(uuid,uuid) to service_role;

comment on table public.finished_goods_inventory_outbox is
 'Transactional outbox for explicit mirroring of Finished Goods output/sale movements into Inventory v2. Pending/blocked events are not inventory-posted until mapping and authorized processing succeed.';
commit;
