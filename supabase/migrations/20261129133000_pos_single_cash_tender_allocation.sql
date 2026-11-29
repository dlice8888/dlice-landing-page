-- Persist single-method cash tender allocations at the atomic POS checkout boundary.
-- Non-cash payment confirmation remains a separate D02-F06 provider integration gate.
begin;

CREATE OR REPLACE FUNCTION public.erp_create_pos_sale_idempotent(p_branch_id uuid, p_shift_id uuid, p_items jsonb, p_payment_method text, p_discount_idr bigint, p_customer_reference text, p_notes text, p_actor_user_id uuid, p_idempotency_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  fingerprint text; prior public.pos_idempotency_requests%rowtype; result jsonb;
  sold record; input_item jsonb; modifier jsonb; modifier_row public.product_modifiers%rowtype;
  selected_modifiers jsonb; modifier_delta bigint; adjusted_unit bigint; adjusted_subtotal bigint;
  recipe_row public.recipes%rowtype; v_component record;
  chosen_inventory_id uuid; consumption numeric(14,3); available_qty numeric(14,3);
  substitutions_snapshot jsonb; substitution_count integer;
  v_tenant_id uuid; v_business_date date; v_bom_version integer;
  v_bom_cycle boolean; v_bom_depth boolean; v_missing_child boolean;
begin
  if p_idempotency_key is null or length(trim(p_idempotency_key)) < 8 or length(p_idempotency_key) > 120 then
    raise exception 'invalid_idempotency_key';
  end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>50 then
    raise exception 'invalid_items';
  end if;
  select b.tenant_id,(now() at time zone coalesce(b.timezone,'Asia/Jakarta'))::date
   into v_tenant_id,v_business_date
  from public.branches b where b.id=p_branch_id and b.status='active';
  if not found then raise exception 'branch_not_active'; end if;
  if not public.pos_actor_can_access_branch(p_actor_user_id,v_tenant_id,p_branch_id) then
    raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
  end if;
  fingerprint := encode(extensions.digest(jsonb_build_object(
    'branch_id',p_branch_id,'shift_id',p_shift_id,'items',p_items,
    'payment_method',p_payment_method,'discount_idr',p_discount_idr,
    'customer_reference',p_customer_reference,'notes',p_notes
  )::text,'sha256'),'hex');
  perform pg_advisory_xact_lock(hashtextextended(p_branch_id::text || ':' || p_actor_user_id::text || ':' || p_idempotency_key,0));
  select * into prior from public.pos_idempotency_requests
  where branch_id=p_branch_id and actor_user_id=p_actor_user_id and idempotency_key=p_idempotency_key
  for update;
  if found then
    if prior.payload_fingerprint <> fingerprint then raise exception 'idempotency_key_payload_mismatch'; end if;
    return prior.response || jsonb_build_object('idempotent_replay',true);
  end if;

  -- Existing atomic POS routine remains the source of truth for shift, branch, price and payment checks.
  result := public.erp_create_pos_sale(p_branch_id,p_shift_id,
    (select jsonb_agg(jsonb_build_object('slug',items.value->>'slug','quantity',items.value->>'quantity')) from jsonb_array_elements(p_items) as items(value)),
    p_payment_method,p_discount_idr,p_customer_reference,p_notes,p_actor_user_id);

  -- Apply selected modifiers to line totals and preserve the exact sale-time selection.
  for sold in
    select si.id,si.product_id,si.quantity,si.unit_price_idr,si.line_total_idr,p.slug,p.stock_tracking_enabled
    from public.pos_sale_items si join public.products p on p.id=si.product_id
    where si.sale_id=(result->>'sale_id')::uuid order by si.id
  loop
    select items.value into input_item from jsonb_array_elements(p_items) as items(value) where items.value->>'slug'=sold.slug limit 1;
    selected_modifiers := '[]'::jsonb;
    modifier_delta := 0;
    if input_item is not null and jsonb_typeof(input_item->'modifiers')='array' then
      for modifier in select value from jsonb_array_elements(input_item->'modifiers') loop
        select * into modifier_row from public.product_modifiers
        where product_id=sold.product_id and modifier_code=modifier->>'code' and is_active=true for share;
        if not found then raise exception 'invalid_modifier'; end if;
        if exists(select 1 from jsonb_array_elements(selected_modifiers) as selected(value) where selected.value->>'code'=modifier_row.modifier_code) then
          raise exception 'duplicate_modifier';
        end if;
        modifier_delta := modifier_delta + modifier_row.price_delta_idr;
        selected_modifiers := selected_modifiers || jsonb_build_array(jsonb_build_object(
          'code',modifier_row.modifier_code,'group',modifier_row.modifier_group,
          'name',modifier_row.name,'price_delta_idr',modifier_row.price_delta_idr
        ));
      end loop;
    end if;
    if exists(
      select 1 from public.product_modifiers required_modifier
      where required_modifier.product_id=sold.product_id and required_modifier.is_active and required_modifier.is_required
        and not exists(select 1 from jsonb_array_elements(selected_modifiers) as chosen(value) where chosen.value->>'group'=required_modifier.modifier_group)
    ) then raise exception 'required_modifier_missing'; end if;
    adjusted_unit := sold.unit_price_idr::bigint + modifier_delta;
    if adjusted_unit < 0 or adjusted_unit > 2147483647 then raise exception 'modifier_price_out_of_range'; end if;
    update public.pos_sale_items set unit_price_idr=adjusted_unit::integer,
      line_total_idr=adjusted_unit* sold.quantity, modifier_snapshot=selected_modifiers
    where id=sold.id;
  end loop;

  select coalesce(sum(line_total_idr),0) into adjusted_subtotal
  from public.pos_sale_items where sale_id=(result->>'sale_id')::uuid;
  if adjusted_subtotal < (select discount_idr from public.pos_sales where id=(result->>'sale_id')::uuid) then
    raise exception 'discount_exceeds_subtotal_after_modifiers';
  end if;
  update public.pos_sales set subtotal_idr=adjusted_subtotal,
    total_idr=adjusted_subtotal-discount_idr
  where id=(result->>'sale_id')::uuid;
  if p_payment_method='cash' then
    update public.pos_shifts set expected_cash_idr=expected_cash_idr +
      ((select total_idr from public.pos_sales where id=(result->>'sale_id')::uuid) - (result->>'total_idr')::bigint)
    where id=p_shift_id;
    -- Record the final post-modifier cash amount exactly once in the tender ledger.
    insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by)
    select s.id,s.branch_id,1,'cash',s.total_idr,p_actor_user_id
    from public.pos_sales s where s.id=(result->>'sale_id')::uuid and s.branch_id=p_branch_id;
  end if;

  -- Deduct stock from the approved, effective tenant BOM (including nested recipes).
  -- Global legacy recipe_ingredients are deliberately not used for tenant checkout.
  -- Every balance is locked and checked inside this transaction; any failure rolls back sale, cash and ticket.
  for sold in
    select si.id,si.product_id,si.quantity,p.slug,p.stock_tracking_enabled,p.name
    from public.pos_sale_items si join public.products p on p.id=si.product_id
    where si.sale_id=(result->>'sale_id')::uuid order by si.product_id,si.id
  loop
    select items.value into input_item
    from jsonb_array_elements(p_items) as items(value)
    where items.value->>'slug'=sold.slug
    limit 1;
    if sold.stock_tracking_enabled then
      if input_item is not null and jsonb_typeof(input_item->'substitutions')='array'
       and jsonb_array_length(input_item->'substitutions')>0 then
        raise exception 'tenant_bom_substitution_not_supported';
      end if;
      select r.* into recipe_row
      from public.recipes r
      join public.tenant_recipe_scopes ts on ts.recipe_id=r.id and ts.product_id=r.product_id
       and ts.tenant_id=v_tenant_id and ts.is_active
      join public.tenant_product_catalog tpc on tpc.tenant_id=ts.tenant_id
       and tpc.product_id=ts.product_id and tpc.is_active
      join public.recipe_bom_versions bv on bv.tenant_id=ts.tenant_id and bv.recipe_id=ts.recipe_id
       and bv.status='active' and bv.effective_from<=v_business_date
       and (bv.effective_to is null or bv.effective_to>=v_business_date)
      where r.product_id=sold.product_id and r.status='active'
       and r.effective_from<=v_business_date and (r.effective_to is null or r.effective_to>=v_business_date)
      order by r.version desc limit 1;
      if not found then raise exception 'active_tenant_recipe_bom_required'; end if;
      select bv.version into v_bom_version
      from public.recipe_bom_versions bv
      where bv.tenant_id=v_tenant_id and bv.recipe_id=recipe_row.id and bv.status='active'
       and bv.effective_from<=v_business_date and (bv.effective_to is null or bv.effective_to>=v_business_date)
      order by bv.version desc limit 1;
      if not found then raise exception 'active_tenant_recipe_bom_required'; end if;

      with recursive recipe_tree(recipe_id,bom_version,depth,path,cycle_detected) as (
        select recipe_row.id,v_bom_version,0,array[recipe_row.id]::uuid[],false
        union all
        select l.child_recipe_id,child_bom.version,e.depth+1,e.path||l.child_recipe_id,
         l.child_recipe_id=any(e.path)
        from recipe_tree e
        join public.recipe_bom_lines l on l.tenant_id=v_tenant_id
         and l.recipe_id=e.recipe_id and l.version=e.bom_version
        left join public.recipe_bom_versions child_bom on child_bom.tenant_id=v_tenant_id
         and child_bom.recipe_id=l.child_recipe_id and child_bom.status='active'
         and child_bom.effective_from<=v_business_date
         and (child_bom.effective_to is null or child_bom.effective_to>=v_business_date)
        where l.child_recipe_id is not null and not e.cycle_detected and e.depth<17
      )
      select coalesce(bool_or(cycle_detected),false),coalesce(bool_or(depth>16),false),
       coalesce(bool_or(depth>0 and bom_version is null),false)
      into v_bom_cycle,v_bom_depth,v_missing_child from recipe_tree;
      if v_bom_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED'; end if;
      if v_bom_depth then raise exception using errcode='22023',message='RECIPE_BOM_DEPTH_LIMIT_EXCEEDED'; end if;
      if v_missing_child then raise exception using errcode='23503',message='RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE'; end if;

      for v_component in
        with recursive expanded(recipe_id,bom_version,output_quantity,depth,path) as (
          select recipe_row.id,v_bom_version,sold.quantity::numeric,0,array[recipe_row.id]::uuid[]
          union all
          select l.child_recipe_id,child_bom.version,
           (e.output_quantity*l.quantity/parent_recipe.yield_quantity)::numeric,
           e.depth+1,e.path||l.child_recipe_id
          from expanded e
          join public.recipes parent_recipe on parent_recipe.id=e.recipe_id
          join public.recipe_bom_lines l on l.tenant_id=v_tenant_id
           and l.recipe_id=e.recipe_id and l.version=e.bom_version
          join public.recipe_bom_versions child_bom on child_bom.tenant_id=v_tenant_id
           and child_bom.recipe_id=l.child_recipe_id and child_bom.status='active'
           and child_bom.effective_from<=v_business_date
           and (child_bom.effective_to is null or child_bom.effective_to>=v_business_date)
          where l.child_recipe_id is not null and e.depth<16
           and not l.child_recipe_id=any(e.path)
        )
        select l.inventory_item_id,
         sum(e.output_quantity*l.quantity/r.yield_quantity)::numeric required_quantity,
         l.unit,ii.unit base_unit,
         (select cv.factor from public.inventory_uom_conversions cv
          where cv.tenant_id=v_tenant_id and cv.inventory_item_id=l.inventory_item_id
           and cv.from_unit=l.unit and cv.to_unit=ii.unit
           and cv.effective_from<=v_business_date
           and (cv.effective_to is null or cv.effective_to>=v_business_date)
          order by cv.effective_from desc limit 1) conversion_factor
        from expanded e
        join public.recipes r on r.id=e.recipe_id
        join public.recipe_bom_lines l on l.tenant_id=v_tenant_id
         and l.recipe_id=e.recipe_id and l.version=e.bom_version
        join public.inventory_items ii on ii.id=l.inventory_item_id
        where l.inventory_item_id is not null
        group by l.inventory_item_id,l.unit,ii.unit
        order by l.inventory_item_id,l.unit
      loop
        if v_component.unit<>v_component.base_unit and v_component.conversion_factor is null then
          raise exception 'recipe_uom_conversion_missing';
        end if;
        if not exists(select 1 from public.tenant_inventory_catalog tic
          where tic.tenant_id=v_tenant_id and tic.inventory_item_id=v_component.inventory_item_id and tic.is_active) then
          raise exception 'tenant_inventory_component_not_active';
        end if;
        chosen_inventory_id:=v_component.inventory_item_id;
        consumption:=round(v_component.required_quantity*coalesce(v_component.conversion_factor,1),3);
        if consumption<=0 then raise exception 'recipe_consumption_invalid'; end if;
        insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
        values(p_branch_id,chosen_inventory_id,0) on conflict(branch_id,inventory_item_id) do nothing;
        select on_hand into available_qty from public.branch_inventory
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id for update;
        if available_qty<consumption then raise exception 'insufficient_stock'; end if;
        update public.branch_inventory set on_hand=on_hand-consumption,updated_at=now()
        where branch_id=p_branch_id and inventory_item_id=chosen_inventory_id;
        insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
        values(p_branch_id,chosen_inventory_id,'issue',consumption,'pos_sale',(result->>'sale_id')::uuid,
         left('POS sale '||(result->>'transaction_code')||'; tenant BOM recipe '||recipe_row.id||' v'||v_bom_version,500),p_actor_user_id);
      end loop;
      update public.pos_sale_items set substitution_snapshot='[]'::jsonb where id=sold.id;
    end if;
  end loop;

  update public.kitchen_ticket_items kti set
    modifier_snapshot=psi.modifier_snapshot,
    substitution_snapshot=psi.substitution_snapshot
  from public.kitchen_tickets kt, public.pos_sale_items psi
  where kt.pos_sale_id=(result->>'sale_id')::uuid and kti.kitchen_ticket_id=kt.id and kti.pos_sale_item_id=psi.id;

  result := result || jsonb_build_object(
    'subtotal_idr',adjusted_subtotal,
    'total_idr',(select total_idr from public.pos_sales where id=(result->>'sale_id')::uuid)
  );
  insert into public.pos_idempotency_requests(branch_id,actor_user_id,idempotency_key,payload_fingerprint,response)
  values(p_branch_id,p_actor_user_id,p_idempotency_key,fingerprint,result);
  return result || jsonb_build_object('idempotent_replay',false);
end;
$function$;

revoke all on function public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)
 from public,anon,authenticated;
grant execute on function public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)
 to service_role;

commit;
