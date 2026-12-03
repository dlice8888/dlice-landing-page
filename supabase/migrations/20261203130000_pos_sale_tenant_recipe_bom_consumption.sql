-- POS stock consumption uses a tenant-scoped, effective-dated BOM only after the Owner-controlled tenant readiness gate is enabled.
-- The sale row, recipe snapshot, branch inventory decrement and stock movements commit atomically.
create table if not exists public.pos_sale_recipe_snapshots (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 sale_item_id uuid not null unique references public.pos_sale_items(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,
 recipe_id uuid not null references public.recipes(id) on delete restrict,
 recipe_version integer not null check(recipe_version>0),
 bom_version integer not null check(bom_version>0),
 effective_date date not null,
 sale_quantity integer not null check(sale_quantity>0),
 bom_snapshot jsonb not null,
 payload_sha256 text not null check(payload_sha256 ~ '^[a-f0-9]{64}$'),
 created_at timestamptz not null default now()
);

create index if not exists pos_sale_recipe_snapshots_tenant_branch_created_idx
 on public.pos_sale_recipe_snapshots(tenant_id,branch_id,created_at desc);

alter table public.pos_sale_recipe_snapshots enable row level security;
drop policy if exists pos_sale_recipe_snapshots_service_role_only on public.pos_sale_recipe_snapshots;
create policy pos_sale_recipe_snapshots_service_role_only
 on public.pos_sale_recipe_snapshots for all to anon,authenticated
 using(false) with check(false);
revoke all on public.pos_sale_recipe_snapshots from anon,authenticated;
grant select,insert on public.pos_sale_recipe_snapshots to service_role;

create or replace function public.reject_pos_sale_recipe_snapshot_mutation()
returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'pos_sale_recipe_snapshot_immutable' using errcode='55000';
end;
$$;
revoke all on function public.reject_pos_sale_recipe_snapshot_mutation() from public,anon,authenticated,service_role;
drop trigger if exists pos_sale_recipe_snapshots_immutable on public.pos_sale_recipe_snapshots;
create trigger pos_sale_recipe_snapshots_immutable
before update or delete on public.pos_sale_recipe_snapshots
for each row execute function public.reject_pos_sale_recipe_snapshot_mutation();

create or replace function public.set_tenant_recipe_bom_enforcement_atomic(
 p_tenant_id uuid,
 p_actor_user_id uuid,
 p_enabled boolean,
 p_reason text
) returns jsonb
language plpgsql
security invoker
set search_path=''
as $tenant_bom$
declare
 v_settings jsonb;
 v_old_value boolean;
 v_new_settings jsonb;
begin
 if coalesce(auth.jwt()->>'role','') <> 'service_role' then
  raise exception 'tenant_recipe_bom_enforcement_service_role_required' using errcode='42501';
 end if;
 if length(btrim(coalesce(p_reason,'')))<8 then
  raise exception 'tenant_recipe_bom_enforcement_reason_required';
 end if;
 if not exists (
  select 1
  from public.admin_profiles ap
  join auth.users au on au.id=ap.user_id
  where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb
 ) then
  raise exception 'platform_owner_required' using errcode='42501';
 end if;

 select t.settings into v_settings
 from public.tenants t where t.id=p_tenant_id for update;
 if not found then raise exception 'tenant_not_found'; end if;
 v_settings := coalesce(v_settings,'{}'::jsonb);
 if v_settings ? 'features' and jsonb_typeof(v_settings->'features')<>'object' then
  raise exception 'tenant_features_settings_invalid';
 end if;
 v_old_value := coalesce(v_settings->'features'->>'tenant_recipe_bom_enabled'='true',false);

 if p_enabled and not v_old_value then
  if exists (
   select 1
   from public.branch_product_availability bpa
   join public.branches b on b.id=bpa.branch_id
   join public.products p on p.id=bpa.product_id and p.stock_tracking_enabled=true
   where b.tenant_id=p_tenant_id and bpa.is_available=true
     and (bpa.starts_at is null or bpa.starts_at<=now())
     and (bpa.ends_at is null or bpa.ends_at>now())
     and not exists (
      select 1
      from public.tenant_product_catalog tpc
      join public.tenant_recipe_scopes trs
        on trs.tenant_id=tpc.tenant_id and trs.product_id=tpc.product_id and trs.is_active=true
      join public.recipes r on r.id=trs.recipe_id and r.product_id=tpc.product_id
        and r.status='active' and r.effective_from<=current_date
        and (r.effective_to is null or r.effective_to>=current_date)
      join public.recipe_bom_versions bv on bv.tenant_id=trs.tenant_id and bv.recipe_id=trs.recipe_id
        and bv.status='active' and bv.effective_from<=current_date
        and (bv.effective_to is null or bv.effective_to>=current_date)
      where tpc.tenant_id=p_tenant_id and tpc.product_id=p.id
        and tpc.is_active=true and tpc.mapping_status='approved'
        and not exists (
         select 1 from public.recipe_bom_lines l
         where l.tenant_id=bv.tenant_id and l.recipe_id=bv.recipe_id and l.version=bv.version
           and l.inventory_item_id is not null
           and not exists (
            select 1 from public.tenant_inventory_catalog tic
            where tic.tenant_id=p_tenant_id and tic.inventory_item_id=l.inventory_item_id and tic.is_active=true
           )
        )
        and not exists (
         select 1 from public.recipe_bom_lines l
         join public.inventory_items ii on ii.id=l.inventory_item_id
         where l.tenant_id=bv.tenant_id and l.recipe_id=bv.recipe_id and l.version=bv.version
           and l.inventory_item_id is not null and l.unit<>ii.unit
           and not exists (
            select 1 from public.inventory_uom_conversions cv
            where cv.tenant_id=p_tenant_id and cv.inventory_item_id=l.inventory_item_id
              and cv.from_unit=l.unit and cv.to_unit=ii.unit and cv.approved_by is not null
              and cv.effective_from<=current_date
              and (cv.effective_to is null or cv.effective_to>=current_date)
           )
        )
     )
  ) then
   raise exception 'tenant_recipe_bom_setup_incomplete' using errcode='23514';
  end if;
 end if;

 if jsonb_typeof(v_settings->'features') is distinct from 'object' then
  v_settings := jsonb_set(v_settings,'{features}','{}'::jsonb,true);
 end if;
 v_new_settings := jsonb_set(v_settings,'{features,tenant_recipe_bom_enabled}',to_jsonb(p_enabled),true);

 update public.tenants set settings=v_new_settings,updated_at=now() where id=p_tenant_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata,created_at)
 values(
  p_actor_user_id,'tenant_recipe_bom_enforcement_changed','tenant',p_tenant_id::text,
  jsonb_build_object('previous_enabled',v_old_value,'enabled',p_enabled,'reason',p_reason),
  now()
 );
 return jsonb_build_object('tenantId',p_tenant_id,'previousEnabled',v_old_value,'enabled',p_enabled);
end;
$tenant_bom$;
revoke all on function public.set_tenant_recipe_bom_enforcement_atomic(uuid,uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.set_tenant_recipe_bom_enforcement_atomic(uuid,uuid,boolean,text) to service_role;

create or replace function public.consume_pos_sale_recipe_bom_atomic(
 p_branch_id uuid,
 p_sale_id uuid,
 p_actor_user_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path=''
as $$
declare
 v_tenant_id uuid;
 v_tenant_bom_enabled boolean := false;
 v_business_date date;
 v_sale public.pos_sales%rowtype;
 v_item record;
 v_recipe record;
 v_existing_count integer;
 v_expected_count integer;
 v_has_cycle boolean;
 v_depth_limit boolean;
 v_missing_child boolean;
 v_lines jsonb;
 v_tree jsonb;
 v_snapshot jsonb;
 v_snapshot_id uuid;
 v_hash text;
 v_line jsonb;
 v_inventory_item_id uuid;
 v_required numeric;
 v_on_hand numeric;
 v_snapshot_ids jsonb := '[]'::jsonb;
 v_snapshot_count integer := 0;
begin
 if coalesce(auth.jwt()->>'role','') <> 'service_role' then
  raise exception 'pos_sale_recipe_bom_service_role_required' using errcode='42501';
 end if;

 select b.tenant_id into v_tenant_id
 from public.branches b where b.id=p_branch_id;
 if not found then raise exception 'pos_sale_branch_not_found'; end if;

 if not public.pos_actor_can_access_branch(p_actor_user_id,v_tenant_id,p_branch_id) then
  raise exception 'pos_sale_branch_access_denied' using errcode='42501';
 end if;

 select coalesce(t.settings->'features'->>'tenant_recipe_bom_enabled'='true',false)
 into v_tenant_bom_enabled
 from public.tenants t where t.id=v_tenant_id;
 if not v_tenant_bom_enabled then
  return jsonb_build_object('saleId',p_sale_id,'snapshotCount',0,'replayed',false,'skipped',true);
 end if;

 perform pg_advisory_xact_lock(hashtextextended('pos-sale-bom:'||p_sale_id::text,0));

 select * into v_sale
 from public.pos_sales s
 where s.id=p_sale_id and s.branch_id=p_branch_id
 for update;
 if not found then raise exception 'pos_sale_not_found'; end if;
 if v_sale.payment_status <> 'paid' then
  raise exception 'pos_sale_not_paid';
 end if;

 v_business_date := coalesce(v_sale.business_date,(v_sale.created_at at time zone 'Asia/Jakarta')::date,current_date);

 select count(*)::integer into v_expected_count
 from public.pos_sale_items psi
 join public.products p on p.id=psi.product_id
 where psi.sale_id=p_sale_id and p.stock_tracking_enabled=true;

 select count(*)::integer into v_existing_count
 from public.pos_sale_recipe_snapshots s
 where s.sale_id=p_sale_id;

 if v_existing_count > 0 then
  if v_existing_count <> v_expected_count then
   raise exception 'pos_sale_recipe_snapshot_partial';
  end if;
  if exists (
   select 1 from public.pos_sale_recipe_snapshots s
   where s.sale_id=p_sale_id
     and s.payload_sha256 <> encode(extensions.digest(s.bom_snapshot::text,'sha256'),'hex')
  ) then
   raise exception 'pos_sale_recipe_snapshot_hash_mismatch';
  end if;
  return jsonb_build_object(
   'saleId',p_sale_id,
   'snapshotCount',v_existing_count,
   'replayed',true
  );
 end if;

 for v_item in
  select psi.id as sale_item_id,psi.product_id,psi.quantity
  from public.pos_sale_items psi
  join public.products p on p.id=psi.product_id
  where psi.sale_id=p_sale_id and p.stock_tracking_enabled=true
  order by psi.id
 loop
  select
   r.id,
   r.version,
   r.yield_quantity,
   r.yield_unit,
   bv.version as bom_version,
   bv.payload_sha256 as bom_payload_sha256,
   tpc.catalog_version
  into v_recipe
  from public.recipes r
  join public.tenant_recipe_scopes trs
    on trs.tenant_id=v_tenant_id and trs.recipe_id=r.id
   and trs.product_id=v_item.product_id and trs.is_active=true
  join public.tenant_product_catalog tpc
    on tpc.tenant_id=v_tenant_id and tpc.product_id=v_item.product_id
   and tpc.is_active=true and tpc.mapping_status='approved'
  join public.branch_product_availability bpa
    on bpa.tenant_id=v_tenant_id and bpa.branch_id=p_branch_id
   and bpa.product_id=v_item.product_id and bpa.is_available=true
   and (bpa.starts_at is null or bpa.starts_at<=v_sale.created_at)
   and (bpa.ends_at is null or bpa.ends_at>=v_sale.created_at)
  join public.recipe_bom_versions bv
    on bv.tenant_id=v_tenant_id and bv.recipe_id=r.id
   and bv.status='active'
   and bv.effective_from<=v_business_date
   and (bv.effective_to is null or bv.effective_to>=v_business_date)
  where r.product_id=v_item.product_id and r.status='active'
    and r.effective_from<=v_business_date
    and (r.effective_to is null or r.effective_to>=v_business_date)
    and r.yield_quantity>0
  order by r.version desc,bv.version desc
  limit 1
  for share of r,bv;

  if not found then
   raise exception 'pos_tenant_recipe_bom_required:%',v_item.product_id;
  end if;

  with recursive bom_tree(
   recipe_id,bom_version,output_quantity,depth,path,cycle_detected,depth_limit
  ) as (
   select v_recipe.id,v_recipe.bom_version,v_item.quantity::numeric,0,
          array[v_recipe.id]::uuid[],false,false
   union all
   select
    l.child_recipe_id,
    child_bom.version,
    (tree.output_quantity*l.quantity/nullif(parent_recipe.yield_quantity,0))::numeric,
    tree.depth+1,
    tree.path||l.child_recipe_id,
    l.child_recipe_id=any(tree.path),
    tree.depth>=16
   from bom_tree tree
   join public.recipes parent_recipe on parent_recipe.id=tree.recipe_id
   join public.recipe_bom_lines l
     on l.tenant_id=v_tenant_id and l.recipe_id=tree.recipe_id and l.version=tree.bom_version
   left join public.tenant_recipe_scopes child_scope
     on child_scope.tenant_id=v_tenant_id and child_scope.recipe_id=l.child_recipe_id
    and child_scope.is_active=true
   left join lateral (
    select bv2.version
    from public.recipe_bom_versions bv2
    where bv2.tenant_id=v_tenant_id and bv2.recipe_id=l.child_recipe_id
      and bv2.status='active' and bv2.effective_from<=v_business_date
      and (bv2.effective_to is null or bv2.effective_to>=v_business_date)
    order by bv2.version desc
    limit 1
   ) child_bom on child_scope.recipe_id is not null
   where l.child_recipe_id is not null
     and not tree.cycle_detected and tree.depth<=16
  ),
  validation as (
   select
    coalesce(bool_or(cycle_detected),false) as has_cycle,
    coalesce(bool_or(depth_limit),false) as depth_limit,
    coalesce(bool_or(depth>0 and bom_version is null),false) as missing_child
   from bom_tree
  ),
  ingredients as (
   select
    l.inventory_item_id,
    l.unit as bom_unit,
    ii.unit as base_unit,
    sum(tree.output_quantity*l.quantity/nullif(r.yield_quantity,0))::numeric as required_quantity,
    case when l.unit=ii.unit then 1::numeric else (
     select cv.factor
     from public.inventory_uom_conversions cv
     where cv.tenant_id=v_tenant_id and cv.inventory_item_id=l.inventory_item_id
       and cv.from_unit=l.unit and cv.to_unit=ii.unit
       and cv.approved_by is not null
       and cv.effective_from<=v_business_date
       and (cv.effective_to is null or cv.effective_to>=v_business_date)
     order by cv.effective_from desc
     limit 1
    ) end as conversion_factor
   from bom_tree tree
   join public.recipes r on r.id=tree.recipe_id
   join public.recipe_bom_lines l
     on l.tenant_id=v_tenant_id and l.recipe_id=tree.recipe_id and l.version=tree.bom_version
   join public.inventory_items ii on ii.id=l.inventory_item_id
   where l.inventory_item_id is not null
   group by l.inventory_item_id,l.unit,ii.unit
  )
  select
   validation.has_cycle,
   validation.depth_limit,
   validation.missing_child,
   (select jsonb_agg(jsonb_build_object(
     'inventoryItemId',inventory_item_id,
     'quantity',round(required_quantity*conversion_factor,3),
     'unit',base_unit,
     'bomUnit',bom_unit,
     'conversionFactor',conversion_factor
    ) order by inventory_item_id,bom_unit) from ingredients),
   (select jsonb_agg(jsonb_build_object(
     'recipeId',recipe_id,
     'bomVersion',bom_version,
     'outputQuantity',output_quantity,
     'depth',depth
    ) order by depth,recipe_id) from bom_tree)
  into v_has_cycle,v_depth_limit,v_missing_child,v_lines,v_tree
  from validation;

  if v_has_cycle then raise exception 'pos_recipe_bom_cycle_detected'; end if;
  if v_depth_limit then raise exception 'pos_recipe_bom_depth_exceeded'; end if;
  if v_missing_child then raise exception 'pos_nested_recipe_bom_required'; end if;
  if v_lines is null or jsonb_array_length(v_lines)=0 then
   raise exception 'pos_recipe_bom_has_no_inventory_lines';
  end if;

  v_snapshot := jsonb_build_object(
   'tenantId',v_tenant_id,
   'branchId',p_branch_id,
   'saleId',p_sale_id,
   'saleItemId',v_item.sale_item_id,
   'productId',v_item.product_id,
   'businessDate',v_business_date,
   'catalogVersion',v_recipe.catalog_version,
   'recipeId',v_recipe.id,
   'recipeVersion',v_recipe.version,
   'bomVersion',v_recipe.bom_version,
   'bomPayloadSha256',v_recipe.bom_payload_sha256,
   'effectiveDate',v_business_date,
   'saleQuantity',v_item.quantity,
   'recipeYieldQuantity',v_recipe.yield_quantity,
   'recipeYieldUnit',v_recipe.yield_unit,
   'recipeTree',v_tree,
   'ingredients',v_lines
  );
  v_hash := encode(extensions.digest(v_snapshot::text,'sha256'),'hex');

  insert into public.pos_sale_recipe_snapshots(
   tenant_id,branch_id,sale_id,sale_item_id,product_id,recipe_id,
   recipe_version,bom_version,effective_date,sale_quantity,
   bom_snapshot,payload_sha256
  ) values (
   v_tenant_id,p_branch_id,p_sale_id,v_item.sale_item_id,v_item.product_id,
   v_recipe.id,v_recipe.version,v_recipe.bom_version,v_business_date,
   v_item.quantity,v_snapshot,v_hash
  ) returning id into v_snapshot_id;

  for v_line in
   select value from jsonb_array_elements(v_lines) as line(value)
   order by value->>'inventoryItemId',value->>'bomUnit'
  loop
   v_inventory_item_id := (v_line->>'inventoryItemId')::uuid;
   v_required := (v_line->>'quantity')::numeric;

   if v_required is null or v_required<=0 then
    raise exception 'pos_recipe_bom_invalid_consumption_quantity';
   end if;
   if v_line->>'conversionFactor' is null then
    raise exception 'pos_recipe_bom_uom_conversion_required:%',v_inventory_item_id;
   end if;
   if not exists (
    select 1 from public.tenant_inventory_catalog tic
    where tic.tenant_id=v_tenant_id and tic.inventory_item_id=v_inventory_item_id
      and tic.is_active=true
   ) then
    raise exception 'pos_tenant_inventory_scope_required:%',v_inventory_item_id;
   end if;

   insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
   values(p_branch_id,v_inventory_item_id,0)
   on conflict(branch_id,inventory_item_id) do nothing;

   select bi.on_hand into v_on_hand
   from public.branch_inventory bi
   where bi.branch_id=p_branch_id and bi.inventory_item_id=v_inventory_item_id
   for update;
   if not found or v_on_hand<v_required then
    raise exception 'insufficient_stock:%',v_inventory_item_id;
   end if;

   update public.branch_inventory
   set on_hand=on_hand-v_required,updated_at=now()
   where branch_id=p_branch_id and inventory_item_id=v_inventory_item_id;

   insert into public.stock_movements(
    branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by
   ) values (
    p_branch_id,v_inventory_item_id,'issue',v_required,'pos_sale',p_sale_id,
    left('POS sale '||v_sale.transaction_code||'; recipe '||v_recipe.id||
      ' v'||v_recipe.version||'; BOM v'||v_recipe.bom_version,500),
    p_actor_user_id
   );
  end loop;

  v_snapshot_ids := v_snapshot_ids||jsonb_build_array(v_snapshot_id);
  v_snapshot_count := v_snapshot_count+1;
 end loop;

 return jsonb_build_object(
  'saleId',p_sale_id,
  'snapshotCount',v_snapshot_count,
  'snapshotIds',v_snapshot_ids,
  'replayed',false
 );
end;
$$;

revoke all on function public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid) to service_role;


do $migration$
declare
 v_def text;
 v_old_stock text := $stock_anchor$if sold.stock_tracking_enabled then
      select * into recipe_row from public.recipes
      where product_id=sold.product_id and status='active'
      order by version desc limit 1 for share;
      if not found then raise exception 'active_recipe_required'; end if;
      substitutions_snapshot := '[]'::jsonb;
      substitution_count := 0;
      for ingredient in
        select ri.* from public.recipe_ingredients ri
        where ri.recipe_id=recipe_row.id order by ri.inventory_item_id,ri.id
      loop
        chosen_inventory_id := ingredient.inventory_item_id;
        consumption := round((sold.quantity::numeric * ingredient.quantity_per_yield / recipe_row.yield_quantity),3);
        requested_substitution := null;
        if input_item is not null and jsonb_typeof(input_item->'substitutions')='array' then
          select requested.value into requested_substitution from jsonb_array_elements(input_item->'substitutions') as requested(value)
          where requested.value->>'recipe_ingredient_id'=ingredient.id::text limit 1;
        end if;
        if requested_substitution is not null then
          select * into substitution from public.recipe_substitutions
          where recipe_ingredient_id=ingredient.id
            and substitute_inventory_item_id=(requested_substitution->>'substitute_inventory_item_id')::uuid
            and is_active=true and approved_by is not null and approved_at is not null for share;
          if not found then raise exception 'invalid_recipe_substitution'; end if;
          chosen_inventory_id := substitution.substitute_inventory_item_id;
          consumption := round(consumption * substitution.quantity_factor,3);
          substitutions_snapshot := substitutions_snapshot || jsonb_build_array(jsonb_build_object(
            'recipe_ingredient_id',ingredient.id,'original_inventory_item_id',ingredient.inventory_item_id,
            'substitute_inventory_item_id',chosen_inventory_id,'quantity_factor',substitution.quantity_factor
          ));
          substitution_count := substitution_count+1;
        end if;
        insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
        values(p_branch_id,chosen_inventory_id,0) on conflict(branch_id,inventory_item_id) do nothing;
        select on_hand into available_qty from public.branch_inventory
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id for update;
        if available_qty < consumption then raise exception 'insufficient_stock'; end if;
        update public.branch_inventory set on_hand=on_hand-consumption,updated_at=now()
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id;
        insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
        values(p_branch_id,chosen_inventory_id,'issue',consumption,'pos_sale',(result->>'sale_id')::uuid,
          left('POS sale '||(result->>'transaction_code')||'; recipe '||recipe_row.id,500),p_actor_user_id);
      end loop;
      update public.pos_sale_items set substitution_snapshot=substitutions_snapshot where id=sold.id;
    end if;$stock_anchor$;
 v_new_stock text := $stock_replacement$if sold.stock_tracking_enabled and not coalesce((
      select (t.settings->'features'->>'tenant_recipe_bom_enabled'='true')
      from public.branches b join public.tenants t on t.id=b.tenant_id
      where b.id=p_branch_id
    ),false) then
      select * into recipe_row from public.recipes
      where product_id=sold.product_id and status='active'
      order by version desc limit 1 for share;
      if not found then raise exception 'active_recipe_required'; end if;
      substitutions_snapshot := '[]'::jsonb;
      substitution_count := 0;
      for ingredient in
        select ri.* from public.recipe_ingredients ri
        where ri.recipe_id=recipe_row.id order by ri.inventory_item_id,ri.id
      loop
        chosen_inventory_id := ingredient.inventory_item_id;
        consumption := round((sold.quantity::numeric * ingredient.quantity_per_yield / recipe_row.yield_quantity),3);
        requested_substitution := null;
        if input_item is not null and jsonb_typeof(input_item->'substitutions')='array' then
          select requested.value into requested_substitution from jsonb_array_elements(input_item->'substitutions') as requested(value)
          where requested.value->>'recipe_ingredient_id'=ingredient.id::text limit 1;
        end if;
        if requested_substitution is not null then
          select * into substitution from public.recipe_substitutions
          where recipe_ingredient_id=ingredient.id
            and substitute_inventory_item_id=(requested_substitution->>'substitute_inventory_item_id')::uuid
            and is_active=true and approved_by is not null and approved_at is not null for share;
          if not found then raise exception 'invalid_recipe_substitution'; end if;
          chosen_inventory_id := substitution.substitute_inventory_item_id;
          consumption := round(consumption * substitution.quantity_factor,3);
          substitutions_snapshot := substitutions_snapshot || jsonb_build_array(jsonb_build_object(
            'recipe_ingredient_id',ingredient.id,'original_inventory_item_id',ingredient.inventory_item_id,
            'substitute_inventory_item_id',chosen_inventory_id,'quantity_factor',substitution.quantity_factor
          ));
          substitution_count := substitution_count+1;
        end if;
        insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
        values(p_branch_id,chosen_inventory_id,0) on conflict(branch_id,inventory_item_id) do nothing;
        select on_hand into available_qty from public.branch_inventory
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id for update;
        if available_qty < consumption then raise exception 'insufficient_stock'; end if;
        update public.branch_inventory set on_hand=on_hand-consumption,updated_at=now()
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id;
        insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
        values(p_branch_id,chosen_inventory_id,'issue',consumption,'pos_sale',(result->>'sale_id')::uuid,
          left('POS sale '||(result->>'transaction_code')||'; recipe '||recipe_row.id,500),p_actor_user_id);
      end loop;
      update public.pos_sale_items set substitution_snapshot=substitutions_snapshot where id=sold.id;
    end if;$stock_replacement$;
 v_old_after text := $after_anchor$  end loop;

  update public.kitchen_ticket_items kti set$after_anchor$;
 v_new_after text := $after_replacement$  end loop;

  perform public.consume_pos_sale_recipe_bom_atomic(p_branch_id,(result->>'sale_id')::uuid,p_actor_user_id);

  update public.kitchen_ticket_items kti set$after_replacement$;
begin
 v_def := pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure);
 if position(v_old_stock in v_def)=0 then
  raise exception 'pos_sale_legacy_recipe_consumption_anchor_missing';
 end if;
 if position(v_old_after in v_def)=0 then
  raise exception 'pos_sale_bom_helper_call_anchor_missing';
 end if;
 v_def := replace(v_def,v_old_stock,v_new_stock);
 v_def := replace(v_def,v_old_after,v_new_after);
 execute v_def;
end
$migration$;
