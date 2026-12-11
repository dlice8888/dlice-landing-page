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
begin
  if p_idempotency_key is null or length(trim(p_idempotency_key)) < 8 or length(p_idempotency_key) > 120 then
    raise exception 'invalid_idempotency_key';
  end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>50 then
    raise exception 'invalid_items';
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

  -- Raw materials are issued only by production batch completion.
  -- POS consumes finished goods through the payment-status ledger trigger.
  -- Never decrement branch_inventory or write raw-material stock_movements here.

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
