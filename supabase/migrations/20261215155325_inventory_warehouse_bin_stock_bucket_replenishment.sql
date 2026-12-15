-- Inventory v2 foundation: bin-addressed, bucketed, immutable stock ledger,
-- effective-dated UOM conversion and replenishment policy. No historical balances
-- are migrated or inferred here; operational adoption requires explicit opening
-- balance/reconciliation workflow and authenticated Edge orchestration.
begin;

create table if not exists public.warehouse_bins (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  warehouse_id uuid not null,
  code text not null check (code ~ '^[A-Z0-9_-]{1,40}$'),
  name text not null check (length(btrim(name)) between 1 and 120),
  bin_type text not null default 'storage'
    check (bin_type in ('storage','receiving','picking','quarantine','production','dispatch')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint warehouse_bins_tenant_branch_fk
    foreign key (tenant_id, branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint warehouse_bins_branch_warehouse_fk
    foreign key (branch_id, warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint warehouse_bins_warehouse_code_key unique (warehouse_id,code),
  constraint warehouse_bins_warehouse_id_id_key unique (warehouse_id,id)
);

create table if not exists public.inventory_stock_ledger (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  branch_id uuid not null,
  warehouse_id uuid not null,
  bin_id uuid not null,
  inventory_item_id uuid not null,
  stock_bucket text not null
    check (stock_bucket in ('available','reserved','quarantine','damaged','in_transit')),
  movement_type text not null
    check (movement_type in ('receipt','issue','adjustment','transfer_in','transfer_out','waste','production_consumption','production_output','reservation','release')),
  quantity_delta_base numeric(20,6) not null check (quantity_delta_base <> 0),
  base_unit text not null check (length(btrim(base_unit)) between 1 and 24),
  source_quantity numeric(20,6) not null check (source_quantity <> 0),
  source_unit text not null check (length(btrim(source_unit)) between 1 and 24),
  conversion_id uuid references public.inventory_uom_conversions(id) on delete restrict,
  reference_type text not null check (length(btrim(reference_type)) between 1 and 60),
  reference_id uuid,
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 160),
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint inventory_stock_ledger_tenant_item_fk
    foreign key (tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint inventory_stock_ledger_tenant_branch_fk
    foreign key (tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_stock_ledger_branch_warehouse_fk
    foreign key (branch_id,warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint inventory_stock_ledger_warehouse_bin_fk
    foreign key (warehouse_id,bin_id) references public.warehouse_bins(warehouse_id,id) on delete restrict,
  constraint inventory_stock_ledger_idempotency_key unique (tenant_id,idempotency_key)
);

create index if not exists inventory_stock_ledger_balance_idx
  on public.inventory_stock_ledger(tenant_id,branch_id,warehouse_id,bin_id,inventory_item_id,stock_bucket,created_at);
create index if not exists inventory_stock_ledger_reference_idx
  on public.inventory_stock_ledger(tenant_id,reference_type,reference_id)
  where reference_id is not null;

create table if not exists public.inventory_replenishment_policies (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  branch_id uuid not null,
  warehouse_id uuid not null,
  inventory_item_id uuid not null,
  min_quantity_base numeric(20,6) not null check (min_quantity_base >= 0),
  max_quantity_base numeric(20,6) not null check (max_quantity_base > min_quantity_base),
  reorder_quantity_base numeric(20,6) not null check (reorder_quantity_base > 0),
  lead_time_days integer not null default 0 check (lead_time_days between 0 and 365),
  is_active boolean not null default true,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint inventory_replenishment_policy_scope_fk
    foreign key (tenant_id,inventory_item_id)
    references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
  constraint inventory_replenishment_policy_branch_fk
    foreign key (tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  constraint inventory_replenishment_policy_warehouse_fk
    foreign key (branch_id,warehouse_id) references public.warehouses(branch_id,id) on delete restrict,
  constraint inventory_replenishment_policy_unique
    unique (tenant_id,warehouse_id,inventory_item_id)
);

create or replace view public.inventory_stock_balances
with (security_invoker = true) as
select tenant_id,branch_id,warehouse_id,bin_id,inventory_item_id,stock_bucket,
       base_unit,sum(quantity_delta_base)::numeric(20,6) as quantity_on_hand_base
from public.inventory_stock_ledger
group by tenant_id,branch_id,warehouse_id,bin_id,inventory_item_id,stock_bucket,base_unit;

create or replace view public.inventory_replenishment_suggestions
with (security_invoker = true) as
select p.id as policy_id,p.tenant_id,p.branch_id,p.warehouse_id,p.inventory_item_id,
       p.min_quantity_base,p.max_quantity_base,p.reorder_quantity_base,p.lead_time_days,
       coalesce(sum(b.quantity_on_hand_base) filter (where b.stock_bucket='available'),0)::numeric(20,6) as available_quantity_base,
       case when coalesce(sum(b.quantity_on_hand_base) filter (where b.stock_bucket='available'),0) <= p.min_quantity_base
         then greatest(p.reorder_quantity_base,
           p.max_quantity_base-coalesce(sum(b.quantity_on_hand_base) filter (where b.stock_bucket='available'),0))
         else 0 end::numeric(20,6) as suggested_replenishment_quantity_base
from public.inventory_replenishment_policies p
left join public.inventory_stock_balances b
  on b.tenant_id=p.tenant_id and b.branch_id=p.branch_id
 and b.warehouse_id=p.warehouse_id and b.inventory_item_id=p.inventory_item_id
where p.is_active
group by p.id,p.tenant_id,p.branch_id,p.warehouse_id,p.inventory_item_id,
         p.min_quantity_base,p.max_quantity_base,p.reorder_quantity_base,p.lead_time_days;

alter table public.warehouse_bins enable row level security;
alter table public.warehouse_bins force row level security;
alter table public.inventory_stock_ledger enable row level security;
alter table public.inventory_stock_ledger force row level security;
alter table public.inventory_replenishment_policies enable row level security;
alter table public.inventory_replenishment_policies force row level security;

drop policy if exists deny_direct_client_access on public.warehouse_bins;
create policy deny_direct_client_access on public.warehouse_bins
  for all to anon,authenticated using (false) with check (false);
drop policy if exists service_role_only on public.warehouse_bins;
create policy service_role_only on public.warehouse_bins
  for all to service_role using (true) with check (true);

drop policy if exists deny_direct_client_access on public.inventory_stock_ledger;
create policy deny_direct_client_access on public.inventory_stock_ledger
  for all to anon,authenticated using (false) with check (false);
drop policy if exists service_role_only on public.inventory_stock_ledger;
create policy service_role_only on public.inventory_stock_ledger
  for all to service_role using (true) with check (true);

drop policy if exists deny_direct_client_access on public.inventory_replenishment_policies;
create policy deny_direct_client_access on public.inventory_replenishment_policies
  for all to anon,authenticated using (false) with check (false);
drop policy if exists service_role_only on public.inventory_replenishment_policies;
create policy service_role_only on public.inventory_replenishment_policies
  for all to service_role using (true) with check (true);

create or replace function public.inventory_stock_ledger_reject_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  raise exception using errcode='55000',message='INVENTORY_STOCK_LEDGER_APPEND_ONLY';
end;
$function$;

drop trigger if exists inventory_stock_ledger_append_only on public.inventory_stock_ledger;
create trigger inventory_stock_ledger_append_only
before update or delete on public.inventory_stock_ledger
for each row execute function public.inventory_stock_ledger_reject_mutation();

revoke all on function public.inventory_stock_ledger_reject_mutation() from public,anon,authenticated,service_role;
revoke all on public.warehouse_bins,public.inventory_stock_ledger,public.inventory_replenishment_policies,
  public.inventory_stock_balances,public.inventory_replenishment_suggestions from public,anon,authenticated;
revoke insert,update,delete,truncate,references,trigger on public.inventory_stock_ledger from service_role;
grant all on public.warehouse_bins,public.inventory_replenishment_policies to service_role;
grant select on public.inventory_stock_ledger,public.inventory_stock_balances,public.inventory_replenishment_suggestions to service_role;

create or replace function public.inventory_post_stock_ledger(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_warehouse_id uuid,
  p_bin_id uuid,
  p_inventory_item_id uuid,
  p_stock_bucket text,
  p_movement_type text,
  p_quantity numeric,
  p_unit text,
  p_reference_type text,
  p_reference_id uuid,
  p_idempotency_key text,
  p_actor_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_base_unit text;
  v_factor numeric := 1;
  v_conversion_id uuid;
  v_delta numeric(20,6);
  v_balance numeric(20,6);
  v_fingerprint text;
  v_existing public.inventory_stock_ledger%rowtype;
  v_id uuid;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_branch_id is null or p_warehouse_id is null or p_bin_id is null
     or p_inventory_item_id is null or p_actor_user_id is null
     or p_quantity is null or p_quantity=0
     or p_unit is null or length(btrim(p_unit)) not between 1 and 24
     or p_stock_bucket not in ('available','reserved','quarantine','damaged','in_transit')
     or p_movement_type not in ('receipt','issue','adjustment','transfer_in','transfer_out','waste','production_consumption','production_output','reservation','release')
     or p_reference_type is null or length(btrim(p_reference_type)) not between 1 and 60
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160 then
    raise exception using errcode='22023',message='INVENTORY_LEDGER_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_BRANCH_SCOPE_DENIED';
  end if;
  if not exists(select 1 from public.warehouses w
    where w.id=p_warehouse_id and w.branch_id=p_branch_id and w.tenant_id=p_tenant_id and w.is_active)
    or not exists(select 1 from public.warehouse_bins b
    where b.id=p_bin_id and b.warehouse_id=p_warehouse_id and b.branch_id=p_branch_id
      and b.tenant_id=p_tenant_id and b.is_active) then
    raise exception using errcode='42501',message='INVENTORY_WAREHOUSE_BIN_SCOPE_DENIED';
  end if;
  select i.unit into v_base_unit
  from public.inventory_items i
  join public.tenant_inventory_catalog c on c.inventory_item_id=i.id
  where i.id=p_inventory_item_id and c.tenant_id=p_tenant_id and c.is_active;
  if not found then
    raise exception using errcode='42501',message='INVENTORY_ITEM_NOT_MAPPED_TO_TENANT';
  end if;
  if p_unit <> v_base_unit then
    select c.factor,c.id into v_factor,v_conversion_id
    from public.inventory_uom_conversions c
    where c.tenant_id=p_tenant_id and c.inventory_item_id=p_inventory_item_id
      and c.from_unit=p_unit and c.to_unit=v_base_unit and c.approved_by is not null
      and c.effective_from<=current_date and (c.effective_to is null or c.effective_to>=current_date)
    order by c.effective_from desc,c.created_at desc limit 1;
    if not found then
      raise exception using errcode='22023',message='INVENTORY_UOM_CONVERSION_NOT_APPROVED_OR_EFFECTIVE';
    end if;
  end if;
  v_delta := (p_quantity*v_factor)::numeric(20,6);
  v_fingerprint := encode(extensions.digest(jsonb_build_object(
    'tenant',p_tenant_id,'branch',p_branch_id,'warehouse',p_warehouse_id,'bin',p_bin_id,
    'item',p_inventory_item_id,'bucket',p_stock_bucket,'movement',p_movement_type,
    'quantity',p_quantity,'unit',p_unit,'reference_type',p_reference_type,'reference_id',p_reference_id
  )::text,'sha256'),'hex');

  perform pg_advisory_xact_lock(hashtextextended(concat_ws(':',p_tenant_id,p_warehouse_id,p_bin_id,
    p_inventory_item_id,p_stock_bucket),0));
  select * into v_existing from public.inventory_stock_ledger
  where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
  if found then
    if v_existing.payload_sha256<>v_fingerprint then
      raise exception using errcode='23505',message='INVENTORY_LEDGER_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('id',v_existing.id,'replayed',true,
      'quantityDeltaBase',v_existing.quantity_delta_base,'baseUnit',v_existing.base_unit);
  end if;
  select coalesce(sum(l.quantity_delta_base),0)::numeric(20,6) into v_balance
  from public.inventory_stock_ledger l
  where l.tenant_id=p_tenant_id and l.branch_id=p_branch_id and l.warehouse_id=p_warehouse_id
    and l.bin_id=p_bin_id and l.inventory_item_id=p_inventory_item_id and l.stock_bucket=p_stock_bucket;
  if v_balance+v_delta<0 then
    raise exception using errcode='23514',message='INVENTORY_STOCK_BUCKET_INSUFFICIENT';
  end if;
  insert into public.inventory_stock_ledger(
    tenant_id,branch_id,warehouse_id,bin_id,inventory_item_id,stock_bucket,movement_type,
    quantity_delta_base,base_unit,source_quantity,source_unit,conversion_id,
    reference_type,reference_id,idempotency_key,payload_sha256,created_by
  ) values (
    p_tenant_id,p_branch_id,p_warehouse_id,p_bin_id,p_inventory_item_id,p_stock_bucket,p_movement_type,
    v_delta,v_base_unit,p_quantity,p_unit,v_conversion_id,
    btrim(p_reference_type),p_reference_id,btrim(p_idempotency_key),v_fingerprint,p_actor_user_id
  ) returning id into v_id;
  return jsonb_build_object('id',v_id,'replayed',false,
    'quantityDeltaBase',v_delta,'baseUnit',v_base_unit,'balanceBefore',v_balance,'balanceAfter',v_balance+v_delta);
end;
$function$;

revoke all on function public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)
  from public,anon,authenticated,service_role;
grant execute on function public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)
  to service_role;

comment on column public.inventory_uom_conversions.factor is
  'Approved conversion multiplier: one from_unit equals factor to_unit base units.';
comment on table public.inventory_stock_ledger is
  'Append-only bin-addressed stock ledger. quantity_delta_base is signed in inventory_items.unit; never edit/delete posted events.';
comment on view public.inventory_stock_balances is
  'Derived balances from immutable ledger events; no stored balance is maintained.';
comment on view public.inventory_replenishment_suggestions is
  'Advisory replenishment quantities only; procurement creation requires a separate authorized workflow.';

commit;
