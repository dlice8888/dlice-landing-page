-- Inventory v2 stocktake lifecycle: bin/bucket-scoped snapshot, UOM-aware count,
-- independent approval, stale-snapshot protection, and idempotent ledger variance.
-- Legacy stock count RPCs remain intact for existing callers; v2 is explicit opt-in.
begin;

alter table public.stock_counts
  add column if not exists tenant_id uuid references public.tenants(id) on delete restrict,
  add column if not exists warehouse_id uuid references public.warehouses(id) on delete restrict,
  add column if not exists bin_id uuid references public.warehouse_bins(id) on delete restrict,
  add column if not exists stock_bucket text,
  add column if not exists expected_ledger_at timestamptz,
  add column if not exists approved_by uuid references auth.users(id) on delete restrict,
  add column if not exists approved_at timestamptz;

alter table public.stock_counts
  add constraint stock_counts_v2_bucket_check
  check (stock_bucket is null or stock_bucket in ('available','reserved','quarantine','damaged','in_transit'));

alter table public.stock_count_items
  add column if not exists counted_unit text,
  add column if not exists expected_quantity_base numeric(20,6),
  add column if not exists counted_quantity_base numeric(20,6),
  add column if not exists conversion_id uuid references public.inventory_uom_conversions(id) on delete restrict,
  add column if not exists variance_quantity_base numeric(20,6),
  add column if not exists counted_at timestamptz;

create index if not exists stock_counts_v2_scope_idx
  on public.stock_counts(tenant_id,branch_id,warehouse_id,bin_id,status)
  where tenant_id is not null;

create or replace function public.inventory_create_stock_count_v2(
  p_count_number text,
  p_tenant_id uuid,
  p_branch_id uuid,
  p_warehouse_id uuid,
  p_bin_id uuid,
  p_stock_bucket text,
  p_items jsonb,
  p_actor_user_id uuid,
  p_idempotency_key text,
  p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid;
  v_status text;
  v_existing_fingerprint text;
  v_fingerprint text;
  v_item jsonb;
  v_item_id uuid;
  v_base_unit text;
  v_expected numeric(20,6);
  v_count integer := 0;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_count_number is null or length(btrim(p_count_number)) not between 1 and 80
     or p_tenant_id is null or p_branch_id is null or p_warehouse_id is null or p_bin_id is null
     or p_actor_user_id is null
     or p_stock_bucket not in ('available','reserved','quarantine','damaged','in_transit')
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160
     or p_items is null or jsonb_typeof(p_items)<>'array'
     or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>1000 then
    raise exception using errcode='22023',message='INVENTORY_STOCK_COUNT_INPUT_INVALID';
  end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='INVENTORY_BRANCH_SCOPE_DENIED';
  end if;
  if not exists(select 1 from public.warehouses w where w.id=p_warehouse_id
    and w.tenant_id=p_tenant_id and w.branch_id=p_branch_id and w.is_active)
    or not exists(select 1 from public.warehouse_bins b where b.id=p_bin_id
    and b.tenant_id=p_tenant_id and b.branch_id=p_branch_id and b.warehouse_id=p_warehouse_id and b.is_active) then
    raise exception using errcode='42501',message='INVENTORY_WAREHOUSE_BIN_SCOPE_DENIED';
  end if;
  v_fingerprint := encode(extensions.digest(jsonb_build_object(
    'count',p_count_number,'tenant',p_tenant_id,'branch',p_branch_id,'warehouse',p_warehouse_id,
    'bin',p_bin_id,'bucket',p_stock_bucket,'items',p_items
  )::text,'sha256'),'hex');
  select id,status,payload_fingerprint into v_id,v_status,v_existing_fingerprint
  from public.stock_counts where idempotency_key=p_idempotency_key for update;
  if found then
    if v_existing_fingerprint<>v_fingerprint then
      raise exception using errcode='23505',message='INVENTORY_STOCK_COUNT_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('id',v_id,'status',v_status,'replayed',true);
  end if;
  insert into public.stock_counts(
    count_number,branch_id,idempotency_key,payload_fingerprint,notes,counted_by,
    tenant_id,warehouse_id,bin_id,stock_bucket,expected_ledger_at
  ) values (
    btrim(p_count_number),p_branch_id,btrim(p_idempotency_key),v_fingerprint,nullif(btrim(p_notes),''),
    p_actor_user_id,p_tenant_id,p_warehouse_id,p_bin_id,p_stock_bucket,now()
  ) returning id into v_id;

  for v_item in select value from jsonb_array_elements(p_items) loop
    begin v_item_id := (v_item->>'inventory_item_id')::uuid;
    exception when others then raise exception using errcode='22023',message='INVENTORY_STOCK_COUNT_ITEM_ID_INVALID'; end;
    select i.unit into v_base_unit
    from public.inventory_items i
    join public.tenant_inventory_catalog c on c.inventory_item_id=i.id
    where i.id=v_item_id and i.is_active and c.tenant_id=p_tenant_id and c.is_active;
    if not found then
      raise exception using errcode='42501',message='INVENTORY_ITEM_NOT_MAPPED_TO_TENANT';
    end if;
    -- Serialize the snapshot against ledger posting for this exact bin/item/bucket.
    perform pg_advisory_xact_lock(hashtextextended(concat_ws(':',p_tenant_id,p_warehouse_id,p_bin_id,v_item_id,p_stock_bucket),0));
    select coalesce(sum(b.quantity_on_hand_base),0)::numeric(20,6) into v_expected
    from public.inventory_stock_balances b
    where b.tenant_id=p_tenant_id and b.branch_id=p_branch_id and b.warehouse_id=p_warehouse_id
      and b.bin_id=p_bin_id and b.inventory_item_id=v_item_id and b.stock_bucket=p_stock_bucket;
    insert into public.stock_count_items(stock_count_id,inventory_item_id,expected_quantity,expected_quantity_base)
    values(v_id,v_item_id,v_expected,v_expected);
    v_count:=v_count+1;
  end loop;
  if v_count<>jsonb_array_length(p_items) then
    raise exception using errcode='23505',message='INVENTORY_STOCK_COUNT_DUPLICATE_ITEMS';
  end if;
  update public.stock_counts set expected_ledger_at=clock_timestamp() where id=v_id;
  return jsonb_build_object('id',v_id,'status','draft','item_count',v_count,'replayed',false);
end;
$function$;

create or replace function public.inventory_update_stock_count_item_v2(
  p_count_id uuid,
  p_item_id uuid,
  p_counted_quantity numeric,
  p_counted_unit text,
  p_actor_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count public.stock_counts%rowtype;
  v_base_unit text;
  v_factor numeric:=1;
  v_conversion_id uuid;
  v_base_quantity numeric(20,6);
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_counted_quantity is null or p_counted_quantity<0 or p_counted_quantity>100000000
     or p_counted_unit is null or length(btrim(p_counted_unit)) not between 1 and 24 then
    raise exception using errcode='22023',message='INVENTORY_STOCK_COUNT_QUANTITY_INVALID';
  end if;
  select * into v_count from public.stock_counts where id=p_count_id for update;
  if not found or v_count.tenant_id is null then
    raise exception using errcode='P0002',message='INVENTORY_STOCK_COUNT_V2_NOT_FOUND';
  end if;
  if v_count.status<>'draft' then
    raise exception using errcode='55000',message='INVENTORY_STOCK_COUNT_NOT_DRAFT';
  end if;
  if v_count.counted_by is distinct from p_actor_user_id
     or not public.pos_actor_can_access_branch(p_actor_user_id,v_count.tenant_id,v_count.branch_id) then
    raise exception using errcode='42501',message='INVENTORY_STOCK_COUNT_ACTOR_SCOPE_DENIED';
  end if;
  select i.unit into v_base_unit from public.inventory_items i
  where i.id=(select sci.inventory_item_id from public.stock_count_items sci
    where sci.id=p_item_id and sci.stock_count_id=p_count_id);
  if not found then
    raise exception using errcode='P0002',message='INVENTORY_STOCK_COUNT_ITEM_NOT_FOUND';
  end if;
  if p_counted_unit<>v_base_unit then
    select c.factor,c.id into v_factor,v_conversion_id
    from public.inventory_uom_conversions c
    where c.tenant_id=v_count.tenant_id
      and c.inventory_item_id=(select sci.inventory_item_id from public.stock_count_items sci where sci.id=p_item_id)
      and c.from_unit=p_counted_unit and c.to_unit=v_base_unit
      and c.approved_by is not null and c.effective_from<=current_date
      and (c.effective_to is null or c.effective_to>=current_date)
    order by c.effective_from desc,c.created_at desc limit 1;
    if not found then
      raise exception using errcode='22023',message='INVENTORY_UOM_CONVERSION_NOT_APPROVED_OR_EFFECTIVE';
    end if;
  end if;
  v_base_quantity:=(p_counted_quantity*v_factor)::numeric(20,6);
  update public.stock_count_items set counted_quantity=p_counted_quantity,counted_unit=btrim(p_counted_unit),
    counted_quantity_base=v_base_quantity,conversion_id=v_conversion_id,counted_at=now(),updated_at=now()
  where id=p_item_id and stock_count_id=p_count_id;
  return jsonb_build_object('item_id',p_item_id,'counted_quantity_base',v_base_quantity,'base_unit',v_base_unit);
end;
$function$;

create or replace function public.inventory_post_stock_count_v2(
  p_count_id uuid,
  p_approver_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count public.stock_counts%rowtype;
  v_item record;
  v_current numeric(20,6);
  v_delta numeric(20,6);
  v_base_unit text;
  v_posted integer:=0;
  v_result jsonb;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='INVENTORY_SERVICE_ROLE_REQUIRED';
  end if;
  select * into v_count from public.stock_counts where id=p_count_id for update;
  if not found or v_count.tenant_id is null then
    raise exception using errcode='P0002',message='INVENTORY_STOCK_COUNT_V2_NOT_FOUND';
  end if;
  if v_count.status='posted' then
    return jsonb_build_object('id',p_count_id,'status','posted','replayed',true);
  end if;
  if v_count.status<>'draft' then
    raise exception using errcode='55000',message='INVENTORY_STOCK_COUNT_NOT_DRAFT';
  end if;
  if p_approver_user_id is null or p_approver_user_id=v_count.counted_by
     or not public.pos_actor_can_access_branch(p_approver_user_id,v_count.tenant_id,v_count.branch_id) then
    raise exception using errcode='42501',message='INVENTORY_STOCK_COUNT_APPROVAL_SOD_DENIED';
  end if;
  if exists(select 1 from public.stock_count_items sci
    where sci.stock_count_id=p_count_id and sci.counted_quantity_base is null) then
    raise exception using errcode='23514',message='INVENTORY_STOCK_COUNT_ITEMS_INCOMPLETE';
  end if;
  for v_item in
    select sci.inventory_item_id,sci.expected_quantity_base,sci.counted_quantity_base
    from public.stock_count_items sci where sci.stock_count_id=p_count_id order by sci.inventory_item_id
  loop
    -- Hold the same advisory lock as inventory_post_stock_ledger through commit.
    perform pg_advisory_xact_lock(hashtextextended(concat_ws(':',v_count.tenant_id,v_count.warehouse_id,
      v_count.bin_id,v_item.inventory_item_id,v_count.stock_bucket),0));
    if exists(select 1 from public.inventory_stock_ledger l
      where l.tenant_id=v_count.tenant_id and l.branch_id=v_count.branch_id
        and l.warehouse_id=v_count.warehouse_id and l.bin_id=v_count.bin_id
        and l.inventory_item_id=v_item.inventory_item_id and l.stock_bucket=v_count.stock_bucket
        and l.created_at>v_count.expected_ledger_at) then
      raise exception using errcode='40001',message='INVENTORY_STOCK_COUNT_STALE_SNAPSHOT_RECOUNT_REQUIRED';
    end if;
    select coalesce(sum(b.quantity_on_hand_base),0)::numeric(20,6) into v_current
    from public.inventory_stock_balances b
    where b.tenant_id=v_count.tenant_id and b.branch_id=v_count.branch_id
      and b.warehouse_id=v_count.warehouse_id and b.bin_id=v_count.bin_id
      and b.inventory_item_id=v_item.inventory_item_id and b.stock_bucket=v_count.stock_bucket;
    if v_current<>v_item.expected_quantity_base then
      raise exception using errcode='40001',message='INVENTORY_STOCK_COUNT_STALE_SNAPSHOT_RECOUNT_REQUIRED';
    end if;
    v_delta:=(v_item.counted_quantity_base-v_current)::numeric(20,6);
    if v_delta<>0 then
      select i.unit into v_base_unit from public.inventory_items i where i.id=v_item.inventory_item_id;
      v_result:=public.inventory_post_stock_ledger(
        v_count.tenant_id,v_count.branch_id,v_count.warehouse_id,v_count.bin_id,
        v_item.inventory_item_id,v_count.stock_bucket,'adjustment',v_delta,v_base_unit,
        'stock_count',p_count_id,
        'stock-count:'||p_count_id::text||':'||v_item.inventory_item_id::text,
        p_approver_user_id
      );
    end if;
    update public.stock_count_items set variance_quantity_base=v_delta where stock_count_id=p_count_id
      and inventory_item_id=v_item.inventory_item_id;
    v_posted:=v_posted+1;
  end loop;
  update public.stock_counts set status='posted',posted_by=p_approver_user_id,posted_at=now(),
    approved_by=p_approver_user_id,approved_at=now(),updated_at=now()
  where id=p_count_id;
  return jsonb_build_object('id',p_count_id,'status','posted','items_posted',v_posted,'replayed',false);
end;
$function$;

revoke all on function public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)
  from public,anon,authenticated,service_role;
revoke all on function public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)
  from public,anon,authenticated,service_role;
revoke all on function public.inventory_post_stock_count_v2(uuid,uuid)
  from public,anon,authenticated,service_role;
grant execute on function public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text) to service_role;
grant execute on function public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid) to service_role;
grant execute on function public.inventory_post_stock_count_v2(uuid,uuid) to service_role;

comment on function public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)
  is 'Creates a bin/bucket-scoped immutable-ledger stocktake with an expected balance snapshot.';
comment on function public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)
  is 'Records a physical count in source UOM and converts using an approved effective tenant/item conversion.';
comment on function public.inventory_post_stock_count_v2(uuid,uuid)
  is 'Posts approved stocktake variance to Inventory v2 ledger; enforces independent approver and stale snapshot protection.';

commit;
