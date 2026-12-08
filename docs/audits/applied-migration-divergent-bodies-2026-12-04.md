# Applied migration bodies with unresolved source divergence — staging, 2026-12-04

> **ARCHIVAL ONLY — DO NOT EXECUTE.** These are exact SQL bodies read from `supabase_migrations.schema_migrations.statements` in staging. They are preserved so the applied database history remains auditable. Do not copy them into `supabase/migrations`, reapply them, or rewrite migration history without a reviewed forward migration and exact-head replay.

- Project: `higoadrzxnhzbbwhdbmh`
- Git source ref inspected: `staging` at `96e6c50f74f8d362043bb2068f75f1460a500409`
- Applied records preserved here: 18
- All records below have a same-name/alias current source candidate, but their SQL bodies did not match after comment/whitespace normalization. The source files remain unchanged.
- The two applied-only records are separately preserved in `recovered-applied-migration-sql-2026-12-03.md` and normalized-match their archived bodies.

## 20261019184047 — add_privacy_preserving_funnel_metrics

- Current source candidate: `supabase/migrations/20261019184047_add_privacy_preserving_funnel_metrics.sql`
- Applied body MD5: `c39c8139a155c45042bcb94a729b32b8`
- Applied body length: 1454 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
create table if not exists public.funnel_daily_metrics (
 metric_date date not null default (now() at time zone 'UTC')::date,
 event_name text not null check (event_name in ('page_view','menu_view','add_to_order','checkout_start','order_created','proof_uploaded','whatsapp_click')),
 event_count bigint not null default 0 check (event_count >= 0),
 updated_at timestamptz not null default now(),
 primary key (metric_date,event_name)
);
alter table public.funnel_daily_metrics enable row level security;
revoke all on table public.funnel_daily_metrics from public, anon, authenticated;
grant select, insert, update, delete on table public.funnel_daily_metrics to service_role;
create or replace function public.record_funnel_event(p_event text)
returns boolean language plpgsql security invoker set search_path = public, pg_temp as $$
begin
 if p_event not in ('page_view','menu_view','add_to_order','checkout_start','order_created','proof_uploaded','whatsapp_click') then return false; end if;
 insert into public.funnel_daily_metrics(metric_date,event_name,event_count,updated_at)
 values ((now() at time zone 'UTC')::date,p_event,1,now())
 on conflict (metric_date,event_name) do update set event_count=public.funnel_daily_metrics.event_count+1,updated_at=now();
 return true;
end; $$;
revoke all on function public.record_funnel_event(text) from public, anon, authenticated;
grant execute on function public.record_funnel_event(text) to service_role;
```

## 20261019185240 — atomic_payment_verification

- Current source candidate: `supabase/migrations/20261019185240_atomic_payment_verification.sql`
- Applied body MD5: `fb12493fce6fc3a55e99666e6c718d98`
- Applied body length: 2206 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
create or replace function public.admin_apply_payment_verification(
 p_order_id uuid,p_payment_id uuid,p_actor_user_id uuid,p_result text,p_note text
) returns boolean language plpgsql security invoker set search_path=public,pg_temp as $$
declare v_old_status text; v_proof_path text; v_payment_status text;
begin
 if p_result not in ('paid','rejected') then raise exception 'Invalid payment result'; end if;
 select payment_status into v_old_status from public.orders where id=p_order_id for update;
 if not found or v_old_status in ('paid','refunded') then return false; end if;
 select status,proof_storage_path into v_payment_status,v_proof_path from public.payment_records where id=p_payment_id and order_id=p_order_id for update;
 if not found or v_payment_status <> 'pending_verification' then return false; end if;
 if p_result='paid' and (v_proof_path is null or length(v_proof_path)=0) then return false; end if;
 update public.payment_records set status=p_result,verified_by=p_actor_user_id,verified_at=now(),admin_note=nullif(left(coalesce(p_note,''),500),'') where id=p_payment_id;
 update public.orders set payment_status=p_result where id=p_order_id;
 insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
 values(p_order_id,'payment',v_old_status,p_result,p_actor_user_id,nullif(left(coalesce(p_note,''),500),''));
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'verify_payment','order',p_order_id,jsonb_build_object('result',p_result,'payment_id',p_payment_id,'note',left(coalesce(p_note,''),500)));
 if p_result='paid' then
  update public.order_reservations set status='consumed' where order_id=p_order_id and status in ('held_for_verification','active');
 else
  update public.order_reservations set status='released',released_at=now() where order_id=p_order_id and status in ('held_for_verification','active');
 end if;
 return true;
end; $$;
revoke all on function public.admin_apply_payment_verification(uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.admin_apply_payment_verification(uuid,uuid,uuid,text,text) to service_role;
```

## 20261020195004 — atomic_purchase_receiving_and_production_consumption

- Current source candidate: `supabase/migrations/20261020195004_atomic_purchase_receiving_and_production_consumption.sql`
- Applied body MD5: `0bafff69d8855b7e609af2f9ae55aa75`
- Applied body length: 8701 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql

-- Atomic purchasing receipt and production consumption RPCs. Service-role only.
create or replace function public.erp_receive_purchase_order(
 p_purchase_order_id uuid, p_receipt_number text, p_items jsonb,
 p_actor_user_id uuid, p_supplier_delivery_reference text default null, p_notes text default null
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare po public.purchase_orders%rowtype; it jsonb; poi public.purchase_order_items%rowtype;
  qty numeric(14,3); already_received numeric(14,3); receipt_id uuid; line_count integer:=0;
  all_complete boolean:=true; result jsonb;
begin
 if p_receipt_number is null or length(trim(p_receipt_number))<5 or length(p_receipt_number)>60 then raise exception 'invalid_receipt_number'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>100 then raise exception 'invalid_receipt_items'; end if;
 select * into po from public.purchase_orders where id=p_purchase_order_id for update;
 if not found then raise exception 'purchase_order_not_found'; end if;
 if po.status not in ('ordered','partially_received') then raise exception 'purchase_order_not_receivable'; end if;
 if not exists(select 1 from public.branches where id=po.branch_id and status='active') then raise exception 'branch_not_active'; end if;
 if exists(select 1 from public.purchase_receipts where receipt_number=trim(p_receipt_number)) then raise exception 'duplicate_receipt_number'; end if;
 insert into public.purchase_receipts(receipt_number,purchase_order_id,branch_id,received_by,status,supplier_delivery_reference,notes)
 values(trim(p_receipt_number),po.id,po.branch_id,p_actor_user_id,'posted',left(p_supplier_delivery_reference,120),left(p_notes,500))
 returning id into receipt_id;
 for it in select * from jsonb_array_elements(p_items) loop
   if coalesce(it->>'purchase_order_item_id','')='' then raise exception 'invalid_purchase_order_item'; end if;
   qty:=nullif(it->>'quantity_received','')::numeric;
   if qty is null or qty<=0 or qty>1000000 then raise exception 'invalid_received_quantity'; end if;
   select * into poi from public.purchase_order_items where id=(it->>'purchase_order_item_id')::uuid and purchase_order_id=po.id for update;
   if not found then raise exception 'purchase_order_item_mismatch'; end if;
   select coalesce(sum(pri.quantity_received),0) into already_received
   from public.purchase_receipt_items pri join public.purchase_receipts pr on pr.id=pri.receipt_id
   where pri.purchase_order_item_id=poi.id and pr.status='posted';
   if already_received+qty>poi.quantity then raise exception 'over_receipt'; end if;
   insert into public.purchase_receipt_items(receipt_id,purchase_order_item_id,inventory_item_id,quantity_received,unit_cost_idr)
   values(receipt_id,poi.id,poi.inventory_item_id,qty,poi.unit_cost_idr);
   result:=public.erp_record_stock_movement(po.branch_id,poi.inventory_item_id,'receipt',qty,
     'PO '||po.po_number||' / receipt '||trim(p_receipt_number)||coalesce(' — '||left(p_notes,200),''),p_actor_user_id);
   line_count:=line_count+1;
 end loop;
 if line_count=0 then raise exception 'empty_receipt'; end if;
 select not exists(
   select 1 from public.purchase_order_items x
   left join (select pri.purchase_order_item_id,sum(pri.quantity_received) received
     from public.purchase_receipt_items pri join public.purchase_receipts pr on pr.id=pri.receipt_id
     where pr.status='posted' group by pri.purchase_order_item_id) r on r.purchase_order_item_id=x.id
   where x.purchase_order_id=po.id and coalesce(r.received,0)<x.quantity
 ) into all_complete;
 update public.purchase_orders set status=case when all_complete then 'received' else 'partially_received' end,updated_at=now()
 where id=po.id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'erp_purchase_receipt_posted','purchase_receipt',receipt_id::text,
   jsonb_build_object('purchase_order_id',po.id,'branch_id',po.branch_id,'receipt_number',p_receipt_number,'lines',line_count,'fully_received',all_complete));
 return jsonb_build_object('ok',true,'receipt_id',receipt_id,'receipt_number',p_receipt_number,'purchase_order_status',case when all_complete then 'received' else 'partially_received' end,'lines_received',line_count);
end $$;

create or replace function public.erp_complete_production_batch(
 p_batch_id uuid, p_actual_good_quantity numeric, p_waste_quantity numeric,
 p_actual_consumptions jsonb, p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare batch public.production_batches%rowtype; recipe public.recipes%rowtype; ing record; it jsonb;
  actual_qty numeric(14,3); planned_qty numeric(14,3); move jsonb; movement_id uuid; consumption_count integer:=0;
begin
 if p_actual_good_quantity is null or p_actual_good_quantity<0 or p_waste_quantity is null or p_waste_quantity<0 then raise exception 'invalid_production_yield'; end if;
 if jsonb_typeof(p_actual_consumptions)<>'array' or jsonb_array_length(p_actual_consumptions)>100 then raise exception 'invalid_consumptions'; end if;
 select * into batch from public.production_batches where id=p_batch_id for update;
 if not found then raise exception 'production_batch_not_found'; end if;
 if batch.status<>'in_progress' then raise exception 'production_batch_not_in_progress'; end if;
 select * into recipe from public.recipes where id=batch.recipe_id and status='active' for share;
 if not found then raise exception 'active_recipe_required'; end if;
 if not exists(select 1 from public.branches where id=batch.branch_id and status='active') then raise exception 'branch_not_active'; end if;
 if exists(select 1 from public.production_consumptions where batch_id=batch.id) then raise exception 'production_consumption_already_recorded'; end if;
 for ing in select ri.inventory_item_id,ri.quantity_per_yield,ri.unit,ri.is_optional
   from public.recipe_ingredients ri where ri.recipe_id=recipe.id loop
   planned_qty:=round((ing.quantity_per_yield*batch.planned_quantity/recipe.yield_quantity)::numeric,3);
   select nullif(x->>'actual_quantity','')::numeric into actual_qty
   from jsonb_array_elements(p_actual_consumptions) x
   where x->>'inventory_item_id'=ing.inventory_item_id::text limit 1;
   if actual_qty is null then
     if not ing.is_optional then raise exception 'missing_actual_consumption'; else continue; end if;
   end if;
   if actual_qty<=0 or actual_qty>1000000 then raise exception 'invalid_actual_consumption'; end if;
   move:=public.erp_record_stock_movement(batch.branch_id,ing.inventory_item_id,'issue',actual_qty,
     'Production batch '||batch.batch_number||' actual ingredient consumption',p_actor_user_id);
   movement_id:=nullif(move->>'movement_id','')::uuid;
   insert into public.production_consumptions(batch_id,inventory_item_id,planned_quantity,actual_quantity,unit,stock_movement_id,recorded_by)
   values(batch.id,ing.inventory_item_id,planned_qty,actual_qty,ing.unit,movement_id,p_actor_user_id);
   consumption_count:=consumption_count+1;
 end loop;
 if exists(select 1 from jsonb_array_elements(p_actual_consumptions) x
   where not exists(select 1 from public.recipe_ingredients ri where ri.recipe_id=recipe.id and ri.inventory_item_id=(x->>'inventory_item_id')::uuid)) then
   raise exception 'ingredient_not_in_recipe';
 end if;
 update public.production_batches set status='completed',actual_good_quantity=p_actual_good_quantity,waste_quantity=p_waste_quantity,
   completed_by=p_actor_user_id,completed_at=now() where id=batch.id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'erp_production_batch_completed','production_batch',batch.id::text,
   jsonb_build_object('branch_id',batch.branch_id,'recipe_id',recipe.id,'planned_quantity',batch.planned_quantity,'actual_good_quantity',p_actual_good_quantity,'waste_quantity',p_waste_quantity,'consumptions',consumption_count));
 return jsonb_build_object('ok',true,'batch_id',batch.id,'status','completed','actual_good_quantity',p_actual_good_quantity,'waste_quantity',p_waste_quantity,'consumptions_recorded',consumption_count);
end $$;

revoke all on function public.erp_receive_purchase_order(uuid,text,jsonb,uuid,text,text) from public,anon,authenticated;
grant execute on function public.erp_receive_purchase_order(uuid,text,jsonb,uuid,text,text) to service_role;
revoke all on function public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid) to service_role;

```

## 20261020201601 — branch_routed_online_checkout_capacity

- Current source candidate: `supabase/migrations/20261020201601_branch_routed_online_checkout_capacity.sql`
- Applied body MD5: `cfbb8f8ed3e7b2b828b1d4c7007730c7`
- Applied body length: 6790 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql

create or replace function public.create_order_with_reservations(p_order jsonb, p_items jsonb, p_tracking_token_hash text)
returns jsonb language plpgsql set search_path to '' as $function$
declare
 v_order_id uuid; v_item jsonb; v_product public.products%rowtype; v_capacity public.product_capacity%rowtype;
 v_branch public.branches%rowtype; v_branch_capacity public.branch_product_capacity%rowtype;
 v_qty integer; v_subtotal bigint:=0; v_now_local timestamp; v_requested_date date; v_reserved bigint;
begin
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>20 then raise exception 'invalid_items' using errcode='22023'; end if;
 if nullif(trim(p_order->>'customer_name'),'') is null or nullif(trim(p_order->>'customer_whatsapp'),'') is null or nullif(trim(p_order->>'requested_date'),'') is null or nullif(trim(p_order->>'requested_time'),'') is null or p_order->>'receiving_method' not in ('pickup','delivery') then raise exception 'invalid_order' using errcode='22023'; end if;
 v_requested_date:=(p_order->>'requested_date')::date; v_now_local:=now() at time zone 'Asia/Makassar';
 if v_requested_date<v_now_local::date then raise exception 'date_in_past' using errcode='22023'; end if;
 if v_requested_date=v_now_local::date and v_now_local::time>=time '18:00' then raise exception 'same_day_cutoff_passed' using errcode='22023'; end if;
 if p_order->>'receiving_method'='delivery' and nullif(trim(p_order->>'delivery_address'),'') is null then raise exception 'delivery_address_required' using errcode='22023'; end if;
 if p_order->>'receiving_method'='pickup' and nullif(trim(p_order->>'delivery_address'),'') is not null then raise exception 'unexpected_delivery_address' using errcode='22023'; end if;
 if p_tracking_token_hash is null or length(p_tracking_token_hash)<>64 then raise exception 'invalid_tracking_token' using errcode='22023'; end if;
 if nullif(p_order->>'branch_id','') is null then raise exception 'branch_required' using errcode='22023'; end if;
 -- Lock the selected branch row so concurrent checkouts cannot exceed a branch-wide daily cap.
 select * into v_branch from public.branches where id=(p_order->>'branch_id')::uuid and status='active' and accepts_online_orders=true for update;
 if not found then raise exception 'branch_not_online' using errcode='22023'; end if;
 if p_order->>'receiving_method'='pickup' and not v_branch.pickup_enabled then raise exception 'branch_method_unavailable' using errcode='22023'; end if;
 if p_order->>'receiving_method'='delivery' and not v_branch.delivery_enabled then raise exception 'branch_method_unavailable' using errcode='22023'; end if;
 if v_branch.daily_order_capacity is not null and
   (select count(*) from public.orders o where o.branch_id=v_branch.id and o.requested_date=v_requested_date and o.fulfillment_status not in ('cancelled','failed'))>=v_branch.daily_order_capacity then
   raise exception 'branch_daily_capacity_exceeded' using errcode='22023';
 end if;
 -- Deterministic product order prevents lock-order deadlocks when cart contains multiple products.
 for v_item in select value from jsonb_array_elements(p_items) order by value->>'product_id' loop
  if coalesce((v_item->>'quantity')::integer,0)<1 or (v_item->>'quantity')::integer>100 then raise exception 'invalid_quantity' using errcode='22023'; end if;
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true;
  if not found or v_product.unit_price_idr is null then raise exception 'product_unavailable_or_price_missing' using errcode='22023'; end if;
  select * into v_capacity from public.product_capacity where product_id=v_product.id and service_date=v_requested_date for update;
  if not found then raise exception 'capacity_not_configured' using errcode='22023'; end if;
  if v_capacity.capacity-coalesce((select sum(r.quantity) from public.order_reservations r where r.product_id=v_product.id and r.service_date=v_requested_date and (r.status='held_for_verification' or (r.status='active' and r.expires_at>now()))),0)<(v_item->>'quantity')::integer then raise exception 'capacity_exceeded' using errcode='22023'; end if;
  select * into v_branch_capacity from public.branch_product_capacity where branch_id=v_branch.id and product_id=v_product.id and service_date=v_requested_date for update;
  if not found then raise exception 'branch_capacity_not_configured' using errcode='22023'; end if;
  select coalesce(sum(r.quantity),0) into v_reserved from public.order_reservations r where r.branch_id=v_branch.id and r.product_id=v_product.id and r.service_date=v_requested_date and (r.status='held_for_verification' or (r.status='active' and r.expires_at>now()));
  if v_branch_capacity.capacity-v_reserved<(v_item->>'quantity')::integer then raise exception 'branch_capacity_exceeded' using errcode='22023'; end if;
  v_subtotal:=v_subtotal+v_product.unit_price_idr::bigint*(v_item->>'quantity')::integer;
 end loop;
 insert into public.orders(branch_id,branch_selection_source,fulfillment_status,tracking_token_hash,customer_name,customer_whatsapp,requested_date,requested_time,receiving_method,delivery_address,customer_notes,product_subtotal_idr)
 values(v_branch.id,coalesce(nullif(p_order->>'branch_selection_source',''),'customer_choice'),'queued',p_tracking_token_hash,trim(p_order->>'customer_name'),trim(p_order->>'customer_whatsapp'),v_requested_date,trim(p_order->>'requested_time'),p_order->>'receiving_method',nullif(trim(p_order->>'delivery_address'),''),nullif(trim(p_order->>'customer_notes'),''),v_subtotal::integer)
 returning id into v_order_id;
 for v_item in select value from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid;
  v_qty:=(v_item->>'quantity')::integer;
  insert into public.order_items(order_id,product_id,product_name_snapshot,quantity,unit_price_idr) values(v_order_id,v_product.id,v_product.name,v_qty,v_product.unit_price_idr);
  insert into public.order_reservations(order_id,product_id,service_date,quantity,status,expires_at,branch_id) values(v_order_id,v_product.id,v_requested_date,v_qty,'active',now()+interval '15 minutes',v_branch.id);
 end loop;
 insert into public.order_status_history(order_id,status_type,new_status,note) values(v_order_id,'operational','received','Order created through public checkout; branch assigned');
 return jsonb_build_object('order_id',v_order_id,'branch_id',v_branch.id,'subtotal_idr',v_subtotal,'reservation_expires_at',now()+interval '15 minutes');
end; $function$;
revoke all on function public.create_order_with_reservations(jsonb,jsonb,text) from public,anon,authenticated;
grant execute on function public.create_order_with_reservations(jsonb,jsonb,text) to service_role;

```

## 20261020201654 — finance_refund_settlement_and_period_guards

- Current source candidate: `supabase/migrations/20261020201654_finance_refund_settlement_and_period_guards.sql`
- Applied body MD5: `1a85b979b12b324c3bd208f7675303ab`
- Applied body length: 3837 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql

create unique index if not exists payment_settlement_one_match_per_payment_idx
 on public.payment_settlement_items(payment_record_id) where payment_record_id is not null;
create unique index if not exists payment_settlement_one_match_per_pos_sale_idx
 on public.payment_settlement_items(pos_sale_id) where pos_sale_id is not null;
create unique index if not exists finance_journal_one_active_source_idx
 on public.finance_journal_entries(source_type,source_id) where source_id is not null and status<>'reversed';

create or replace function public.erp_guard_journal_period() returns trigger
language plpgsql set search_path=public as $$
declare p public.fiscal_periods%rowtype;
begin
 if new.status='posted' and new.fiscal_period_id is not null then
  select * into p from public.fiscal_periods where id=new.fiscal_period_id for share;
  if not found then raise exception 'fiscal_period_not_found'; end if;
  if p.status='closed' then raise exception 'fiscal_period_closed'; end if;
  if new.entry_date<p.starts_on or new.entry_date>p.ends_on then raise exception 'journal_date_outside_period'; end if;
 end if;
 if tg_op='UPDATE' and old.status='posted' and (new.source_type<>old.source_type or new.source_id is distinct from old.source_id or new.amount_idr<>old.amount_idr or new.debit_account<>old.debit_account or new.credit_account<>old.credit_account or new.entry_date<>old.entry_date) then
  raise exception 'posted_journal_is_immutable_use_reversal';
 end if;
 return new;
end $$;
drop trigger if exists trg_erp_guard_journal_period on public.finance_journal_entries;
create trigger trg_erp_guard_journal_period before insert or update on public.finance_journal_entries
for each row execute function public.erp_guard_journal_period();

create or replace function public.erp_guard_refund_amount() returns trigger
language plpgsql set search_path=public as $$
declare max_amount bigint; already_refunded bigint;
begin
 if tg_op='UPDATE' and old.status in ('processed','rejected') then
  if new.status<>old.status then raise exception 'final_refund_status_immutable'; end if;
  return new;
 end if;
 if new.status not in ('requested','approved','processed') then return new; end if;
 if new.payment_record_id is not null then
  perform 1 from public.payment_records where id=new.payment_record_id for update;
  select amount_idr into max_amount from public.payment_records where id=new.payment_record_id;
  select coalesce(sum(amount_idr),0) into already_refunded from public.refund_records
   where payment_record_id=new.payment_record_id and status in ('requested','approved','processed') and id is distinct from new.id;
 elsif new.pos_sale_id is not null then
  perform 1 from public.pos_sales where id=new.pos_sale_id for update;
  select total_idr into max_amount from public.pos_sales where id=new.pos_sale_id;
  select coalesce(sum(amount_idr),0) into already_refunded from public.refund_records
   where pos_sale_id=new.pos_sale_id and status in ('requested','approved','processed') and id is distinct from new.id;
 elsif new.order_id is not null then
  perform 1 from public.orders where id=new.order_id for update;
  select product_subtotal_idr into max_amount from public.orders where id=new.order_id;
  select coalesce(sum(amount_idr),0) into already_refunded from public.refund_records
   where order_id=new.order_id and status in ('requested','approved','processed') and id is distinct from new.id;
 end if;
 if max_amount is null or new.amount_idr>max_amount-already_refunded then raise exception 'refund_exceeds_remaining_balance'; end if;
 return new;
end $$;
drop trigger if exists trg_erp_guard_refund_amount on public.refund_records;
create trigger trg_erp_guard_refund_amount before insert or update of amount_idr,status on public.refund_records
for each row execute function public.erp_guard_refund_amount();

```

## 20261020202830 — atomic_recipe_version_activation

- Current source candidate: `supabase/migrations/20261020202830_atomic_recipe_version_activation.sql`
- Applied body MD5: `5c401a4f2e3483ff59316df0af90282d`
- Applied body length: 1363 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql

create or replace function public.erp_activate_recipe(p_recipe_id uuid,p_actor_user_id uuid)
returns jsonb language plpgsql set search_path=public as $$
declare r public.recipes%rowtype; n integer;
begin
 select * into r from public.recipes where id=p_recipe_id for update;
 if not found then raise exception 'recipe_not_found'; end if;
 if r.status<>'draft' then raise exception 'recipe_not_draft'; end if;
 perform 1 from public.products where id=r.product_id for update;
 select count(*) into n from public.recipe_ingredients where recipe_id=r.id;
 if n<1 then raise exception 'recipe_has_no_ingredients'; end if;
 update public.recipes set status='retired' where product_id=r.product_id and status='active';
 update public.recipes set status='active',approved_by=p_actor_user_id,approved_at=now() where id=r.id and status='draft';
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'erp_recipe_activated','recipe',r.id::text,jsonb_build_object('product_id',r.product_id,'version',r.version));
 return jsonb_build_object('ok',true,'recipe_id',r.id,'product_id',r.product_id,'version',r.version,'status','active');
end $$;
revoke all on function public.erp_activate_recipe(uuid,uuid) from public,anon,authenticated;
grant execute on function public.erp_activate_recipe(uuid,uuid) to service_role;

```

## 20261021151524 — index_remaining_erp_foreign_keys

- Current source candidate: `supabase/migrations/20261021151524_index_remaining_erp_foreign_keys.sql`
- Applied body MD5: `cae77c3a8d4f03871256766b9be3c747`
- Applied body length: 3417 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
CREATE INDEX IF NOT EXISTS branch_product_capacity_product_id_idx ON branch_product_capacity (product_id);
CREATE INDEX IF NOT EXISTS cash_reconciliations_prepared_by_idx ON cash_reconciliations (prepared_by);
CREATE INDEX IF NOT EXISTS cash_reconciliations_reviewed_by_idx ON cash_reconciliations (reviewed_by);
CREATE INDEX IF NOT EXISTS cash_reconciliations_shift_id_idx ON cash_reconciliations (shift_id);
CREATE INDEX IF NOT EXISTS finance_journal_entries_branch_id_idx ON finance_journal_entries (branch_id);
CREATE INDEX IF NOT EXISTS finance_journal_entries_created_by_idx ON finance_journal_entries (created_by);
CREATE INDEX IF NOT EXISTS finance_journal_entries_fiscal_period_id_idx ON finance_journal_entries (fiscal_period_id);
CREATE INDEX IF NOT EXISTS finance_journal_entries_reverses_entry_id_idx ON finance_journal_entries (reverses_entry_id);
CREATE INDEX IF NOT EXISTS fiscal_periods_closed_by_idx ON fiscal_periods (closed_by);
CREATE INDEX IF NOT EXISTS fiscal_periods_reopened_by_idx ON fiscal_periods (reopened_by);
CREATE INDEX IF NOT EXISTS payment_settlements_reconciled_by_idx ON payment_settlements (reconciled_by);
CREATE INDEX IF NOT EXISTS production_batches_branch_id_idx ON production_batches (branch_id);
CREATE INDEX IF NOT EXISTS production_batches_completed_by_idx ON production_batches (completed_by);
CREATE INDEX IF NOT EXISTS production_batches_recipe_id_idx ON production_batches (recipe_id);
CREATE INDEX IF NOT EXISTS production_batches_started_by_idx ON production_batches (started_by);
CREATE INDEX IF NOT EXISTS production_consumptions_inventory_item_id_idx ON production_consumptions (inventory_item_id);
CREATE INDEX IF NOT EXISTS production_consumptions_recorded_by_idx ON production_consumptions (recorded_by);
CREATE INDEX IF NOT EXISTS production_consumptions_stock_movement_id_idx ON production_consumptions (stock_movement_id);
CREATE INDEX IF NOT EXISTS purchase_receipt_items_inventory_item_id_idx ON purchase_receipt_items (inventory_item_id);
CREATE INDEX IF NOT EXISTS purchase_receipt_items_purchase_order_item_id_idx ON purchase_receipt_items (purchase_order_item_id);
CREATE INDEX IF NOT EXISTS purchase_receipt_items_receipt_id_idx ON purchase_receipt_items (receipt_id);
CREATE INDEX IF NOT EXISTS purchase_receipts_branch_id_idx ON purchase_receipts (branch_id);
CREATE INDEX IF NOT EXISTS purchase_receipts_received_by_idx ON purchase_receipts (received_by);
CREATE INDEX IF NOT EXISTS recipe_ingredients_inventory_item_id_idx ON recipe_ingredients (inventory_item_id);
CREATE INDEX IF NOT EXISTS recipes_approved_by_idx ON recipes (approved_by);
CREATE INDEX IF NOT EXISTS recipes_created_by_idx ON recipes (created_by);
CREATE INDEX IF NOT EXISTS refund_records_branch_id_idx ON refund_records (branch_id);
CREATE INDEX IF NOT EXISTS refund_records_order_id_idx ON refund_records (order_id);
CREATE INDEX IF NOT EXISTS refund_records_payment_record_id_idx ON refund_records (payment_record_id);
CREATE INDEX IF NOT EXISTS refund_records_pos_sale_id_idx ON refund_records (pos_sale_id);
CREATE INDEX IF NOT EXISTS refund_records_processed_by_idx ON refund_records (processed_by);
CREATE INDEX IF NOT EXISTS refund_records_requested_by_idx ON refund_records (requested_by);
CREATE INDEX IF NOT EXISTS refund_records_reviewed_by_idx ON refund_records (reviewed_by);
CREATE INDEX IF NOT EXISTS tax_settings_created_by_idx ON tax_settings (created_by);
```

## 20261022124132 — stock_transfers_and_counts

- Current source candidate: `supabase/migrations/20261022124132_stock_transfers_and_counts.sql`
- Applied body MD5: `fe71cba918428d3c067b351935d755d9`
- Applied body length: 18239 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- P1: audited stock transfer and cycle-count lifecycle. All mutations are server-side only.
create table if not exists public.stock_transfers (
  id uuid primary key default gen_random_uuid(),
  transfer_number text not null unique,
  source_branch_id uuid not null references public.branches(id) on delete restrict,
  destination_branch_id uuid not null references public.branches(id) on delete restrict,
  status text not null default 'draft' check (status in ('draft','shipped','received','cancelled')),
  idempotency_key text not null unique,
  payload_fingerprint text not null,
  notes text,
  requested_by uuid references public.admin_profiles(user_id) on delete set null,
  shipped_by uuid references public.admin_profiles(user_id) on delete set null,
  received_by uuid references public.admin_profiles(user_id) on delete set null,
  shipped_at timestamptz,
  received_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint stock_transfers_distinct_branches check (source_branch_id <> destination_branch_id)
);
create index if not exists stock_transfers_source_status_idx on public.stock_transfers(source_branch_id,status,created_at desc);
create index if not exists stock_transfers_destination_status_idx on public.stock_transfers(destination_branch_id,status,created_at desc);
create table if not exists public.stock_transfer_items (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.stock_transfers(id) on delete restrict,
  inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
  quantity numeric not null check (quantity > 0),
  created_at timestamptz not null default now(),
  unique (transfer_id, inventory_item_id)
);
create index if not exists stock_transfer_items_transfer_idx on public.stock_transfer_items(transfer_id);
create table if not exists public.stock_counts (
  id uuid primary key default gen_random_uuid(),
  count_number text not null unique,
  branch_id uuid not null references public.branches(id) on delete restrict,
  status text not null default 'draft' check (status in ('draft','posted','cancelled')),
  idempotency_key text not null unique,
  payload_fingerprint text not null,
  notes text,
  counted_by uuid references public.admin_profiles(user_id) on delete set null,
  posted_by uuid references public.admin_profiles(user_id) on delete set null,
  posted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists stock_counts_branch_status_idx on public.stock_counts(branch_id,status,created_at desc);
create table if not exists public.stock_count_items (
  id uuid primary key default gen_random_uuid(),
  stock_count_id uuid not null references public.stock_counts(id) on delete restrict,
  inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
  expected_quantity numeric not null default 0 check (expected_quantity >= 0),
  counted_quantity numeric check (counted_quantity is null or counted_quantity >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (stock_count_id, inventory_item_id)
);
create index if not exists stock_count_items_count_idx on public.stock_count_items(stock_count_id);
alter table public.stock_transfers enable row level security;
alter table public.stock_transfer_items enable row level security;
alter table public.stock_counts enable row level security;
alter table public.stock_count_items enable row level security;
create policy deny_direct_client_access on public.stock_transfers for all to anon, authenticated using (false) with check (false);
create policy deny_direct_client_access on public.stock_transfer_items for all to anon, authenticated using (false) with check (false);
create policy deny_direct_client_access on public.stock_counts for all to anon, authenticated using (false) with check (false);
create policy deny_direct_client_access on public.stock_count_items for all to anon, authenticated using (false) with check (false);
revoke all on public.stock_transfers, public.stock_transfer_items, public.stock_counts, public.stock_count_items from anon, authenticated;
grant select, insert, update, delete on public.stock_transfers, public.stock_transfer_items, public.stock_counts, public.stock_count_items to service_role;

create or replace function public.erp_create_stock_transfer(
  p_transfer_number text, p_source_branch_id uuid, p_destination_branch_id uuid,
  p_items jsonb, p_actor_user_id uuid, p_idempotency_key text, p_notes text default null
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_id uuid; v_status text; v_fingerprint text; v_existing_fingerprint text; v_item jsonb; v_item_id uuid; v_qty numeric; v_count integer := 0;
begin
  if p_source_branch_id is null or p_destination_branch_id is null or p_source_branch_id = p_destination_branch_id then raise exception 'invalid_transfer_branches'; end if;
  if p_idempotency_key is null or length(trim(p_idempotency_key)) < 8 or length(p_idempotency_key) > 160 then raise exception 'invalid_idempotency_key'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 200 then raise exception 'invalid_transfer_items'; end if;
  v_fingerprint := md5(p_source_branch_id::text || ':' || p_destination_branch_id::text || ':' || p_items::text);
  select id,status,payload_fingerprint into v_id,v_status,v_existing_fingerprint from public.stock_transfers where idempotency_key=p_idempotency_key;
  if found then
    if v_existing_fingerprint <> v_fingerprint then raise exception 'idempotency_key_payload_mismatch'; end if;
    return jsonb_build_object('id',v_id,'status',v_status,'replayed',true);
  end if;
  if not exists(select 1 from public.branches where id=p_source_branch_id and status='active') or not exists(select 1 from public.branches where id=p_destination_branch_id and status='active') then raise exception 'inactive_or_missing_branch'; end if;
  insert into public.stock_transfers(transfer_number,source_branch_id,destination_branch_id,idempotency_key,payload_fingerprint,notes,requested_by)
  values (p_transfer_number,p_source_branch_id,p_destination_branch_id,p_idempotency_key,v_fingerprint,nullif(trim(p_notes),''),p_actor_user_id) returning id into v_id;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_item_id := (v_item->>'inventory_item_id')::uuid; v_qty := (v_item->>'quantity')::numeric;
    if v_item_id is null or v_qty is null or v_qty <= 0 or v_qty > 100000000 then raise exception 'invalid_transfer_item'; end if;
    if not exists(select 1 from public.inventory_items where id=v_item_id and is_active=true) then raise exception 'inactive_or_missing_inventory_item'; end if;
    insert into public.stock_transfer_items(transfer_id,inventory_item_id,quantity) values(v_id,v_item_id,v_qty);
    v_count := v_count + 1;
  end loop;
  if v_count <> jsonb_array_length(p_items) then raise exception 'duplicate_transfer_items'; end if;
  return jsonb_build_object('id',v_id,'status','draft','replayed',false);
end; $$;

create or replace function public.erp_transition_stock_transfer(p_transfer_id uuid, p_actor_user_id uuid, p_transition text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_transfer public.stock_transfers%rowtype; v_item record; v_balance numeric; v_count integer := 0;
begin
  if p_transition is null or p_transition not in ('ship','receive','cancel') then raise exception 'invalid_transfer_transition'; end if;
  select * into v_transfer from public.stock_transfers where id=p_transfer_id for update;
  if not found then raise exception 'stock_transfer_not_found'; end if;
  if (p_transition='ship' and v_transfer.status='shipped') or (p_transition='receive' and v_transfer.status='received') or (p_transition='cancel' and v_transfer.status='cancelled') then
    return jsonb_build_object('id',p_transfer_id,'status',v_transfer.status,'replayed',true);
  end if;
  if p_transition='ship' then
    if v_transfer.status <> 'draft' then raise exception 'stock_transfer_not_draft'; end if;
    for v_item in select inventory_item_id,quantity from public.stock_transfer_items where transfer_id=p_transfer_id order by inventory_item_id loop
      insert into public.branch_inventory(branch_id,inventory_item_id,on_hand) values(v_transfer.source_branch_id,v_item.inventory_item_id,0) on conflict(branch_id,inventory_item_id) do nothing;
      select on_hand into v_balance from public.branch_inventory where branch_id=v_transfer.source_branch_id and inventory_item_id=v_item.inventory_item_id for update;
      if v_balance < v_item.quantity then raise exception 'insufficient_stock_for_transfer'; end if;
      update public.branch_inventory set on_hand=on_hand-v_item.quantity,updated_at=now() where branch_id=v_transfer.source_branch_id and inventory_item_id=v_item.inventory_item_id;
      insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
      values(v_transfer.source_branch_id,v_item.inventory_item_id,'transfer_out',v_item.quantity,'stock_transfer',p_transfer_id,'Transfer '||v_transfer.transfer_number,p_actor_user_id);
      v_count := v_count+1;
    end loop;
    if v_count=0 then raise exception 'empty_stock_transfer'; end if;
    update public.stock_transfers set status='shipped',shipped_by=p_actor_user_id,shipped_at=now(),updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','shipped');
  elsif p_transition='receive' then
    if v_transfer.status <> 'shipped' then raise exception 'stock_transfer_not_shipped'; end if;
    for v_item in select inventory_item_id,quantity from public.stock_transfer_items where transfer_id=p_transfer_id order by inventory_item_id loop
      insert into public.branch_inventory(branch_id,inventory_item_id,on_hand) values(v_transfer.destination_branch_id,v_item.inventory_item_id,0) on conflict(branch_id,inventory_item_id) do nothing;
      perform 1 from public.branch_inventory where branch_id=v_transfer.destination_branch_id and inventory_item_id=v_item.inventory_item_id for update;
      update public.branch_inventory set on_hand=on_hand+v_item.quantity,updated_at=now() where branch_id=v_transfer.destination_branch_id and inventory_item_id=v_item.inventory_item_id;
      insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
      values(v_transfer.destination_branch_id,v_item.inventory_item_id,'transfer_in',v_item.quantity,'stock_transfer',p_transfer_id,'Transfer '||v_transfer.transfer_number,p_actor_user_id);
    end loop;
    update public.stock_transfers set status='received',received_by=p_actor_user_id,received_at=now(),updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','received');
  else
    if v_transfer.status <> 'draft' then raise exception 'only_draft_transfer_can_be_cancelled'; end if;
    update public.stock_transfers set status='cancelled',updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','cancelled');
  end if;
end; $$;

create or replace function public.erp_create_stock_count(
  p_count_number text, p_branch_id uuid, p_items jsonb, p_actor_user_id uuid, p_idempotency_key text, p_notes text default null
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_id uuid; v_status text; v_fingerprint text; v_existing_fingerprint text; v_item jsonb; v_item_id uuid; v_expected numeric; v_count integer := 0;
begin
  if p_branch_id is null or not exists(select 1 from public.branches where id=p_branch_id and status='active') then raise exception 'inactive_or_missing_branch'; end if;
  if p_idempotency_key is null or length(trim(p_idempotency_key)) < 8 or length(p_idempotency_key) > 160 then raise exception 'invalid_idempotency_key'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 1000 then raise exception 'invalid_stock_count_items'; end if;
  v_fingerprint := md5(p_branch_id::text || ':' || p_items::text);
  select id,status,payload_fingerprint into v_id,v_status,v_existing_fingerprint from public.stock_counts where idempotency_key=p_idempotency_key;
  if found then
    if v_existing_fingerprint <> v_fingerprint then raise exception 'idempotency_key_payload_mismatch'; end if;
    return jsonb_build_object('id',v_id,'status',v_status,'replayed',true);
  end if;
  insert into public.stock_counts(count_number,branch_id,idempotency_key,payload_fingerprint,notes,counted_by)
  values(p_count_number,p_branch_id,p_idempotency_key,v_fingerprint,nullif(trim(p_notes),''),p_actor_user_id) returning id into v_id;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_item_id := (v_item->>'inventory_item_id')::uuid;
    if v_item_id is null or not exists(select 1 from public.inventory_items where id=v_item_id and is_active=true) then raise exception 'inactive_or_missing_inventory_item'; end if;
    insert into public.branch_inventory(branch_id,inventory_item_id,on_hand) values(p_branch_id,v_item_id,0) on conflict(branch_id,inventory_item_id) do nothing;
    select on_hand into v_expected from public.branch_inventory where branch_id=p_branch_id and inventory_item_id=v_item_id;
    insert into public.stock_count_items(stock_count_id,inventory_item_id,expected_quantity) values(v_id,v_item_id,v_expected);
    v_count := v_count+1;
  end loop;
  if v_count <> jsonb_array_length(p_items) then raise exception 'duplicate_stock_count_items'; end if;
  return jsonb_build_object('id',v_id,'status','draft','replayed',false);
end; $$;

create or replace function public.erp_update_stock_count_item(p_count_id uuid, p_item_id uuid, p_counted_quantity numeric)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare v_status text;
begin
  if p_counted_quantity is null or p_counted_quantity < 0 or p_counted_quantity > 100000000 then raise exception 'invalid_counted_quantity'; end if;
  select status into v_status from public.stock_counts where id=p_count_id for update;
  if not found then raise exception 'stock_count_not_found'; end if;
  if v_status <> 'draft' then raise exception 'stock_count_not_draft'; end if;
  update public.stock_count_items set counted_quantity=p_counted_quantity,updated_at=now() where id=p_item_id and stock_count_id=p_count_id;
  if not found then raise exception 'stock_count_item_not_found'; end if;
  return true;
end; $$;

create or replace function public.erp_post_stock_count(p_count_id uuid, p_actor_user_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_count public.stock_counts%rowtype; v_item record; v_current numeric; v_delta numeric; v_posted integer := 0;
begin
  select * into v_count from public.stock_counts where id=p_count_id for update;
  if not found then raise exception 'stock_count_not_found'; end if;
  if v_count.status='posted' then return jsonb_build_object('id',p_count_id,'status','posted','replayed',true); end if;
  if v_count.status <> 'draft' then raise exception 'stock_count_not_draft'; end if;
  if exists(select 1 from public.stock_count_items where stock_count_id=p_count_id and counted_quantity is null) then raise exception 'stock_count_items_incomplete'; end if;
  for v_item in select inventory_item_id,expected_quantity,counted_quantity from public.stock_count_items where stock_count_id=p_count_id order by inventory_item_id loop
    insert into public.branch_inventory(branch_id,inventory_item_id,on_hand) values(v_count.branch_id,v_item.inventory_item_id,0) on conflict(branch_id,inventory_item_id) do nothing;
    select on_hand into v_current from public.branch_inventory where branch_id=v_count.branch_id and inventory_item_id=v_item.inventory_item_id for update;
    v_delta := v_item.counted_quantity-v_current;
    if v_delta <> 0 then
      update public.branch_inventory set on_hand=v_item.counted_quantity,updated_at=now() where branch_id=v_count.branch_id and inventory_item_id=v_item.inventory_item_id;
      insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
      values(v_count.branch_id,v_item.inventory_item_id,case when v_delta>0 then 'adjustment_in' else 'adjustment_out' end,abs(v_delta),'stock_count',p_count_id,'Cycle count '||v_count.count_number||'; snapshot='||v_item.expected_quantity||'; before='||v_current,p_actor_user_id);
    end if;
    v_posted := v_posted+1;
  end loop;
  update public.stock_counts set status='posted',posted_by=p_actor_user_id,posted_at=now(),updated_at=now() where id=p_count_id;
  return jsonb_build_object('id',p_count_id,'status','posted','items_posted',v_posted);
end; $$;

revoke all on function public.erp_create_stock_transfer(text,uuid,uuid,jsonb,uuid,text,text) from public, anon, authenticated;
revoke all on function public.erp_transition_stock_transfer(uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.erp_create_stock_count(text,uuid,jsonb,uuid,text,text) from public, anon, authenticated;
revoke all on function public.erp_post_stock_count(uuid,uuid) from public, anon, authenticated;
revoke all on function public.erp_update_stock_count_item(uuid,uuid,numeric) from public, anon, authenticated;
grant execute on function public.erp_create_stock_transfer(text,uuid,uuid,jsonb,uuid,text,text) to service_role;
grant execute on function public.erp_transition_stock_transfer(uuid,uuid,text) to service_role;
grant execute on function public.erp_create_stock_count(text,uuid,jsonb,uuid,text,text) to service_role;
grant execute on function public.erp_post_stock_count(uuid,uuid) to service_role;
grant execute on function public.erp_update_stock_count_item(uuid,uuid,numeric) to service_role;
```

## 20261022130135 — stock_transfer_approval_pick_reconcile

- Current source candidate: `supabase/migrations/20261022130135_stock_transfer_approval_pick_reconcile.sql`
- Applied body MD5: `41a01ae3015b1b138bc33223f3fb940a`
- Applied body length: 6599 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
alter table public.stock_transfers drop constraint if exists stock_transfers_status_check;
alter table public.stock_transfers add constraint stock_transfers_status_check check (status = any (array['draft','approved','picked','shipped','received','reconciled','cancelled']::text[]));

create or replace function public.erp_transition_stock_transfer(p_transfer_id uuid, p_actor_user_id uuid, p_transition text)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_transfer public.stock_transfers%rowtype;
  v_item record;
  v_balance numeric;
  v_count integer := 0;
begin
  if p_transition is null or p_transition not in ('approve','pick','ship','receive','reconcile','cancel') then
    raise exception 'invalid_transfer_transition';
  end if;

  select * into v_transfer from public.stock_transfers where id=p_transfer_id for update;
  if not found then raise exception 'stock_transfer_not_found'; end if;

  if (p_transition='approve' and v_transfer.status='approved')
    or (p_transition='pick' and v_transfer.status='picked')
    or (p_transition='ship' and v_transfer.status='shipped')
    or (p_transition='receive' and v_transfer.status='received')
    or (p_transition='reconcile' and v_transfer.status='reconciled')
    or (p_transition='cancel' and v_transfer.status='cancelled') then
    return jsonb_build_object('id',p_transfer_id,'status',v_transfer.status,'replayed',true);
  end if;

  if p_transition='approve' then
    if v_transfer.status <> 'draft' then raise exception 'stock_transfer_not_draft'; end if;
    update public.stock_transfers set status='approved',updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','approved');
  elsif p_transition='pick' then
    if v_transfer.status <> 'approved' then raise exception 'stock_transfer_not_approved'; end if;
    update public.stock_transfers set status='picked',updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','picked');
  elsif p_transition='ship' then
    if v_transfer.status <> 'picked' then raise exception 'stock_transfer_not_picked'; end if;
    for v_item in select inventory_item_id,quantity from public.stock_transfer_items where transfer_id=p_transfer_id order by inventory_item_id loop
      insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
      values(v_transfer.source_branch_id,v_item.inventory_item_id,0)
      on conflict(branch_id,inventory_item_id) do nothing;
      select on_hand into v_balance from public.branch_inventory
      where branch_id=v_transfer.source_branch_id and inventory_item_id=v_item.inventory_item_id for update;
      if v_balance < v_item.quantity then raise exception 'insufficient_stock_for_transfer'; end if;
      update public.branch_inventory set on_hand=on_hand-v_item.quantity,updated_at=now()
      where branch_id=v_transfer.source_branch_id and inventory_item_id=v_item.inventory_item_id;
      insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
      values(v_transfer.source_branch_id,v_item.inventory_item_id,'transfer_out',v_item.quantity,'stock_transfer',p_transfer_id,'Transfer '||v_transfer.transfer_number,p_actor_user_id);
      v_count := v_count+1;
    end loop;
    if v_count=0 then raise exception 'empty_stock_transfer'; end if;
    update public.stock_transfers set status='shipped',shipped_by=p_actor_user_id,shipped_at=now(),updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','shipped');
  elsif p_transition='receive' then
    if v_transfer.status <> 'shipped' then raise exception 'stock_transfer_not_shipped'; end if;
    for v_item in select inventory_item_id,quantity from public.stock_transfer_items where transfer_id=p_transfer_id order by inventory_item_id loop
      insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
      values(v_transfer.destination_branch_id,v_item.inventory_item_id,0)
      on conflict(branch_id,inventory_item_id) do nothing;
      perform 1 from public.branch_inventory
      where branch_id=v_transfer.destination_branch_id and inventory_item_id=v_item.inventory_item_id for update;
      update public.branch_inventory set on_hand=on_hand+v_item.quantity,updated_at=now()
      where branch_id=v_transfer.destination_branch_id and inventory_item_id=v_item.inventory_item_id;
      insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
      values(v_transfer.destination_branch_id,v_item.inventory_item_id,'transfer_in',v_item.quantity,'stock_transfer',p_transfer_id,'Transfer '||v_transfer.transfer_number,p_actor_user_id);
    end loop;
    update public.stock_transfers set status='received',received_by=p_actor_user_id,received_at=now(),updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','received');
  elsif p_transition='reconcile' then
    if v_transfer.status <> 'received' then raise exception 'stock_transfer_not_received'; end if;
    if exists (
      select 1 from public.stock_transfer_items i
      where i.transfer_id=p_transfer_id
        and (not exists(select 1 from public.stock_movements m where m.reference_type='stock_transfer' and m.reference_id=p_transfer_id and m.branch_id=v_transfer.source_branch_id and m.inventory_item_id=i.inventory_item_id and m.movement_type='transfer_out')
          or not exists(select 1 from public.stock_movements m where m.reference_type='stock_transfer' and m.reference_id=p_transfer_id and m.branch_id=v_transfer.destination_branch_id and m.inventory_item_id=i.inventory_item_id and m.movement_type='transfer_in'))
    ) then raise exception 'stock_transfer_ledger_incomplete'; end if;
    update public.stock_transfers set status='reconciled',updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','reconciled');
  else
    if v_transfer.status not in ('draft','approved','picked') then raise exception 'only_unshipped_transfer_can_be_cancelled'; end if;
    update public.stock_transfers set status='cancelled',updated_at=now() where id=p_transfer_id;
    return jsonb_build_object('id',p_transfer_id,'status','cancelled');
  end if;
end;
$function$;

revoke all on function public.erp_transition_stock_transfer(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.erp_transition_stock_transfer(uuid,uuid,text) to service_role;
```

## 20261124121053 — atomic_admin_permission_audit

- Current source candidate: `supabase/migrations/20261124121053_atomic_admin_permission_audit.sql`
- Applied body MD5: `a2c2922832384d88aed66a0e10a91b63`
- Applied body length: 2905 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
create or replace function public.dlice_update_admin_permissions_audited(
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_permissions jsonb
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_previous_permissions jsonb;
  v_next_permissions jsonb;
  v_target_role text;
begin
  if (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;

  if p_actor_user_id is null or p_target_user_id is null
    or not exists (select 1 from auth.users where id = p_actor_user_id) then
    raise exception 'valid_actor_and_target_required' using errcode = '22023';
  end if;

  if jsonb_typeof(p_permissions) is distinct from 'array'
    or jsonb_array_length(p_permissions) > 13
    or exists (
      select 1
      from jsonb_array_elements(p_permissions) as item(value)
      where jsonb_typeof(item.value) is distinct from 'string'
        or item.value #>> '{}' not in (
          'orders', 'catalog', 'finance', 'reports', 'settings', 'staff',
          'branches', 'inventory', 'procurement', 'pos', 'audit', 'hr', 'production'
        )
    ) then
    raise exception 'invalid_permissions' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(permission order by permission), '[]'::jsonb)
  into v_next_permissions
  from (
    select distinct value as permission
    from jsonb_array_elements_text(p_permissions) as permissions(value)
  ) normalized;

  select role, permissions
  into v_target_role, v_previous_permissions
  from public.admin_profiles
  where user_id = p_target_user_id
  for update;

  if not found then
    raise exception 'staff_profile_not_found' using errcode = 'P0002';
  end if;

  if v_target_role = 'owner' then
    raise exception 'owner_permissions_are_not_editable' using errcode = '55000';
  end if;

  if coalesce(v_previous_permissions, '[]'::jsonb) = v_next_permissions then
    return jsonb_build_object('ok', true, 'changed', false, 'permissions', v_next_permissions);
  end if;

  update public.admin_profiles
  set permissions = v_next_permissions,
      updated_at = now()
  where user_id = p_target_user_id;

  insert into public.admin_audit_logs (
    actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_actor_user_id,
    'update_admin_permissions',
    'admin_profile',
    p_target_user_id::text,
    jsonb_build_object(
      'previous_permissions', coalesce(v_previous_permissions, '[]'::jsonb),
      'new_permissions', v_next_permissions
    )
  );

  return jsonb_build_object('ok', true, 'changed', true, 'permissions', v_next_permissions);
end;
$function$;

revoke all on function public.dlice_update_admin_permissions_audited(uuid, uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.dlice_update_admin_permissions_audited(uuid, uuid, jsonb)
  to service_role;
```

## 20261124121118 — atomic_admin_profile_mutation_audit

- Current source candidate: `supabase/migrations/20261124121118_atomic_admin_profile_mutation_audit.sql`
- Applied body MD5: `13a2537ec200f5159d4138ce8166d7b0`
- Applied body length: 12498 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
CREATE OR REPLACE FUNCTION public.dlice_create_admin_profile_audited(
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_username text,
  p_display_name text,
  p_permissions jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_next_permissions jsonb;
  v_existing public.admin_profiles%ROWTYPE;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_actor_user_id)
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_target_user_id)
     OR p_username IS NULL OR length(p_username) < 3 OR length(p_username) > 32
     OR p_username !~ '^[a-z0-9._-]+$'
     OR p_display_name IS NULL OR length(trim(p_display_name)) < 1 OR length(p_display_name) > 120
  THEN
    RAISE EXCEPTION 'invalid_admin_profile_details' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_permissions) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_permissions) > 13
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(p_permissions) AS item(value)
       WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'string'
         OR item.value #>> '{}' NOT IN (
           'orders','catalog','finance','reports','settings','staff','branches',
           'inventory','procurement','pos','audit','hr','production'
         )
     )
  THEN
    RAISE EXCEPTION 'invalid_permissions' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(permission ORDER BY permission),'[]'::jsonb)
    INTO v_next_permissions
  FROM (
    SELECT DISTINCT value AS permission
    FROM jsonb_array_elements_text(p_permissions) AS permissions(value)
  ) normalized;

  SELECT * INTO v_existing
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.username=p_username
       AND v_existing.role='sales_admin'
       AND v_existing.display_name=p_display_name
       AND v_existing.is_active IS TRUE
       AND coalesce(v_existing.permissions,'[]'::jsonb)=v_next_permissions
    THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'user_id',p_target_user_id);
    END IF;
    RAISE EXCEPTION 'admin_profile_conflict' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.admin_profiles
    (user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  VALUES
    (p_target_user_id,p_username,'sales_admin',p_display_name,true,v_next_permissions,now(),now());

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'create_admin_account','admin_profile',p_target_user_id::text,
     jsonb_build_object('before',NULL,'after',jsonb_build_object(
       'username',p_username,'role','sales_admin','display_name',p_display_name,
       'is_active',true,'permissions',v_next_permissions)));

  RETURN jsonb_build_object('ok',true,'changed',true,'user_id',p_target_user_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dlice_update_admin_profile_role_audited(
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_next_role text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_previous_role text;
  v_assignment_count integer := 0;
  v_valid_assignment_count integer := 0;
  v_has_owner_membership boolean := false;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_actor_user_id)
     OR p_next_role IS NULL OR p_next_role NOT IN ('sales_admin','branch_worker')
  THEN
    RAISE EXCEPTION 'invalid_admin_role_change' USING ERRCODE = '22023';
  END IF;

  SELECT role INTO v_previous_role
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'admin_profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_previous_role='owner' THEN
    RAISE EXCEPTION 'owner_role_is_not_editable' USING ERRCODE = '55000';
  END IF;
  IF v_previous_role=p_next_role THEN
    RETURN jsonb_build_object('ok',true,'changed',false,'profile_role',p_next_role);
  END IF;

  IF p_next_role='branch_worker' THEN
    SELECT EXISTS (
      SELECT 1 FROM public.tenant_memberships
      WHERE user_id=p_target_user_id AND status='active'
        AND role IN ('tenant_owner','tenant_admin')
    ) INTO v_has_owner_membership;
    IF v_has_owner_membership THEN
      RAISE EXCEPTION 'tenant_admin_cannot_be_branch_worker' USING ERRCODE = '23514';
    END IF;

    SELECT count(*),
           count(*) FILTER (WHERE EXISTS (
             SELECT 1 FROM public.tenant_memberships tm
             WHERE tm.user_id=p_target_user_id
               AND tm.tenant_id=b.tenant_id
               AND tm.status='active'
           ))
      INTO v_assignment_count,v_valid_assignment_count
    FROM public.branch_assignments ba
    JOIN public.branches b ON b.id=ba.branch_id
    WHERE ba.user_id=p_target_user_id
      AND ba.employment_status='active'
      AND ba.starts_on <= current_date
      AND (ba.ends_on IS NULL OR ba.ends_on >= current_date);

    IF v_assignment_count=0 THEN
      RAISE EXCEPTION 'branch_assignment_required' USING ERRCODE = '23514';
    END IF;
    IF v_valid_assignment_count <> v_assignment_count THEN
      RAISE EXCEPTION 'cross_tenant_branch_assignment' USING ERRCODE = '23514';
    END IF;
  END IF;

  UPDATE public.admin_profiles
  SET role=p_next_role,updated_at=now()
  WHERE user_id=p_target_user_id;

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'set_staff_profile_role','admin_profile',p_target_user_id::text,
     jsonb_build_object('previous_role',v_previous_role,'new_role',p_next_role));

  RETURN jsonb_build_object('ok',true,'changed',true,'profile_role',p_next_role);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dlice_set_admin_profile_active_audited(
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_is_active boolean
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_previous_active boolean;
  v_target_role text;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL OR p_is_active IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_actor_user_id)
  THEN
    RAISE EXCEPTION 'invalid_admin_active_change' USING ERRCODE = '22023';
  END IF;

  SELECT role,is_active INTO v_target_role,v_previous_active
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'admin_profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role='owner' THEN
    RAISE EXCEPTION 'owner_active_state_is_not_editable' USING ERRCODE = '55000';
  END IF;
  IF v_previous_active=p_is_active THEN
    RETURN jsonb_build_object('ok',true,'changed',false,'is_active',p_is_active);
  END IF;

  UPDATE public.admin_profiles
  SET is_active=p_is_active,updated_at=now()
  WHERE user_id=p_target_user_id;

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'set_admin_active_status','admin_profile',p_target_user_id::text,
     jsonb_build_object('previous_is_active',v_previous_active,'new_is_active',p_is_active));

  RETURN jsonb_build_object('ok',true,'changed',true,'is_active',p_is_active);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dlice_begin_admin_password_reset_audit(
  p_actor_user_id uuid,
  p_target_user_id uuid
) RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_target_role text;
  v_audit_id uuid;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_target_user_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_actor_user_id)
  THEN
    RAISE EXCEPTION 'valid_actor_and_target_required' USING ERRCODE = '22023';
  END IF;

  SELECT role INTO v_target_role
  FROM public.admin_profiles
  WHERE user_id=p_target_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'staff_profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role='owner' THEN
    RAISE EXCEPTION 'owner_password_is_not_editable' USING ERRCODE = '55000';
  END IF;

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'admin_password_reset_started','admin_profile',p_target_user_id::text,
     jsonb_build_object('status','pending','password_reset',true))
  RETURNING id INTO v_audit_id;

  RETURN v_audit_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.dlice_finish_admin_password_reset_audit(
  p_actor_user_id uuid,
  p_audit_log_id uuid,
  p_succeeded boolean,
  p_error_code text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_event public.admin_audit_logs%ROWTYPE;
  v_next_status text;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_audit_log_id IS NULL OR p_succeeded IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id=p_actor_user_id)
  THEN
    RAISE EXCEPTION 'invalid_password_reset_audit_details' USING ERRCODE = '22023';
  END IF;
  IF p_error_code IS NOT NULL AND (
    length(p_error_code)>80 OR p_error_code ~ '[^A-Za-z0-9_.-]'
  ) THEN
    RAISE EXCEPTION 'invalid_password_reset_error_code' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_event
  FROM public.admin_audit_logs
  WHERE id=p_audit_log_id
    AND actor_user_id=p_actor_user_id
    AND entity_type='admin_profile'
    AND action IN ('admin_password_reset_started','reset_admin_password','reset_admin_password_failed')
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'password_reset_audit_event_not_found' USING ERRCODE = 'P0002';
  END IF;

  v_next_status := CASE WHEN p_succeeded THEN 'succeeded' ELSE 'failed' END;
  IF v_event.metadata->>'status' IS DISTINCT FROM 'pending' THEN
    IF v_event.metadata->>'status'=v_next_status THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'status',v_next_status,'audit_id',v_event.id);
    END IF;
    RAISE EXCEPTION 'password_reset_audit_already_finalized' USING ERRCODE = '55000';
  END IF;

  UPDATE public.admin_audit_logs
  SET action=CASE WHEN p_succeeded THEN 'reset_admin_password' ELSE 'reset_admin_password_failed' END,
      metadata=metadata || jsonb_build_object(
        'status',v_next_status,
        'password_reset',p_succeeded,
        'error_code',CASE WHEN p_succeeded THEN NULL ELSE coalesce(p_error_code,'auth_admin_update_failed') END
      )
  WHERE id=p_audit_log_id;

  RETURN jsonb_build_object('ok',true,'changed',true,'status',v_next_status,'audit_id',p_audit_log_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)
  FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_update_admin_profile_role_audited(uuid,uuid,text)
  FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)
  FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_update_admin_profile_role_audited(uuid,uuid,text)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)
  TO service_role;

REVOKE ALL ON FUNCTION public.dlice_begin_admin_password_reset_audit(uuid,uuid)
  FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)
  FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_begin_admin_password_reset_audit(uuid,uuid)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)
  TO service_role;
```

## 20261124121124 — atomic_branch_assignment_audit

- Current source candidate: `supabase/migrations/20261124121124_atomic_branch_assignment_audit.sql`
- Applied body MD5: `35d75ca4fda07ccce488d6832f63a817`
- Applied body length: 5421 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
CREATE OR REPLACE FUNCTION public.dlice_save_branch_assignment_audited(
  p_actor_user_id uuid,
  p_branch_id uuid,
  p_user_id uuid,
  p_job_position_id uuid,
  p_employment_status text,
  p_starts_on date,
  p_ends_on date DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_tenant_id uuid;
  v_branch_status text;
  v_tenant_status text;
  v_actor_role text;
  v_target_role text;
  v_membership_status text;
  v_position_active boolean;
  v_existing public.branch_assignments%ROWTYPE;
  v_assignment public.branch_assignments%ROWTYPE;
  v_changed boolean := false;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role_required' USING ERRCODE = '42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_branch_id IS NULL OR p_user_id IS NULL
     OR p_job_position_id IS NULL OR p_employment_status IS NULL OR p_starts_on IS NULL
     OR p_employment_status NOT IN ('active','on_leave','inactive')
     OR (p_ends_on IS NOT NULL AND p_ends_on < p_starts_on)
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_actor_user_id)
     OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_user_id)
  THEN
    RAISE EXCEPTION 'invalid_branch_assignment_details' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.admin_profiles ap
    JOIN auth.users u ON u.id = ap.user_id
    WHERE ap.user_id = p_actor_user_id
      AND ap.role = 'owner'
      AND coalesce(u.raw_app_meta_data->>'platform_owner','false') = 'true'
  ) THEN
    RAISE EXCEPTION 'platform_owner_required' USING ERRCODE = '42501';
  END IF;

  SELECT tenant_id,status INTO v_tenant_id,v_branch_status
  FROM public.branches
  WHERE id = p_branch_id
  FOR SHARE;
  IF NOT FOUND OR v_branch_status NOT IN ('planned','active') THEN
    RAISE EXCEPTION 'branch_not_assignable' USING ERRCODE = 'P0002';
  END IF;
  SELECT status INTO v_tenant_status
  FROM public.tenants
  WHERE id = v_tenant_id
  FOR SHARE;
  IF NOT FOUND OR v_tenant_status NOT IN ('active','trial') THEN
    RAISE EXCEPTION 'tenant_not_active_for_assignments' USING ERRCODE = '55000';
  END IF;

  SELECT role INTO v_target_role
  FROM public.admin_profiles
  WHERE user_id = p_user_id
  FOR SHARE;
  IF NOT FOUND OR v_target_role = 'owner' THEN
    RAISE EXCEPTION 'staff_profile_not_assignable' USING ERRCODE = 'P0002';
  END IF;

  SELECT is_active INTO v_position_active
  FROM public.job_positions
  WHERE id = p_job_position_id
  FOR SHARE;
  IF NOT FOUND OR v_position_active IS NOT TRUE THEN
    RAISE EXCEPTION 'job_position_not_active' USING ERRCODE = '22023';
  END IF;

  SELECT status INTO v_membership_status
  FROM public.tenant_memberships
  WHERE tenant_id = v_tenant_id AND user_id = p_user_id
  FOR SHARE;
  IF p_employment_status IN ('active','on_leave')
     AND (NOT FOUND OR v_membership_status <> 'active') THEN
    RAISE EXCEPTION 'active_tenant_membership_required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_existing
  FROM public.branch_assignments
  WHERE branch_id = p_branch_id
    AND user_id = p_user_id
    AND job_position_id = p_job_position_id
  FOR UPDATE;

  IF p_employment_status = 'inactive' AND NOT FOUND AND v_membership_status IS NULL THEN
    RAISE EXCEPTION 'tenant_membership_required' USING ERRCODE = '42501';
  END IF;

  IF FOUND THEN
    IF v_existing.employment_status = p_employment_status
       AND v_existing.starts_on = p_starts_on
       AND v_existing.ends_on IS NOT DISTINCT FROM p_ends_on
    THEN
      RETURN jsonb_build_object('ok',true,'changed',false,'assignment',to_jsonb(v_existing));
    END IF;

    UPDATE public.branch_assignments
    SET employment_status = p_employment_status,
        starts_on = p_starts_on,
        ends_on = p_ends_on,
        assigned_by = p_actor_user_id,
        updated_at = now()
    WHERE id = v_existing.id
    RETURNING * INTO v_assignment;
  ELSE
    INSERT INTO public.branch_assignments
      (branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by,created_at,updated_at)
    VALUES
      (p_branch_id,p_user_id,p_job_position_id,p_employment_status,p_starts_on,p_ends_on,p_actor_user_id,now(),now())
    RETURNING * INTO v_assignment;
  END IF;

  INSERT INTO public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  VALUES
    (p_actor_user_id,'erp_assign_job_position','branch_assignment',v_assignment.id::text,
     jsonb_build_object(
       'tenant_id',v_tenant_id,
       'branch_id',p_branch_id,
       'user_id',p_user_id,
       'job_position_id',p_job_position_id,
       'previous',CASE WHEN v_existing.id IS NULL THEN NULL ELSE jsonb_build_object(
         'employment_status',v_existing.employment_status,
         'starts_on',v_existing.starts_on,
         'ends_on',v_existing.ends_on
       ) END,
       'next',jsonb_build_object(
         'employment_status',p_employment_status,
         'starts_on',p_starts_on,
         'ends_on',p_ends_on
       )
     ));

  v_changed := true;
  RETURN jsonb_build_object('ok',true,'changed',v_changed,'assignment',to_jsonb(v_assignment));
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)
  FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)
  TO service_role;
```

## 20261124134101 — 20261124193500_pos_checkout_lifecycle

- Current source candidate: `supabase/migrations/20261124134101_20261124193500_pos_checkout_lifecycle.sql`
- Applied body MD5: `88fa0a4c95f558382126a356759b3bfc`
- Applied body length: 19676 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
BEGIN;

-- A sale remains paid only when its complete tender allocation has been committed.
-- The split wrapper uses the existing atomic sale/idempotency/stock routine, then records
-- the tender breakdown in the same transaction and adjusts cash drawer expectations.
ALTER TABLE public.pos_sales
  DROP CONSTRAINT IF EXISTS pos_sales_payment_method_check;
ALTER TABLE public.pos_sales
  ADD CONSTRAINT pos_sales_payment_method_check
  CHECK (payment_method = ANY (ARRAY['cash','bank_transfer','qris','split']));

ALTER TABLE public.pos_sales
  ADD CONSTRAINT pos_sales_id_branch_id_key UNIQUE (id, branch_id);
ALTER TABLE public.pos_shifts
  ADD CONSTRAINT pos_shifts_id_branch_id_key UNIQUE (id, branch_id);

CREATE TABLE public.pos_sale_tenders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sale_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  tender_sequence smallint NOT NULL CHECK (tender_sequence BETWEEN 1 AND 5),
  payment_method text NOT NULL CHECK (payment_method IN ('cash','bank_transfer','qris')),
  amount_idr bigint NOT NULL CHECK (amount_idr > 0),
  reference text,
  created_by uuid NOT NULL REFERENCES public.admin_profiles(user_id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pos_sale_tenders_sale_branch_fkey
    FOREIGN KEY (sale_id, branch_id)
    REFERENCES public.pos_sales(id, branch_id) ON DELETE RESTRICT,
  CONSTRAINT pos_sale_tenders_sale_sequence_key UNIQUE (sale_id, tender_sequence)
);
CREATE INDEX pos_sale_tenders_branch_created_idx
  ON public.pos_sale_tenders (branch_id, created_at DESC);
CREATE INDEX pos_sale_tenders_sale_id_idx
  ON public.pos_sale_tenders (sale_id);

CREATE TABLE public.pos_checkout_idempotency_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL REFERENCES public.admin_profiles(user_id) ON DELETE RESTRICT,
  idempotency_key text NOT NULL CHECK (length(idempotency_key) BETWEEN 8 AND 120),
  payload_fingerprint text NOT NULL CHECK (payload_fingerprint ~ '^[0-9a-f]{64}$'),
  response jsonb NOT NULL CHECK (jsonb_typeof(response) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pos_checkout_idempotency_actor_key
    UNIQUE (branch_id, actor_user_id, idempotency_key)
);
CREATE INDEX pos_checkout_idempotency_created_idx
  ON public.pos_checkout_idempotency_requests (created_at);

CREATE TABLE public.pos_held_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  shift_id uuid NOT NULL,
  actor_user_id uuid NOT NULL REFERENCES public.admin_profiles(user_id) ON DELETE RESTRICT,
  hold_key text NOT NULL CHECK (length(hold_key) BETWEEN 8 AND 120),
  payload_fingerprint text NOT NULL CHECK (payload_fingerprint ~ '^[0-9a-f]{64}$'),
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
  status text NOT NULL DEFAULT 'held'
    CHECK (status IN ('held','resumed','cancelled','expired')),
  held_at timestamptz NOT NULL DEFAULT now(),
  resumed_at timestamptz,
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '24 hours'),
  CONSTRAINT pos_held_orders_shift_branch_fkey
    FOREIGN KEY (shift_id, branch_id)
    REFERENCES public.pos_shifts(id, branch_id) ON DELETE RESTRICT,
  CONSTRAINT pos_held_orders_branch_actor_key
    UNIQUE (branch_id, actor_user_id, hold_key),
  CONSTRAINT pos_held_orders_resumed_at_check
    CHECK ((status = 'held' AND resumed_at IS NULL) OR (status <> 'held' AND resumed_at IS NOT NULL))
);
CREATE INDEX pos_held_orders_branch_status_idx
  ON public.pos_held_orders (branch_id, status, held_at DESC);

CREATE TABLE public.pos_sale_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sale_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  receipt_version integer NOT NULL DEFAULT 1 CHECK (receipt_version > 0),
  snapshot jsonb NOT NULL CHECK (jsonb_typeof(snapshot) = 'object'),
  created_by uuid NOT NULL REFERENCES public.admin_profiles(user_id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pos_sale_receipts_sale_key UNIQUE (sale_id),
  CONSTRAINT pos_sale_receipts_sale_branch_fkey
    FOREIGN KEY (sale_id, branch_id)
    REFERENCES public.pos_sales(id, branch_id) ON DELETE RESTRICT
);
CREATE INDEX pos_sale_receipts_branch_created_idx
  ON public.pos_sale_receipts (branch_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.prevent_pos_sale_receipt_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $function$
BEGIN
  RAISE EXCEPTION 'pos_sale_receipts_are_immutable';
END;
$function$;
CREATE TRIGGER pos_sale_receipts_immutable
  BEFORE UPDATE OR DELETE ON public.pos_sale_receipts
  FOR EACH ROW EXECUTE FUNCTION public.prevent_pos_sale_receipt_mutation();
REVOKE ALL ON FUNCTION public.prevent_pos_sale_receipt_mutation() FROM PUBLIC, anon, authenticated;

ALTER TABLE public.pos_sale_tenders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pos_checkout_idempotency_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pos_held_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pos_sale_receipts ENABLE ROW LEVEL SECURITY;

CREATE POLICY pos_sale_tenders_deny_direct_client_access
  ON public.pos_sale_tenders FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
CREATE POLICY pos_checkout_idempotency_requests_deny_direct_client_access
  ON public.pos_checkout_idempotency_requests FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
CREATE POLICY pos_held_orders_deny_direct_client_access
  ON public.pos_held_orders FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
CREATE POLICY pos_sale_receipts_deny_direct_client_access
  ON public.pos_sale_receipts FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);

REVOKE ALL ON public.pos_sale_tenders, public.pos_checkout_idempotency_requests,
  public.pos_held_orders, public.pos_sale_receipts FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT ON public.pos_sale_tenders,
  public.pos_checkout_idempotency_requests TO service_role;
GRANT SELECT, INSERT, UPDATE ON public.pos_held_orders TO service_role;
GRANT SELECT, INSERT ON public.pos_sale_receipts TO service_role;

CREATE OR REPLACE FUNCTION public.erp_create_pos_sale_split_tender_idempotent(
  p_branch_id uuid,
  p_shift_id uuid,
  p_items jsonb,
  p_discount_idr bigint,
  p_customer_reference text,
  p_notes text,
  p_actor_user_id uuid,
  p_idempotency_key text,
  p_tenders jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $function$
DECLARE
  v_fingerprint text;
  v_prior public.pos_checkout_idempotency_requests%rowtype;
  v_result jsonb;
  v_sale_id uuid;
  v_total bigint;
  v_tender_total bigint := 0;
  v_cash_total bigint := 0;
  v_count integer := 0;
  v_methods text[] := ARRAY[]::text[];
  v_tender jsonb;
  v_method text;
  v_amount bigint;
  v_inner_key text;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'service_role_required';
  END IF;
  IF p_idempotency_key IS NULL OR length(trim(p_idempotency_key)) < 8
     OR length(p_idempotency_key) > 120 THEN
    RAISE EXCEPTION 'invalid_idempotency_key';
  END IF;
  IF jsonb_typeof(p_tenders) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_tenders) < 2
     OR jsonb_array_length(p_tenders) > 5 THEN
    RAISE EXCEPTION 'invalid_split_tenders';
  END IF;
  v_fingerprint := encode(extensions.digest(jsonb_build_object(
    'branch_id', p_branch_id, 'shift_id', p_shift_id, 'items', p_items,
    'discount_idr', p_discount_idr, 'customer_reference', p_customer_reference,
    'notes', p_notes, 'tenders', p_tenders
  )::text, 'sha256'), 'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_branch_id::text || ':' || p_actor_user_id::text || ':' || p_idempotency_key, 0
  ));
  SELECT * INTO v_prior
  FROM public.pos_checkout_idempotency_requests
  WHERE branch_id = p_branch_id AND actor_user_id = p_actor_user_id
    AND idempotency_key = p_idempotency_key
  FOR UPDATE;
  IF FOUND THEN
    IF v_prior.payload_fingerprint <> v_fingerprint THEN
      RAISE EXCEPTION 'idempotency_key_payload_mismatch';
    END IF;
    RETURN v_prior.response || jsonb_build_object('idempotent_replay', true);
  END IF;

  FOR v_tender IN SELECT value FROM jsonb_array_elements(p_tenders) LOOP
    v_method := v_tender ->> 'payment_method';
    IF v_method IS NULL OR v_method NOT IN ('cash', 'bank_transfer', 'qris') THEN
      RAISE EXCEPTION 'invalid_tender_method';
    END IF;
    IF v_tender ->> 'amount_idr' IS NULL
       OR length(v_tender ->> 'amount_idr') = 0
       OR (v_tender ->> 'amount_idr') ~ '[^0-9]' THEN
      RAISE EXCEPTION 'invalid_tender_amount';
    END IF;
    v_amount := (v_tender ->> 'amount_idr')::bigint;
    IF v_amount <= 0 OR v_amount > 1000000000 THEN
      RAISE EXCEPTION 'invalid_tender_amount';
    END IF;
    v_tender_total := v_tender_total + v_amount;
    IF v_tender_total > 1000000000 THEN RAISE EXCEPTION 'invalid_tender_amount'; END IF;
    IF v_method = 'cash' THEN v_cash_total := v_cash_total + v_amount; END IF;
    IF NOT v_method = ANY(v_methods) THEN v_methods := array_append(v_methods, v_method); END IF;
    v_count := v_count + 1;
  END LOOP;
  IF cardinality(v_methods) < 2 THEN RAISE EXCEPTION 'split_requires_distinct_methods'; END IF;

  -- Reuse the proven atomic sale path for price, modifiers, stock, KDS, and base idempotency.
  -- The wrapper and its tender ledger share this transaction; any later validation failure rolls it back.
  v_inner_key := 'split:' || encode(extensions.digest(p_idempotency_key, 'sha256'), 'hex');
  v_result := public.erp_create_pos_sale_idempotent(
    p_branch_id, p_shift_id, p_items, 'bank_transfer', p_discount_idr,
    p_customer_reference, p_notes, p_actor_user_id, v_inner_key
  );
  v_sale_id := (v_result ->> 'sale_id')::uuid;
  v_total := (v_result ->> 'total_idr')::bigint;
  IF v_total <= 0 OR v_tender_total <> v_total THEN
    RAISE EXCEPTION 'split_tender_total_mismatch';
  END IF;

  UPDATE public.pos_sales
  SET payment_method = 'split'
  WHERE id = v_sale_id AND branch_id = p_branch_id;

  v_count := 0;
  FOR v_tender IN SELECT value FROM jsonb_array_elements(p_tenders) LOOP
    v_count := v_count + 1;
    INSERT INTO public.pos_sale_tenders (
      sale_id, branch_id, tender_sequence, payment_method, amount_idr, reference, created_by
    ) VALUES (
      v_sale_id, p_branch_id, v_count, v_tender ->> 'payment_method',
      (v_tender ->> 'amount_idr')::bigint,
      nullif(left(trim(coalesce(v_tender ->> 'reference', '')), 120), ''),
      p_actor_user_id
    );
  END LOOP;

  IF v_cash_total > 0 THEN
    UPDATE public.pos_shifts
    SET expected_cash_idr = expected_cash_idr + v_cash_total
    WHERE id = p_shift_id AND branch_id = p_branch_id AND status = 'open';
    IF NOT FOUND THEN RAISE EXCEPTION 'open_shift_required'; END IF;
  END IF;

  v_result := v_result || jsonb_build_object(
    'payment_method', 'split',
    'tenders', p_tenders,
    'total_idr', v_total
  );
  INSERT INTO public.pos_checkout_idempotency_requests (
    branch_id, actor_user_id, idempotency_key, payload_fingerprint, response
  ) VALUES (
    p_branch_id, p_actor_user_id, p_idempotency_key, v_fingerprint, v_result
  );
  RETURN v_result || jsonb_build_object('idempotent_replay', false);
END;
$function$;

CREATE OR REPLACE FUNCTION public.erp_hold_pos_order(
  p_branch_id uuid,
  p_shift_id uuid,
  p_actor_user_id uuid,
  p_hold_key text,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $function$
DECLARE
  v_fingerprint text;
  v_prior public.pos_held_orders%rowtype;
  v_created public.pos_held_orders%rowtype;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'service_role_required';
  END IF;
  IF p_hold_key IS NULL OR length(trim(p_hold_key)) < 8 OR length(p_hold_key) > 120
     OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_payload -> 'items') IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_payload -> 'items') < 1
     OR jsonb_array_length(p_payload -> 'items') > 50 THEN
    RAISE EXCEPTION 'invalid_held_order';
  END IF;
  PERFORM 1 FROM public.pos_shifts
  WHERE id = p_shift_id AND branch_id = p_branch_id
    AND opened_by = p_actor_user_id AND status = 'open'
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'open_shift_required'; END IF;
  v_fingerprint := encode(extensions.digest(p_payload::text, 'sha256'), 'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_branch_id::text || ':' || p_actor_user_id::text || ':' || p_hold_key, 0
  ));
  SELECT * INTO v_prior FROM public.pos_held_orders
  WHERE branch_id = p_branch_id AND actor_user_id = p_actor_user_id AND hold_key = p_hold_key
  FOR UPDATE;
  IF FOUND THEN
    IF v_prior.payload_fingerprint <> v_fingerprint THEN
      RAISE EXCEPTION 'hold_key_payload_mismatch';
    END IF;
    RETURN jsonb_build_object(
      'ok', true, 'hold_id', v_prior.id, 'status', v_prior.status,
      'payload', v_prior.payload, 'idempotent_replay', true
    );
  END IF;
  INSERT INTO public.pos_held_orders (
    branch_id, shift_id, actor_user_id, hold_key, payload_fingerprint, payload
  ) VALUES (
    p_branch_id, p_shift_id, p_actor_user_id, p_hold_key, v_fingerprint, p_payload
  ) RETURNING * INTO v_created;
  RETURN jsonb_build_object(
    'ok', true, 'hold_id', v_created.id, 'status', v_created.status,
    'payload', v_created.payload, 'idempotent_replay', false
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.erp_resume_pos_order(
  p_branch_id uuid,
  p_hold_id uuid,
  p_actor_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $function$
DECLARE
  v_hold public.pos_held_orders%rowtype;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'service_role_required';
  END IF;
  SELECT * INTO v_hold FROM public.pos_held_orders
  WHERE id = p_hold_id AND branch_id = p_branch_id AND actor_user_id = p_actor_user_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'held_order_not_found'; END IF;
  IF v_hold.status = 'resumed' THEN
    RETURN jsonb_build_object(
      'ok', true, 'hold_id', v_hold.id, 'status', v_hold.status,
      'payload', v_hold.payload, 'idempotent_replay', true,
      'sale_idempotency_key', 'hold:' || v_hold.id::text
    );
  END IF;
  IF v_hold.status <> 'held' THEN RAISE EXCEPTION 'held_order_not_resumable'; END IF;
  IF v_hold.expires_at <= now() THEN
    UPDATE public.pos_held_orders SET status = 'expired', resumed_at = now() WHERE id = v_hold.id;
    RETURN jsonb_build_object(
      'ok', false, 'hold_id', v_hold.id, 'status', 'expired',
      'payload', v_hold.payload, 'idempotent_replay', false
    );
  END IF;
  PERFORM 1 FROM public.pos_shifts
  WHERE id = v_hold.shift_id AND branch_id = v_hold.branch_id
    AND opened_by = p_actor_user_id AND status = 'open'
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'open_shift_required'; END IF;
  UPDATE public.pos_held_orders
  SET status = 'resumed', resumed_at = now()
  WHERE id = v_hold.id AND status = 'held';
  RETURN jsonb_build_object(
    'ok', true, 'hold_id', v_hold.id, 'status', 'resumed',
    'payload', v_hold.payload, 'idempotent_replay', false,
    'sale_idempotency_key', 'hold:' || v_hold.id::text
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.erp_get_pos_receipt(
  p_branch_id uuid,
  p_sale_id uuid,
  p_actor_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $function$
DECLARE
  v_existing public.pos_sale_receipts%rowtype;
  v_sale public.pos_sales%rowtype;
  v_snapshot jsonb;
  v_receipt public.pos_sale_receipts%rowtype;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'service_role_required';
  END IF;
  SELECT * INTO v_existing FROM public.pos_sale_receipts
  WHERE sale_id = p_sale_id AND branch_id = p_branch_id;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', true, 'receipt_id', v_existing.id, 'receipt_version', v_existing.receipt_version,
      'snapshot', v_existing.snapshot, 'created_at', v_existing.created_at, 'replayed', true
    );
  END IF;
  SELECT * INTO v_sale FROM public.pos_sales
  WHERE id = p_sale_id AND branch_id = p_branch_id AND payment_status = 'paid'
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'paid_pos_sale_required'; END IF;
  SELECT jsonb_build_object(
    'transaction_code', v_sale.transaction_code,
    'branch_id', v_sale.branch_id,
    'sale_id', v_sale.id,
    'created_at', v_sale.created_at,
    'subtotal_idr', v_sale.subtotal_idr,
    'discount_idr', v_sale.discount_idr,
    'total_idr', v_sale.total_idr,
    'payment_method', v_sale.payment_method,
    'payment_status', v_sale.payment_status,
    'customer_reference', v_sale.customer_reference,
    'items', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'product_name', product_name_snapshot,
        'quantity', quantity,
        'unit_price_idr', unit_price_idr,
        'line_total_idr', line_total_idr,
        'modifiers', modifier_snapshot,
        'substitutions', substitution_snapshot
      ) ORDER BY id)
      FROM public.pos_sale_items WHERE sale_id = v_sale.id
    ), '[]'::jsonb),
    'tenders', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'payment_method', payment_method, 'amount_idr', amount_idr, 'reference', reference
      ) ORDER BY tender_sequence)
      FROM public.pos_sale_tenders WHERE sale_id = v_sale.id
    ), jsonb_build_array(jsonb_build_object(
      'payment_method', v_sale.payment_method, 'amount_idr', v_sale.total_idr, 'reference', null
    )))
  ) INTO v_snapshot;
  INSERT INTO public.pos_sale_receipts (sale_id, branch_id, snapshot, created_by)
  VALUES (v_sale.id, v_sale.branch_id, v_snapshot, p_actor_user_id)
  ON CONFLICT (sale_id) DO NOTHING
  RETURNING * INTO v_receipt;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', true, 'receipt_id', v_receipt.id, 'receipt_version', v_receipt.receipt_version,
      'snapshot', v_receipt.snapshot, 'created_at', v_receipt.created_at, 'replayed', false
    );
  END IF;
  SELECT * INTO v_receipt FROM public.pos_sale_receipts
  WHERE sale_id = p_sale_id AND branch_id = p_branch_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'pos_receipt_persist_failed'; END IF;
  RETURN jsonb_build_object(
    'ok', true, 'receipt_id', v_receipt.id, 'receipt_version', v_receipt.receipt_version,
    'snapshot', v_receipt.snapshot, 'created_at', v_receipt.created_at, 'replayed', true
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.erp_resume_pos_order(uuid,uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.erp_get_pos_receipt(uuid,uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.erp_resume_pos_order(uuid,uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.erp_get_pos_receipt(uuid,uuid,uuid) TO service_role;

COMMIT;
```

## 20261129104739 — 20261128102000_executive_approval_center

- Current source candidate: `supabase/migrations/20261128102000_executive_approval_center.sql`
- Applied body MD5: `bd75433760ba1938004e8c4a0b97a0ca`
- Applied body length: 42807 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- T02 / D01-F07: unified approval inbox with source-entity transitions.
-- Source migration. Apply only to the staging project after review.
begin;
create table if not exists public.executive_approval_policies(
 tenant_id uuid not null references public.tenants(id) on delete restrict,category text not null check(category in ('procurement','finance','hr','branch_ops')),
 required_roles text[] not null check(cardinality(required_roles)>0),allow_self_approval boolean not null default false,
 expiry_after interval not null default interval '48 hours' check(expiry_after>interval '0 seconds' and expiry_after<=interval '30 days'),
 enabled boolean not null default true,updated_by uuid references auth.users(id),updated_at timestamptz not null default now(),
 primary key(tenant_id,category)
);
create table if not exists public.executive_approval_requests(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 category text not null check(category in ('procurement','finance','hr','branch_ops')),entity_type text not null,
 entity_id uuid not null,branch_id uuid,created_by uuid not null references auth.users(id) on delete restrict,
 amount_idr bigint not null default 0 check(amount_idr>=0),reason text,required_roles text[] not null,
 allow_self_approval boolean not null default false,source_version bigint not null default 1,
 status text not null default 'pending' check(status in ('pending','claimed','approved','rejected','expired')),
 expires_at timestamptz not null,claimed_by uuid references auth.users(id),claimed_at timestamptz,claim_expires_at timestamptz,
 decided_by uuid references auth.users(id),decided_at timestamptz,decision_reason text,version integer not null default 1 check(version>0),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 unique(tenant_id,entity_type,entity_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict
);
create index if not exists executive_approval_inbox_idx on public.executive_approval_requests(tenant_id,status,expires_at,category,branch_id);
create table if not exists public.executive_approval_delegations(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 delegator_user_id uuid not null references auth.users(id) on delete restrict,delegate_user_id uuid not null references auth.users(id) on delete restrict,
 category text not null check(category in ('procurement','finance','hr','branch_ops')),branch_id uuid,
 starts_at timestamptz not null,ends_at timestamptz not null,approved_by uuid references auth.users(id),approved_at timestamptz,
 revoked_at timestamptz,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 check(delegator_user_id<>delegate_user_id),check(ends_at>starts_at)
);
create index if not exists executive_approval_delegation_lookup_idx on public.executive_approval_delegations(tenant_id,delegate_user_id,category,starts_at,ends_at) where revoked_at is null;
create table if not exists public.executive_approval_decisions(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 approval_id uuid not null references public.executive_approval_requests(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,decision text not null check(decision in ('approve','reject')),
 reason text not null,source_version bigint not null,delegated_by uuid references auth.users(id),created_at timestamptz not null default now()
);
create index if not exists executive_approval_decisions_history_idx on public.executive_approval_decisions(tenant_id,approval_id,created_at);

alter table public.executive_approval_policies enable row level security;
alter table public.executive_approval_policies force row level security;
alter table public.executive_approval_requests enable row level security;
alter table public.executive_approval_requests force row level security;
alter table public.executive_approval_delegations enable row level security;
alter table public.executive_approval_delegations force row level security;
alter table public.executive_approval_decisions enable row level security;
alter table public.executive_approval_decisions force row level security;
do $$ declare t text; begin
 foreach t in array array['executive_approval_policies','executive_approval_requests','executive_approval_delegations','executive_approval_decisions'] loop
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update,delete on public.%I to service_role',t);
 end loop;
end $$;

insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
select t.id,p.category,p.roles,false from public.tenants t cross join (values
 ('procurement',array['tenant_owner','branch_manager']::text[]),
 ('finance',array['tenant_owner']::text[]),
 ('hr',array['tenant_owner']::text[]),
 ('branch_ops',array['tenant_owner','branch_manager']::text[])
) p(category,roles)
on conflict(tenant_id,category) do nothing;

create or replace function public.trg_seed_executive_approval_policies()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
 values
 (new.id,'procurement',array['tenant_owner','branch_manager']::text[],false),
 (new.id,'finance',array['tenant_owner']::text[],false),
 (new.id,'hr',array['tenant_owner']::text[],false),
 (new.id,'branch_ops',array['tenant_owner','branch_manager']::text[],false)
 on conflict(tenant_id,category) do nothing;
 return new;
end $$;
drop trigger if exists seed_executive_approval_policies on public.tenants;
create trigger seed_executive_approval_policies after insert on public.tenants
for each row execute function public.trg_seed_executive_approval_policies();

-- Existing tenants predate this trigger; seed their approval policies explicitly.
insert into public.executive_approval_policies(tenant_id,category,required_roles,allow_self_approval)
select t.id,p.category,p.required_roles,false
from public.tenants t
cross join (values
 ('procurement',array['tenant_owner','branch_manager']::text[]),
 ('finance',array['tenant_owner']::text[]),
 ('hr',array['tenant_owner']::text[]),
 ('branch_ops',array['tenant_owner','branch_manager']::text[])
) as p(category,required_roles)
on conflict(tenant_id,category) do nothing;

create or replace function public.enqueue_executive_approval(
 p_tenant_id uuid,p_category text,p_entity_type text,p_entity_id uuid,p_branch_id uuid,p_created_by uuid,p_amount_idr bigint,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $fn$
declare v_policy public.executive_approval_policies%rowtype;v_id uuid;v_source_version bigint;
begin
 select * into v_policy from public.executive_approval_policies where tenant_id=p_tenant_id and category=p_category and enabled;
 if not found then return null;end if;
 if p_entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.purchase_requisitions r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='submitted';
 elsif p_entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.refund_records r
   where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='requested';
 elsif p_entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.hr_payroll_runs r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version from public.branch_ops_compliance_checks r
   where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_source_version is null then raise exception using errcode='40001',message='APPROVAL_SOURCE_NOT_SUBMITTED_OR_SCOPE_MISMATCH';end if;
 insert into public.executive_approval_requests(tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,
  required_roles,allow_self_approval,source_version,expires_at)
 values(p_tenant_id,p_category,p_entity_type,p_entity_id,p_branch_id,p_created_by,greatest(coalesce(p_amount_idr,0),0),
  left(coalesce(p_reason,''),1000),v_policy.required_roles,v_policy.allow_self_approval,v_source_version,now()+v_policy.expiry_after)
 on conflict(tenant_id,entity_type,entity_id) do update set
  status='pending',created_by=excluded.created_by,amount_idr=excluded.amount_idr,reason=excluded.reason,
  required_roles=excluded.required_roles,allow_self_approval=excluded.allow_self_approval,
  expires_at=excluded.expires_at,claimed_by=null,claimed_at=null,claim_expires_at=null,decided_by=null,decided_at=null,
  decision_reason=null,source_version=excluded.source_version,
  version=public.executive_approval_requests.version+1,updated_at=now()
 where public.executive_approval_requests.status in ('rejected','expired')
 returning id into v_id;
 if v_id is null then select id into v_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type=p_entity_type and entity_id=p_entity_id;end if;
 return v_id;
end $fn$;

create or replace function public.trg_enqueue_purchase_requisition_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ declare v_tenant_id uuid;begin
 if new.status='submitted' and (tg_op='INSERT' or old.status is distinct from new.status) then
  select tenant_id into v_tenant_id from public.branches where id=new.branch_id;
  if v_tenant_id is not null then
   perform public.enqueue_executive_approval(v_tenant_id,'procurement','purchase_requisition',new.id,new.branch_id,new.requested_by,new.estimated_total_idr,new.purpose);
  end if;
 end if;return new;end $$;
drop trigger if exists enqueue_purchase_requisition_approval on public.purchase_requisitions;
create trigger enqueue_purchase_requisition_approval after insert or update of status on public.purchase_requisitions
for each row execute function public.trg_enqueue_purchase_requisition_approval();

create or replace function public.trg_enqueue_refund_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ declare v_branch uuid;v_tenant uuid;begin
 if new.status='requested' and (tg_op='INSERT' or old.status is distinct from new.status) then
  v_branch:=new.branch_id;
  if v_branch is null and new.pos_sale_id is not null then select s.branch_id into v_branch from public.pos_sales s where s.id=new.pos_sale_id;end if;
  if v_branch is null and new.order_id is not null then select o.branch_id into v_branch from public.orders o where o.id=new.order_id;end if;
  select b.tenant_id into v_tenant from public.branches b where b.id=v_branch;
  if v_tenant is not null then perform public.enqueue_executive_approval(v_tenant,'finance','refund_record',new.id,v_branch,new.requested_by,new.amount_idr,new.reason);end if;
 end if;return new;end $$;
drop trigger if exists enqueue_refund_approval on public.refund_records;
create trigger enqueue_refund_approval after insert or update of status on public.refund_records
for each row execute function public.trg_enqueue_refund_approval();

create or replace function public.trg_enqueue_payroll_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 if new.status='submitted' and (tg_op='INSERT' or old.status is distinct from new.status) then
  perform public.enqueue_executive_approval(new.tenant_id,'hr','hr_payroll_run',new.id,new.branch_id,new.created_by,
   coalesce(new.net_amount_idr,new.gross_amount_idr),'Payroll approval '||new.period_start::text||' - '||new.period_end::text);
 end if;return new;end $$;
drop trigger if exists enqueue_payroll_approval on public.hr_payroll_runs;
create trigger enqueue_payroll_approval after insert or update of status on public.hr_payroll_runs
for each row execute function public.trg_enqueue_payroll_approval();

create or replace function public.trg_enqueue_branch_compliance_approval()
returns trigger language plpgsql security definer set search_path=''
as $$ begin
 if new.status='submitted' and new.result in ('pass','fail','not_applicable') and (tg_op='INSERT' or old.status is distinct from new.status or old.result is distinct from new.result) then
  perform public.enqueue_executive_approval(new.tenant_id,'branch_ops','branch_ops_compliance_check',new.id,new.branch_id,new.created_by,0,new.check_key||': '||new.title);
 end if;return new;end $$;
drop trigger if exists enqueue_branch_compliance_approval on public.branch_ops_compliance_checks;
create trigger enqueue_branch_compliance_approval after insert or update of status on public.branch_ops_compliance_checks
for each row execute function public.trg_enqueue_branch_compliance_approval();

create or replace function public.executive_approval_actor_role(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_id uuid,p_required_roles text[]
) returns text language sql security definer set search_path=''
as $fn$
 select coalesce(
  (select tm.role from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id and tm.status='active'
    and tm.role=any(coalesce(p_required_roles,'{}'::text[])) limit 1),
  (select jp.code from public.branch_assignments ba
   join public.branches b on b.id=ba.branch_id and b.tenant_id=p_tenant_id
   join public.job_positions jp on jp.id=ba.job_position_id
   where p_branch_id is not null and ba.branch_id=p_branch_id and ba.user_id=p_actor_user_id
    and ba.employment_status='active' and ba.starts_on<=current_date
    and (ba.ends_on is null or ba.ends_on>=current_date)
    and jp.code=any(coalesce(p_required_roles,'{}'::text[]))
   order by ba.starts_on desc limit 1)
 );
$fn$;
revoke all on function public.executive_approval_actor_role(uuid,uuid,uuid,text[]) from public,anon,authenticated;
grant execute on function public.executive_approval_actor_role(uuid,uuid,uuid,text[]) to service_role;

create or replace function public.list_pending_approvals(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_categories text[] default null
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_rows jsonb;v_role text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id))
  then raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';end if;
 with expired as (
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
  where tenant_id=p_tenant_id and status in ('pending','claimed') and expires_at<=now()
   and ((branch_id is not null and branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) or (branch_id is null and v_role='tenant_owner'))
  returning id,entity_type,entity_id,branch_id
 )
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 select p_actor_user_id,'executive.approval.expired',e.entity_type,e.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',e.id,'branch_id',e.branch_id)
 from expired e;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'tenant_id',a.tenant_id,'category',a.category,'source_entity',a.entity_type,
  'source_entity_id',a.entity_id,'branch_id',a.branch_id,'created_by',a.created_by,'amount_idr',a.amount_idr,'status',a.status,
  'source_version',a.source_version,'version',a.version,'expires_at',a.expires_at,'claimed_by',a.claimed_by,
  'claim_expires_at',a.claim_expires_at,'required_roles',a.required_roles,'reason',a.reason)
  order by a.expires_at asc,a.amount_idr desc),'[]'::jsonb) into v_rows
 from public.executive_approval_requests a
 where a.tenant_id=p_tenant_id and a.status in ('pending','claimed')
  and ((a.branch_id is not null and a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) or (a.branch_id is null and v_role='tenant_owner'))
  and (p_categories is null or a.category=any(p_categories))
  and (public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null or exists(
   select 1 from public.executive_approval_delegations d
   where d.tenant_id=a.tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
    and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
    and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
    and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  ));
 return jsonb_build_object('approvals',v_rows);
end $$;

create or replace function public.claim_approval(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid,p_expected_version integer
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.executive_approval_requests%rowtype;v_role text;v_effective_role text;v_delegator uuid;v_delegator_role text;v_limit bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])))) or (a.branch_id is null and v_role<>'tenant_owner') then raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning * into a;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version,'source','claim'));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';end if;
 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;
 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id)
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status='claimed' and a.claimed_by<>p_actor_user_id and a.claim_expires_at>now() then raise exception using errcode='55P03',message='APPROVAL_CLAIMED_BY_OTHER';end if;
 update public.executive_approval_requests set status='claimed',claimed_by=p_actor_user_id,claimed_at=now(),
  claim_expires_at=least(expires_at,now()+interval '5 minutes'),version=version+1,updated_at=now()
 where id=a.id returning * into a;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.claimed','executive_approval_request',a.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'source_entity',a.entity_type,'source_entity_id',a.entity_id,
   'version',a.version,'delegated_by',v_delegator,'claim_expires_at',a.claim_expires_at));
 return jsonb_build_object('approval_id',a.id,'claimed_by',a.claimed_by,'claim_expires_at',a.claim_expires_at,'version',a.version,'delegated_by',v_delegator);
end $$;











create or replace function public.list_approval_delegations(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[]
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_rows jsonb;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'delegator_user_id',d.delegator_user_id,'delegate_user_id',d.delegate_user_id,
  'category',d.category,'branch_id',d.branch_id,'starts_at',d.starts_at,'ends_at',d.ends_at,'approved_by',d.approved_by,
  'approved_at',d.approved_at,'revoked_at',d.revoked_at,'created_at',d.created_at) order by d.created_at desc),'[]'::jsonb)
 into v_rows from public.executive_approval_delegations d where d.tenant_id=p_tenant_id
 and (v_role='tenant_owner' or d.delegator_user_id=p_actor_user_id or d.delegate_user_id=p_actor_user_id)
 and (d.branch_id is null and v_role='tenant_owner' or d.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])));
 return jsonb_build_object('delegations',v_rows);
end $$;


create or replace function public.decide_approval(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 a public.executive_approval_requests%rowtype;
 v_role text;v_effective_role text;v_delegator uuid;v_delegator_role text;v_limit bigint;v_updated integer:=0;v_source_version bigint;v_current_source_version bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version is null or p_expected_version<1 then
  raise exception using errcode='22023',message='APPROVAL_DECISION_INPUT_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
 where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x
  where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id)) then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))))
  or (a.branch_id is null and v_role is distinct from 'tenant_owner') then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
   where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then
  raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';
 end if;
 if a.entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.purchase_requisitions r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.refund_records r
   where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='requested' for update;
 elsif a.entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.hr_payroll_runs r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version from public.branch_ops_compliance_checks r
   where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 end if;
 if v_current_source_version is null or v_current_source_version<>a.source_version then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_VERSION_MISMATCH';
 end if;
 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator
  from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now()>=d.starts_at and now()<d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;
 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id) and tm.status='active'
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status<>'claimed' or a.claimed_by is distinct from p_actor_user_id
   or a.claim_expires_at is null or a.claim_expires_at<=now() then
  raise exception using errcode='42501',message='APPROVAL_CLAIM_REQUIRED';
 end if;
 if a.entity_type='purchase_requisition' then
  -- Reuse the authoritative Procurement transition so its state machine and
  -- domain audit remain intact; the approval request and source change share
  -- this transaction.
  perform public.erp_transition_purchase_requisition(
   a.entity_id,case when p_decision='approve' then 'approved' else 'rejected' end,p_actor_user_id,null
  );
  v_updated:=1;
 elsif a.entity_type='refund_record' then
  update public.refund_records set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   reviewed_by=p_actor_user_id,reviewed_at=now()
  where id=a.entity_id and status='requested';
  get diagnostics v_updated=row_count;
 elsif a.entity_type='hr_payroll_run' then
  if p_decision='approve' then
   -- The existing payroll RPC independently checks creator/generated/submitted actors.
   perform public.hr_approve_payroll_run(a.entity_id,p_actor_user_id);
   v_updated:=1;
  else
   update public.hr_payroll_runs set status='cancelled',updated_at=now()
   where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
   get diagnostics v_updated=row_count;
  end if;
 elsif a.entity_type='branch_ops_compliance_check' then
  update public.branch_ops_compliance_checks set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else approved_by end,
   approved_at=case when p_decision='approve' then now() else approved_at end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;
 if v_updated<>1 then raise exception using errcode='40001',message='APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED';end if;
 v_source_version:=a.source_version+1;
 update public.executive_approval_requests set status=case when p_decision='approve' then 'approved' else 'rejected' end,
  decided_by=p_actor_user_id,decided_at=now(),decision_reason=left(p_reason,1000),source_version=v_source_version,
  version=version+1,updated_at=now() where id=a.id returning version into a.version;
 insert into public.executive_approval_decisions(tenant_id,approval_id,actor_user_id,decision,reason,source_version,delegated_by)
 values(p_tenant_id,a.id,p_actor_user_id,p_decision,left(p_reason,1000),v_source_version,v_delegator);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.'||p_decision,a.entity_type,a.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'source_version',v_source_version,'delegated_by',v_delegator,'reason',left(p_reason,1000)));
 return jsonb_build_object('approval_id',a.id,'decision',p_decision,'source_version',v_source_version,'version',a.version);
end $$;

create or replace function public.list_approval_decision_history(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_approval_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.executive_approval_requests%rowtype;v_role text;v_rows jsonb;v_effective_role text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 select * into a from public.executive_approval_requests where id=p_approval_id and tenant_id=p_tenant_id;
 if v_role is null or not found then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 if a.branch_id is null then
  if v_role is distinct from 'tenant_owner' then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 else
  if not a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[])) then
   raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';
  end if;
  v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
  if v_effective_role is null and not exists(
   select 1 from public.executive_approval_delegations d
   where d.tenant_id=a.tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
    and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
    and d.approved_at is not null and d.revoked_at is null and now() between d.starts_at and d.ends_at
    and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  ) then raise exception using errcode='42501',message='APPROVAL_HISTORY_SCOPE_DENIED';end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'decision',d.decision,'reason',d.reason,'actor_user_id',d.actor_user_id,
  'source_version',d.source_version,'delegated_by',d.delegated_by,'created_at',d.created_at) order by d.created_at),'[]'::jsonb)
 into v_rows from public.executive_approval_decisions d where d.tenant_id=p_tenant_id and d.approval_id=p_approval_id;
 return v_rows;
end $$;

create or replace function public.create_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_delegate_user_id uuid,p_category text,p_branch_id uuid,p_starts_at timestamptz,p_ends_at timestamptz
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_id uuid;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 if p_category not in ('procurement','finance','hr','branch_ops') or p_ends_at<=p_starts_at or p_ends_at<=now() or p_ends_at-p_starts_at>interval '30 days' then
  raise exception using errcode='22023',message='APPROVAL_DELEGATION_INPUT_INVALID';end if;
 select public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,p_branch_id,p.required_roles)
 into v_role from public.executive_approval_policies p
 where p.tenant_id=p_tenant_id and p.category=p_category and p.enabled;
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_DELEGATOR_ROLE_DENIED';end if;
 if p_branch_id is not null and not (p_branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) then raise exception using errcode='42501',message='APPROVAL_DELEGATION_BRANCH_DENIED';end if;
 if not exists(select 1 from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_delegate_user_id and status='active') then raise exception using errcode='42501',message='APPROVAL_DELEGATE_NOT_MEMBER';end if;
 insert into public.executive_approval_delegations(tenant_id,delegator_user_id,delegate_user_id,category,branch_id,starts_at,ends_at)
 values(p_tenant_id,p_actor_user_id,p_delegate_user_id,p_category,p_branch_id,p_starts_at,p_ends_at) returning id into v_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.created','executive_approval_delegations',v_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'delegate_user_id',p_delegate_user_id,'category',p_category,'branch_id',p_branch_id,'starts_at',p_starts_at,'ends_at',p_ends_at));
 return jsonb_build_object('delegation_id',v_id,'status','awaiting_owner_approval');
end $$;

create or replace function public.approve_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_branch_ids uuid[],p_delegation_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_row public.executive_approval_delegations%rowtype;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is distinct from 'tenant_owner' then raise exception using errcode='42501',message='APPROVAL_DELEGATION_OWNER_REQUIRED';end if;
 select * into v_row from public.executive_approval_delegations where id=p_delegation_id and tenant_id=p_tenant_id for update;
 if not found or v_row.revoked_at is not null or v_row.ends_at<=now() then raise exception using errcode='P0002',message='APPROVAL_DELEGATION_NOT_ACTIVE';end if;
 if v_row.delegator_user_id=p_actor_user_id then raise exception using errcode='42501',message='APPROVAL_DELEGATION_SELF_APPROVAL_DENIED';end if;
 if v_row.branch_id is not null and not (v_row.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))) then raise exception using errcode='42501',message='APPROVAL_DELEGATION_BRANCH_DENIED';end if;
 update public.executive_approval_delegations set approved_by=p_actor_user_id,approved_at=now() where id=p_delegation_id returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.approved','executive_approval_delegations',v_row.id::text,jsonb_build_object('tenant_id',p_tenant_id,'delegator_user_id',v_row.delegator_user_id,'delegate_user_id',v_row.delegate_user_id));
 return jsonb_build_object('delegation_id',v_row.id,'status','approved');
end $$;

create or replace function public.revoke_approval_delegation(
 p_actor_user_id uuid,p_tenant_id uuid,p_delegation_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$ declare v_role text;v_row public.executive_approval_delegations%rowtype;begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 select * into v_row from public.executive_approval_delegations where id=p_delegation_id and tenant_id=p_tenant_id for update;
 if not found or (v_row.delegator_user_id<>p_actor_user_id and v_role is distinct from 'tenant_owner') then raise exception using errcode='42501',message='APPROVAL_DELEGATION_REVOKE_DENIED';end if;
 update public.executive_approval_delegations set revoked_at=now() where id=p_delegation_id and revoked_at is null;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.delegation.revoked','executive_approval_delegations',v_row.id::text,jsonb_build_object('tenant_id',p_tenant_id));
 return jsonb_build_object('delegation_id',v_row.id,'status','revoked');
end $$;


revoke all on function public.trg_seed_executive_approval_policies() from public,anon,authenticated;
revoke all on function public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text) from public,anon,authenticated;
revoke all on function public.trg_enqueue_purchase_requisition_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_refund_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_payroll_approval() from public,anon,authenticated;
revoke all on function public.trg_enqueue_branch_compliance_approval() from public,anon,authenticated;
revoke all on function public.list_pending_approvals(uuid,uuid,uuid[],text[]) from public,anon,authenticated;
revoke all on function public.claim_approval(uuid,uuid,uuid[],uuid,integer) from public,anon,authenticated;
revoke all on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) from public,anon,authenticated;
revoke all on function public.list_approval_decision_history(uuid,uuid,uuid[],uuid) from public,anon,authenticated;
revoke all on function public.list_approval_delegations(uuid,uuid,uuid[]) from public,anon,authenticated;
revoke all on function public.create_approval_delegation(uuid,uuid,uuid[],uuid,text,uuid,timestamptz,timestamptz) from public,anon,authenticated;
revoke all on function public.approve_approval_delegation(uuid,uuid,uuid[],uuid) from public,anon,authenticated;
revoke all on function public.revoke_approval_delegation(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.list_pending_approvals(uuid,uuid,uuid[],text[]) to service_role;
grant execute on function public.claim_approval(uuid,uuid,uuid[],uuid,integer) to service_role;
grant execute on function public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer) to service_role;
grant execute on function public.list_approval_decision_history(uuid,uuid,uuid[],uuid) to service_role;
grant execute on function public.list_approval_delegations(uuid,uuid,uuid[]) to service_role;
grant execute on function public.create_approval_delegation(uuid,uuid,uuid[],uuid,text,uuid,timestamptz,timestamptz) to service_role;
grant execute on function public.approve_approval_delegation(uuid,uuid,uuid[],uuid) to service_role;
grant execute on function public.revoke_approval_delegation(uuid,uuid,uuid) to service_role;
commit;

```

## 20261129104911 — 20261128103500_order_state_transition_atomic

- Current source candidate: `supabase/migrations/20261128103500_order_state_transition_atomic.sql`
- Applied body MD5: `107c20754723c59cb69a96de3bee9ca7`
- Applied body length: 14060 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- T09 / D02-F13: keep order, payment and fulfillment state machines independent and atomic.
begin;

alter table public.orders
 add column if not exists state_version integer not null default 1;

alter table public.orders drop constraint if exists orders_payment_status_check;
alter table public.orders add constraint orders_payment_status_check
 check(payment_status in ('unpaid','pending_verification','paid','rejected','partially_refunded','refunded'));

create table if not exists public.order_state_transition_events(
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,
 order_id uuid not null references public.orders(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 domain text not null check(domain in ('order','payment','fulfillment')),
 previous_status text not null,
 next_status text not null,
 expected_version integer not null check(expected_version>0),
 version integer not null check(version>expected_version),
 idempotency_key text not null check(length(idempotency_key) between 8 and 120),
 payload_fingerprint text not null,
 reason text,
 evidence jsonb not null default '{}'::jsonb,
 result jsonb not null,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,actor_user_id,idempotency_key)
);
create index if not exists order_state_transition_history_idx
 on public.order_state_transition_events(tenant_id,order_id,created_at desc);

alter table public.order_state_transition_events enable row level security;
alter table public.order_state_transition_events force row level security;
drop policy if exists service_role_only on public.order_state_transition_events;
create policy service_role_only on public.order_state_transition_events
 for all to service_role using(true) with check(true);
revoke all on public.order_state_transition_events from public,anon,authenticated;
grant select,insert on public.order_state_transition_events to service_role;

create or replace function public.pos_transition_order_state_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_order_id uuid,p_domain text,p_next_status text,
 p_expected_version integer,p_idempotency_key text,p_payment_evidence_type text default null,
 p_handover_acknowledgement text default null,p_reason text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $fn$
declare
 v_order public.orders%rowtype;
 v_payment public.payment_records%rowtype;
 v_current_status text;
 v_fingerprint text;
 v_existing public.order_state_transition_events%rowtype;
 v_event_id uuid:=gen_random_uuid();
 v_version integer;
 v_refund_total bigint;v_paid_total bigint;
 v_history_type text;
 v_reason text:=left(coalesce(p_reason,''),500);
 v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='ORDER_STATE_SERVICE_ROLE_REQUIRED';
 end if;
 if p_domain not in ('order','payment','fulfillment') or p_expected_version is null or p_expected_version<1
   or p_idempotency_key is null or length(trim(p_idempotency_key))<8 or length(p_idempotency_key)>120 then
  raise exception using errcode='22023',message='ORDER_STATE_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='ORDER_STATE_BRANCH_SCOPE_DENIED';
 end if;
 v_fingerprint:=encode(extensions.digest(jsonb_build_object('order_id',p_order_id,'branch_id',p_branch_id,
  'domain',p_domain,'next_status',p_next_status,'expected_version',p_expected_version,
  'payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement,
  'reason',v_reason)::text,'sha256'),'hex');
 select * into v_existing from public.order_state_transition_events
 where tenant_id=p_tenant_id and actor_user_id=p_actor_user_id and idempotency_key=p_idempotency_key
 for update;
 if found then
  if v_existing.payload_fingerprint<>v_fingerprint then
   raise exception using errcode='23505',message='ORDER_STATE_IDEMPOTENCY_PAYLOAD_MISMATCH';
  end if;
  return v_existing.result||jsonb_build_object('idempotent_replay',true);
 end if;
 select o.* into v_order from public.orders o
 join public.branches b on b.id=o.branch_id and b.tenant_id=p_tenant_id
 where o.id=p_order_id and o.branch_id=p_branch_id
 for update of o;
 if not found then raise exception using errcode='P0002',message='ORDER_STATE_ORDER_NOT_FOUND';end if;
 if v_order.state_version<>p_expected_version then
  raise exception using errcode='40001',message='ORDER_STATE_STALE_VERSION';
 end if;
 v_version:=v_order.state_version+1;
 v_history_type:=case p_domain when 'order' then 'operational' else p_domain end;

 if p_domain='order' then
  v_current_status:=v_order.operational_status;
  if not (
   (v_current_status='received' and p_next_status in ('confirmed','cancelled')) or
   (v_current_status='confirmed' and p_next_status in ('preparing','cancelled')) or
   (v_current_status='preparing' and p_next_status in ('ready_for_pickup','waiting_for_courier','in_delivery','cancelled')) or
   (v_current_status='ready_for_pickup' and p_next_status in ('completed','cancelled')) or
   (v_current_status='waiting_for_courier' and p_next_status in ('in_delivery','delivery_issue','cancelled')) or
   (v_current_status='in_delivery' and p_next_status in ('completed','delivery_issue')) or
   (v_current_status='delivery_issue' and p_next_status in ('in_delivery','cancelled'))
  ) then raise exception using errcode='55000',message='ORDER_STATE_TRANSITION_INVALID';end if;
  if p_next_status in ('preparing','ready_for_pickup','waiting_for_courier','in_delivery','completed')
    and v_order.payment_status<>'paid' then
   raise exception using errcode='55000',message='ORDER_PAYMENT_NOT_SETTLED';
  end if;
  if p_next_status in ('cancelled','delivery_issue') and length(btrim(v_reason))<4 then
   raise exception using errcode='22023',message='ORDER_STATE_REASON_REQUIRED';
  end if;
  if v_order.payment_status='paid' and p_next_status<>v_current_status and not exists(
   select 1 from public.notification_log n where n.order_id=p_order_id
    and n.notification_type='payment_verified_whatsapp' and n.status='sent'
  ) then raise exception using errcode='55000',message='ORDER_PAYMENT_NOTIFICATION_NOT_SENT';end if;
  update public.orders set operational_status=p_next_status,state_version=v_version,updated_at=now()
  where id=p_order_id and state_version=p_expected_version;

 elsif p_domain='payment' then
  v_current_status:=v_order.payment_status;
  if not (
   (v_current_status='unpaid' and p_next_status in ('pending_verification','paid','rejected')) or
   (v_current_status='pending_verification' and p_next_status in ('paid','rejected')) or
   (v_current_status='paid' and p_next_status in ('partially_refunded','refunded')) or
   (v_current_status='partially_refunded' and p_next_status='refunded')
  ) then raise exception using errcode='55000',message='ORDER_PAYMENT_TRANSITION_INVALID';end if;
  if p_next_status in ('pending_verification','paid','rejected') then
   select * into v_payment from public.payment_records where order_id=p_order_id
   order by created_at desc,id desc limit 1 for update;
   if not found then raise exception using errcode='55000',message='ORDER_PAYMENT_RECORD_REQUIRED';end if;
   if p_next_status='pending_verification' then
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_PROOF_PENDING_REQUIRED';end if;
    update public.orders set payment_status='pending_verification',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
   elsif p_next_status='paid' then
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_VERIFICATION_REQUIRED';end if;
    if p_payment_evidence_type='cash_tender' then
     if v_payment.method<>'cash' then raise exception using errcode='42501',message='ORDER_CASH_TENDER_EVIDENCE_MISMATCH';end if;
    elsif p_payment_evidence_type='verified_provider_event' then
     if v_payment.method='cash' or nullif(v_payment.proof_storage_path,'') is null then
      raise exception using errcode='42501',message='ORDER_PROVIDER_PROOF_REQUIRED';
     end if;
    else raise exception using errcode='42501',message='ORDER_PAYMENT_PROOF_REQUIRED';end if;
    update public.payment_records set status='paid',verified_by=p_actor_user_id,verified_at=now()
     where id=v_payment.id and status='pending_verification';
    update public.orders set payment_status='paid',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
    update public.order_reservations set status='consumed'
     where order_id=p_order_id and status in ('held_for_verification','active');
   else
    if v_payment.status<>'pending_verification' then raise exception using errcode='55000',message='ORDER_PAYMENT_VERIFICATION_REQUIRED';end if;
    update public.payment_records set status='rejected',verified_by=p_actor_user_id,verified_at=now(),
     admin_note=nullif(v_reason,'') where id=v_payment.id and status='pending_verification';
    update public.orders set payment_status='rejected',state_version=v_version,updated_at=now()
     where id=p_order_id and state_version=p_expected_version;
    update public.order_reservations set status='released',released_at=now()
     where order_id=p_order_id and status in ('held_for_verification','active');
   end if;
  else
   select coalesce(sum(p.amount_idr),0)::bigint into v_paid_total
   from public.payment_records p where p.order_id=p_order_id and p.status in ('paid','refunded');
   select coalesce(sum(r.amount_idr),0)::bigint into v_refund_total
   from public.refund_records r where r.order_id=p_order_id and r.status='processed';
   if v_paid_total<=0 then
    raise exception using errcode='55000',message='ORDER_PAID_PAYMENT_TOTAL_REQUIRED';
   elsif p_next_status='partially_refunded' and (v_refund_total<=0 or v_refund_total>=v_paid_total) then
    raise exception using errcode='23514',message='ORDER_PARTIAL_REFUND_TOTAL_INVALID';
   elsif p_next_status='refunded' and v_refund_total<v_paid_total then
    raise exception using errcode='23514',message='ORDER_FULL_REFUND_TOTAL_REQUIRED';
   end if;
   update public.orders set payment_status=p_next_status,state_version=v_version,updated_at=now()
    where id=p_order_id and state_version=p_expected_version;
  end if;

 else
  v_current_status:=v_order.fulfillment_status;
  if not (
   (v_current_status='unassigned' and p_next_status in ('queued','cancelled')) or
   (v_current_status='queued' and p_next_status in ('accepted','cancelled')) or
   (v_current_status='accepted' and p_next_status in ('preparing','failed','cancelled')) or
   (v_current_status='preparing' and p_next_status in ('ready','failed','cancelled')) or
   (v_current_status='ready' and p_next_status in ('dispatched','fulfilled','cancelled')) or
   (v_current_status='dispatched' and p_next_status in ('fulfilled','failed')) or
   (v_current_status='failed' and p_next_status in ('queued','cancelled'))
  ) then raise exception using errcode='55000',message='ORDER_FULFILLMENT_TRANSITION_INVALID';end if;
  if p_next_status in ('dispatched','fulfilled') and v_order.payment_status not in ('paid','partially_refunded') then
   raise exception using errcode='55000',message='ORDER_PAYMENT_NOT_SETTLED';
  end if;
  if p_next_status='dispatched' and length(btrim(coalesce(p_handover_acknowledgement,'')))<4 then
   raise exception using errcode='22023',message='ORDER_HANDOVER_ACK_REQUIRED';
  end if;
  update public.orders set fulfillment_status=p_next_status,fulfillment_notes=coalesce(nullif(v_reason,''),fulfillment_notes),
   fulfilled_at=case when p_next_status='fulfilled' then now() else fulfilled_at end,
   state_version=v_version,updated_at=now()
  where id=p_order_id and state_version=p_expected_version;
 end if;

 insert into public.order_status_history(order_id,status_type,old_status,new_status,changed_by,note)
 values(p_order_id,v_history_type,v_current_status,p_next_status,p_actor_user_id,
  coalesce(nullif(v_reason,''),nullif(p_handover_acknowledgement,''),'Atomic state transition'));
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'order.state.'||p_domain||'.'||p_next_status,'order',p_order_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'previous_status',v_current_status,
   'next_status',p_next_status,'expected_version',p_expected_version,'version',v_version,
   'payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement));
 v_result:=jsonb_build_object('orderId',p_order_id,'tenantId',p_tenant_id,'branchId',p_branch_id,
  'domain',p_domain,'status',p_next_status,'version',v_version,'transitionEventId',v_event_id);
 insert into public.order_state_transition_events(id,tenant_id,branch_id,order_id,actor_user_id,domain,previous_status,next_status,
  expected_version,version,idempotency_key,payload_fingerprint,reason,evidence,result)
 values(v_event_id,p_tenant_id,p_branch_id,p_order_id,p_actor_user_id,p_domain,v_current_status,p_next_status,
  p_expected_version,v_version,p_idempotency_key,v_fingerprint,nullif(v_reason,''),
  jsonb_build_object('payment_evidence_type',p_payment_evidence_type,'handover_acknowledgement',p_handover_acknowledgement),v_result);
 return v_result||jsonb_build_object('idempotent_replay',false);
end;
$fn$;

revoke all on function public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)
 from public,anon,authenticated;
grant execute on function public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)
 to service_role;

commit;

```

## 20261129104916 — 20261129050000_menu_recipe_workflows

- Current source candidate: `supabase/migrations/20261129050000_menu_recipe_workflows.sql`
- Applied body MD5: `affeb3d7ca446d8762f6574d0013589c`
- Applied body length: 66790 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- Official Menu/Recipe tenant workflow migration; depends on tenant foundation.
-- D05-F01/F02/F03/F04/F06/F09/F10: tenant catalog, branch availability, pricing, BOM and recipe rollout.
-- Product master is currently global; tenant_product_catalog is required before tenant-specific rollout.
begin;

-- The legacy product master is global. Tenant membership is established only by an explicit
-- tenant-owner-approved mapping; transaction history is never used as an implicit catalog claim.
create table if not exists public.tenant_product_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,
 catalog_version integer not null default 1 check(catalog_version>0),
 is_active boolean not null default false,
 mapping_status text not null default 'pending_approval' check(mapping_status in ('pending_approval','approved','rejected')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 primary key(tenant_id,product_id),
 unique(tenant_id,product_id,catalog_version)
);
create table if not exists public.tenant_product_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 product_id uuid not null,
 catalog_version integer not null check(catalog_version>0),
 event_type text not null check(event_type in ('source_discovered','mapped','approved','republished')),
 mapping_source text not null check(mapping_source in ('owner_approved_explicit','existing_branch_product_capacity')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists tenant_product_catalog_mapping_events_history_idx
 on public.tenant_product_catalog_mapping_events(tenant_id,product_id,created_at desc);

-- Safe source discovery only: a branch capacity row proves a branch/tenant association,
-- but it does not grant catalog publication. Keep the discovered mapping pending owner approval.
with discovered as (
 insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,
  mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,c.product_id,1,false,'pending_approval','existing_branch_product_capacity',
  'branch_product_capacity:'||c.branch_id::text||':'||c.service_date::text
 from public.branch_product_capacity c
 join public.branches b on b.id=c.branch_id
 on conflict(tenant_id,product_id) do nothing
 returning tenant_id,product_id,catalog_version,mapping_source,mapping_evidence_reference
)
insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
 mapping_source,evidence_reference,actor_user_id)
select tenant_id,product_id,catalog_version,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.tenant_product_categories (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 category_code text not null,name text not null,parent_id uuid,
 sort_order integer not null default 0,is_active boolean not null default true,
 unique(tenant_id,category_code),unique(tenant_id,id),
 foreign key(tenant_id,parent_id) references public.tenant_product_categories(tenant_id,id) on delete restrict
);
create table if not exists public.tenant_product_modifier_options (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 product_id uuid not null references public.products(id) on delete restrict,modifier_group text not null,modifier_code text not null,
 name text not null,price_delta_idr bigint not null default 0 check(price_delta_idr>=0),is_required boolean not null default false,
 is_active boolean not null default true,unique(tenant_id,product_id,modifier_group,modifier_code),
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create table if not exists public.branch_product_availability (
 tenant_id uuid not null references public.tenants(id) on delete restrict,branch_id uuid not null,product_id uuid not null,
 is_available boolean not null default true,starts_at timestamptz,ends_at timestamptz,reason text not null,
 version integer not null default 1 check(version>0),updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now(),primary key(tenant_id,branch_id,product_id),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check(ends_at is null or starts_at is null or ends_at>starts_at)
);
create table if not exists public.tenant_regions (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 region_code text not null,name text not null,is_active boolean not null default true,unique(tenant_id,region_code)
);
alter table public.branches add column if not exists region_id uuid;
create unique index if not exists tenant_regions_tenant_id_id_uidx on public.tenant_regions(tenant_id,id);
do $region_fk$ begin
 if not exists(select 1 from pg_constraint where conname='branches_tenant_region_scope_fk' and conrelid='public.branches'::regclass) then
  alter table public.branches add constraint branches_tenant_region_scope_fk
   foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict;
 end if;
end $region_fk$;
create table if not exists public.pricing_policies (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,
 product_id uuid not null references public.products(id) on delete restrict,price_idr bigint not null check(price_idr>=0),
 effective_from timestamptz not null,effective_to timestamptz,approval_id uuid,
 version integer not null default 1 check(version>0),created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),check(effective_to is null or effective_to>effective_from),
 check((scope='central' and branch_id is null and region_id is null) or
  (scope='regional' and branch_id is null and region_id is not null) or
  (scope='branch' and branch_id is not null and region_id is null)),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
create index if not exists pricing_policy_resolution_idx on public.pricing_policies(tenant_id,product_id,effective_from desc);
-- Legacy recipes/products are global. Tenant ownership is established through the tenant catalog association,
-- while this composite FK proves the scoped recipe belongs to exactly that catalog product.
create unique index if not exists recipes_id_product_id_scope_uidx on public.recipes(id,product_id);
create table if not exists public.tenant_recipe_scopes (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 recipe_id uuid not null,product_id uuid not null,
 is_active boolean not null default true,
 approved_by uuid not null references auth.users(id) on delete restrict,
 approved_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id),
 foreign key(recipe_id,product_id) references public.recipes(id,product_id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict
);
-- Legacy inventory_items are global; tenant ownership is derived only from existing branch stock
-- relations or an explicit owner-approved mapping. Branch balances remain branch-scoped.
create table if not exists public.tenant_inventory_catalog (
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 inventory_item_id uuid not null references public.inventory_items(id) on delete restrict,
 is_active boolean not null default true,
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 mapping_evidence_reference text not null check(length(btrim(mapping_evidence_reference)) between 1 and 240),
 mapped_by uuid references auth.users(id) on delete restrict,
 mapped_at timestamptz not null default now(),
 primary key(tenant_id,inventory_item_id)
);
create table if not exists public.tenant_inventory_catalog_mapping_events (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 inventory_item_id uuid not null,
 event_type text not null check(event_type in ('source_discovered','mapped','disabled','enabled')),
 mapping_source text not null check(mapping_source in ('existing_branch_inventory','owner_approved_explicit')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 1 and 240),
 actor_user_id uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict
);
create index if not exists tenant_inventory_catalog_mapping_events_history_idx
 on public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,created_at desc);

-- Existing branch_inventory rows are an authoritative branch-to-tenant inventory relationship.
-- Backfill only those observed relations; never assign all global inventory items to every tenant.
with discovered as (
 insert into public.tenant_inventory_catalog(tenant_id,inventory_item_id,is_active,mapping_source,mapping_evidence_reference)
 select distinct b.tenant_id,bi.inventory_item_id,true,'existing_branch_inventory','branch_inventory:'||bi.branch_id::text
 from public.branch_inventory bi join public.branches b on b.id=bi.branch_id
 on conflict(tenant_id,inventory_item_id) do nothing
 returning tenant_id,inventory_item_id,mapping_source,mapping_evidence_reference
)
insert into public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,event_type,mapping_source,evidence_reference,actor_user_id)
select tenant_id,inventory_item_id,'source_discovered',mapping_source,mapping_evidence_reference,null
from discovered;

create table if not exists public.recipe_bom_versions (
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null check(version>0),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 effective_from date,
 effective_to date,
 payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 created_by uuid not null references auth.users(id) on delete restrict,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 primary key(tenant_id,recipe_id,version),
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(effective_to is null or effective_from is null or effective_to>=effective_from),
 check((status='active' and approved_by is not null and approved_at is not null and effective_from is not null)
    or status<>'active')
);
create unique index if not exists recipe_bom_one_active_version_uidx
 on public.recipe_bom_versions(tenant_id,recipe_id) where status='active';
create table if not exists public.recipe_bom_lines (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null,
 recipe_id uuid not null,
 version integer not null,
 inventory_item_id uuid,
 child_recipe_id uuid,
 quantity numeric(14,4) not null check(quantity>0),
 unit text not null check(length(btrim(unit)) between 1 and 32),
 position integer not null default 0,
 created_at timestamptz not null default now(),
 foreign key(tenant_id,recipe_id,version) references public.recipe_bom_versions(tenant_id,recipe_id,version) on delete restrict,
 foreign key(tenant_id,inventory_item_id) references public.tenant_inventory_catalog(tenant_id,inventory_item_id) on delete restrict,
 foreign key(tenant_id,child_recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 check(num_nonnulls(inventory_item_id,child_recipe_id)=1),
 check(child_recipe_id is null or child_recipe_id<>recipe_id)
);
create unique index if not exists recipe_bom_inventory_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id) where inventory_item_id is not null;
create unique index if not exists recipe_bom_child_recipe_component_uidx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,child_recipe_id) where child_recipe_id is not null;
create index if not exists recipe_bom_lines_version_position_idx
 on public.recipe_bom_lines(tenant_id,recipe_id,version,position,id);

create table if not exists public.recipe_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null,recipe_id uuid not null,
 created_by uuid not null references auth.users(id) on delete restrict,change_set jsonb not null check(jsonb_typeof(change_set)='object'),
 costing_snapshot jsonb,status text not null default 'draft' check(status in ('draft','pending_approval','approved','rejected','rolling_out','completed','failed')),
 version integer not null default 1,idempotency_key text not null,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,recipe_id) references public.tenant_recipe_scopes(tenant_id,recipe_id) on delete restrict,
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
alter table public.recipe_change_requests add column if not exists reason text;
alter table public.recipe_change_requests add column if not exists effective_from date;
alter table public.recipe_change_requests add column if not exists proposed_bom_version integer;
alter table public.recipe_change_requests add column if not exists approved_by uuid references auth.users(id) on delete restrict;
alter table public.recipe_change_requests add column if not exists approved_at timestamptz;
alter table public.recipe_change_requests add column if not exists decision_reason text;
create table if not exists public.recipe_change_rollout_branches (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 request_id uuid not null,branch_id uuid not null,
 status text not null default 'pending' check(status in ('pending','published','acknowledged','failed')),
 error text,updated_at timestamptz not null default now(),foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,request_id) references public.recipe_change_requests(tenant_id,id) on delete cascade,
 unique(request_id,branch_id)
);



create table if not exists public.pricing_change_requests (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references public.tenants(id) on delete restrict,
 scope text not null check(scope in ('central','regional','branch')),branch_id uuid,region_id uuid,product_id uuid not null,
 price_idr bigint not null check(price_idr>=0),effective_from date not null,
 reason text not null check(length(btrim(reason)) between 8 and 1000),
 status text not null default 'pending_approval' check(status in ('pending_approval','approved','rejected','cancelled')),
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 requested_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 foreign key(tenant_id,region_id) references public.tenant_regions(tenant_id,id) on delete restrict,
 foreign key(tenant_id,product_id) references public.tenant_product_catalog(tenant_id,product_id) on delete restrict,
 check((scope='central' and branch_id is null and region_id is null) or
 (scope='regional' and branch_id is null and region_id is not null) or
 (scope='branch' and branch_id is not null and region_id is null)),
 unique(tenant_id,idempotency_key),unique(tenant_id,id)
);
create table if not exists public.menu_stock_availability_quotes (
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null,branch_id uuid not null,
 idempotency_key text not null,payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
 result jsonb not null,created_by uuid not null references auth.users(id) on delete restrict,created_at timestamptz not null default now(),
 foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
 unique(tenant_id,branch_id,idempotency_key)
);
do $extra_rls$ declare t text; begin
 foreach t in array array['pricing_change_requests','menu_stock_availability_quotes'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.menu_stock_availability_quotes from service_role;
 grant select,insert on public.menu_stock_availability_quotes to service_role;
end $extra_rls$;

create or replace function public.map_tenant_inventory_item(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_inventory_item_id uuid,p_evidence_reference text
) returns jsonb language plpgsql security invoker set search_path=''
as $map_tenant_inventory_item$
declare v_existing public.tenant_inventory_catalog%rowtype;v_event_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_SERVICE_ROLE_REQUIRED';
 end if;
 if not exists(select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id) then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_BRANCH_SCOPE_DENIED';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id and tm.tenant_id=p_tenant_id
   and tm.status='active' and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='TENANT_INVENTORY_MAP_OWNER_REQUIRED';
 end if;
 if p_inventory_item_id is null or length(btrim(coalesce(p_evidence_reference,''))) not between 1 and 240
  or not exists(select 1 from public.inventory_items ii where ii.id=p_inventory_item_id) then
  raise exception using errcode='22023',message='TENANT_INVENTORY_MAP_INPUT_INVALID';
 end if;
 select * into v_existing from public.tenant_inventory_catalog
 where tenant_id=p_tenant_id and inventory_item_id=p_inventory_item_id for update;
 if found and v_existing.is_active and v_existing.mapping_source='owner_approved_explicit'
  and v_existing.mapping_evidence_reference=p_evidence_reference then
  return jsonb_build_object('tenantId',p_tenant_id,'inventoryItemId',p_inventory_item_id,
   'mappingSource','owner_approved_explicit','replayed',true);
 end if;
 v_event_type:=case when not found then 'mapped' when not v_existing.is_active then 'enabled' else 'mapped' end;
 insert into public.tenant_inventory_catalog(tenant_id,inventory_item_id,is_active,mapping_source,
  mapping_evidence_reference,mapped_by,mapped_at)
 values(p_tenant_id,p_inventory_item_id,true,'owner_approved_explicit',left(btrim(p_evidence_reference),240),p_actor_user_id,now())
 on conflict(tenant_id,inventory_item_id) do update set is_active=true,mapping_source='owner_approved_explicit',
  mapping_evidence_reference=excluded.mapping_evidence_reference,mapped_by=excluded.mapped_by,mapped_at=now();
 insert into public.tenant_inventory_catalog_mapping_events(tenant_id,inventory_item_id,event_type,
  mapping_source,evidence_reference,actor_user_id)
 values(p_tenant_id,p_inventory_item_id,v_event_type,'owner_approved_explicit',
  left(btrim(p_evidence_reference),240),p_actor_user_id);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_inventory_item_mapped','tenant_inventory_catalog',p_inventory_item_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'mapping_source','owner_approved_explicit',
   'evidence_reference',left(btrim(p_evidence_reference),240)));
 return jsonb_build_object('tenantId',p_tenant_id,'inventoryItemId',p_inventory_item_id,
  'mappingSource','owner_approved_explicit','replayed',false);
end;
$map_tenant_inventory_item$;
revoke all on function public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text) to service_role;

create or replace function public.map_tenant_recipe_scope(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_product_id uuid,p_evidence_reference text
) returns jsonb language plpgsql security invoker set search_path=''
as $map_tenant_recipe_scope$
declare v_existing public.tenant_recipe_scopes%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_SERVICE_ROLE_REQUIRED';
 end if;
 if not exists(select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id) then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_BRANCH_DENIED';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id and tm.tenant_id=p_tenant_id
   and tm.status='active' and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
   where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
    and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_OWNER_REQUIRED';
 end if;
 if p_recipe_id is null or p_product_id is null or length(btrim(coalesce(p_evidence_reference,''))) not between 1 and 240
  or not exists(select 1 from public.tenant_product_catalog tpc where tpc.tenant_id=p_tenant_id
   and tpc.product_id=p_product_id and tpc.is_active and tpc.mapping_status='approved')
  or not exists(select 1 from public.recipes r where r.id=p_recipe_id and r.product_id=p_product_id and r.status='active') then
  raise exception using errcode='22023',message='TENANT_RECIPE_SCOPE_INPUT_INVALID';
 end if;
 select * into v_existing from public.tenant_recipe_scopes
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id for update;
 if found then
  if v_existing.product_id<>p_product_id then
   raise exception using errcode='23505',message='TENANT_RECIPE_SCOPE_PRODUCT_COLLISION';
  end if;
  if v_existing.is_active then
   return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,'productId',p_product_id,'replayed',true);
  end if;
  update public.tenant_recipe_scopes set is_active=true,approved_by=p_actor_user_id,approved_at=now()
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 else
  insert into public.tenant_recipe_scopes(tenant_id,recipe_id,product_id,is_active,approved_by,approved_at)
  values(p_tenant_id,p_recipe_id,p_product_id,true,p_actor_user_id,now());
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_recipe_scope_mapped','tenant_recipe_scope',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'product_id',p_product_id,
   'evidence_reference',left(btrim(p_evidence_reference),240)));
 return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,'productId',p_product_id,'replayed',false);
end;
$map_tenant_recipe_scope$;
revoke all on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text) to service_role;

create or replace function public.publish_product_catalog(
 p_tenant_id uuid,p_actor_user_id uuid,p_version integer,p_products jsonb,p_categories jsonb,p_branch_ids uuid[]
) returns jsonb language plpgsql security invoker set search_path=''
as $catalog$
declare
 v_item jsonb;v_category jsonb;v_product_id uuid;v_product public.products%rowtype;
 v_product_ids uuid[]:='{}'::uuid[];v_skus text[]:='{}'::text[];
 v_branch_ids uuid[]:='{}'::uuid[];v_branch_id uuid;v_category_code text;v_category_name text;
 v_evidence text;v_mapped_count integer:=0;v_was_mapped boolean;v_prior_status text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';
 end if;
 if p_version is null or p_version<1 or coalesce(jsonb_typeof(p_products),'')<>'array'
  or jsonb_array_length(p_products)<1 or jsonb_array_length(p_products)>500
  or coalesce(jsonb_typeof(p_categories),'array')<>'array'
  or coalesce(cardinality(p_branch_ids),0)>500 then
  raise exception using errcode='22023',message='CATALOG_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_memberships tm where tm.user_id=p_actor_user_id
  and tm.tenant_id=p_tenant_id and tm.status='active'
  and tm.role in ('tenant_owner','tenant_admin','group_hq','head_ops'))
  and not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true) then
  raise exception using errcode='42501',message='CATALOG_TENANT_OWNER_REQUIRED';
 end if;
 for v_category in select value from jsonb_array_elements(coalesce(p_categories,'[]'::jsonb)) loop
  v_category_code:=nullif(left(btrim(coalesce(v_category->>'code','')),80),'');
  v_category_name:=nullif(left(btrim(coalesce(v_category->>'name','')),120),'');
  if v_category_code is null or v_category_name is null then
   raise exception using errcode='22023',message='CATALOG_CATEGORY_INVALID';
  end if;
  insert into public.tenant_product_categories(tenant_id,category_code,name,parent_id,sort_order,is_active)
  values(p_tenant_id,v_category_code,v_category_name,nullif(v_category->>'parentId','')::uuid,
   coalesce((v_category->>'sortOrder')::integer,0),true)
  on conflict(tenant_id,category_code) do update set name=excluded.name,parent_id=excluded.parent_id,
   sort_order=excluded.sort_order,is_active=true;
 end loop;
 foreach v_branch_id in array coalesce(p_branch_ids,'{}'::uuid[]) loop
  if v_branch_id=any(v_branch_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_BRANCH';end if;
  if not exists(select 1 from public.branches b where b.id=v_branch_id and b.tenant_id=p_tenant_id) then
   raise exception using errcode='42501',message='CATALOG_BRANCH_SCOPE_DENIED';
  end if;
  v_branch_ids:=array_append(v_branch_ids,v_branch_id);
 end loop;
 for v_item in select value from jsonb_array_elements(p_products) loop
  v_product_id:=nullif(v_item->>'productId','')::uuid;
  v_evidence:=nullif(left(btrim(coalesce(v_item#>>'{mappingEvidence,reference}','')),240),'');
  if v_product_id is null or v_evidence is null
   or coalesce(v_item#>>'{mappingEvidence,source}','')<>'owner_approved_explicit' then
   raise exception using errcode='22023',message='CATALOG_MAPPING_EVIDENCE_REQUIRED';
  end if;
  if v_product_id=any(v_product_ids) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_PRODUCT';end if;
  select * into v_product from public.products where id=v_product_id for share;
  if not found or v_product.slug<>v_item->>'sku' or v_product.name<>v_item->>'name' then
   raise exception using errcode='23503',message='CATALOG_GLOBAL_PRODUCT_MISMATCH';
  end if;
  if v_product.slug=any(v_skus) then raise exception using errcode='22023',message='CATALOG_DUPLICATE_SKU';end if;
  select tpc.mapping_status into v_prior_status from public.tenant_product_catalog tpc
   where tpc.tenant_id=p_tenant_id and tpc.product_id=v_product_id for update;
  v_was_mapped:=found;
  insert into public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
   mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at)
  values(p_tenant_id,v_product_id,p_version,true,'approved','owner_approved_explicit',v_evidence,p_actor_user_id,p_actor_user_id,now(),p_actor_user_id,now())
  on conflict(tenant_id,product_id) do update set catalog_version=excluded.catalog_version,is_active=true,
   mapping_status='approved',mapping_source=excluded.mapping_source,mapping_evidence_reference=excluded.mapping_evidence_reference,
   mapped_by=coalesce(public.tenant_product_catalog.mapped_by,excluded.mapped_by),mapped_at=coalesce(public.tenant_product_catalog.mapped_at,now()),
   approved_by=excluded.mapped_by,approved_at=now(),published_by=excluded.published_by,published_at=now();
  insert into public.tenant_product_catalog_mapping_events(tenant_id,product_id,catalog_version,event_type,
   mapping_source,evidence_reference,actor_user_id)
  values(p_tenant_id,v_product_id,p_version,
   case when not v_was_mapped then 'mapped' when v_prior_status='pending_approval' then 'approved' else 'republished' end,
   'owner_approved_explicit',v_evidence,p_actor_user_id);
  v_product_ids:=array_append(v_product_ids,v_product_id);v_skus:=array_append(v_skus,v_product.slug);
  v_mapped_count:=v_mapped_count+1;
 end loop;
 foreach v_branch_id in array v_branch_ids loop
  foreach v_product_id in array v_product_ids loop
   insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,reason,version,updated_by)
   values(p_tenant_id,v_branch_id,v_product_id,true,'catalog_published',1,p_actor_user_id)
   on conflict(tenant_id,branch_id,product_id) do nothing;
  end loop;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'tenant_product_catalog_published','tenant_product_catalog',p_tenant_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'catalog_version',p_version,'product_ids',to_jsonb(v_product_ids),
   'branch_ids',to_jsonb(v_branch_ids),'mapping_count',v_mapped_count));
 return jsonb_build_object('tenantId',p_tenant_id,'catalogVersion',p_version,
  'mappedProductIds',to_jsonb(v_product_ids),'publishedBranches',to_jsonb(v_branch_ids),
  'exceptions','[]'::jsonb,'mappingSource','owner_approved_explicit');
end $catalog$;
revoke all on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) from public,anon,authenticated;
grant execute on function public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[]) to service_role;

do $policy$ declare t text; begin
 foreach t in array array['tenant_product_catalog','tenant_product_catalog_mapping_events','tenant_product_categories','tenant_product_modifier_options','branch_product_availability',
  'tenant_regions','pricing_policies','tenant_recipe_scopes','tenant_inventory_catalog','tenant_inventory_catalog_mapping_events',
  'recipe_bom_versions','recipe_bom_lines','recipe_change_requests','recipe_change_rollout_branches'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('alter table public.%I force row level security',t);
  execute format('drop policy if exists service_role_only on public.%I',t);
  execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update on public.%I to service_role',t);
 end loop;
 revoke update,delete on public.tenant_product_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_product_catalog_mapping_events to service_role;
 revoke update,delete on public.tenant_inventory_catalog_mapping_events from service_role;
 grant select,insert on public.tenant_inventory_catalog_mapping_events to service_role;
 revoke update,delete on public.recipe_bom_lines from service_role;
 grant select,insert on public.recipe_bom_lines to service_role;
end $policy$;

create or replace function public.save_recipe_bom(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_lines jsonb,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $save_bom$
declare
 v_latest integer;v_existing public.recipe_bom_versions%rowtype;v_line jsonb;
 v_inventory_item_id uuid;v_child_recipe_id uuid;v_quantity numeric;v_unit text;v_position integer;
 v_payload_sha256 text;v_line_count integer:=0;v_cycle boolean;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='RECIPE_BOM_SERVICE_ROLE_REQUIRED';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='RECIPE_BOM_BRANCH_SCOPE_DENIED';
 end if;
 if p_version is null or p_version<1 or p_expected_version is null or p_expected_version<0
  or p_version<>p_expected_version+1 or coalesce(jsonb_typeof(p_lines),'')<>'array'
  or jsonb_array_length(p_lines)<1 or jsonb_array_length(p_lines)>200 then
  raise exception using errcode='22023',message='RECIPE_BOM_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.tenant_recipe_scopes s
  join public.tenant_product_catalog c on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_BOM_TENANT_RECIPE_SCOPE_DENIED';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-bom',0));
 v_payload_sha256:=encode(extensions.digest(p_lines::text,'sha256'),'hex');
 select * into v_existing from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if found then
  if v_existing.payload_sha256<>v_payload_sha256 then
   raise exception using errcode='23505',message='RECIPE_BOM_VERSION_PAYLOAD_MISMATCH';
  end if;
  select count(*)::integer into v_line_count from public.recipe_bom_lines
   where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
  return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status',v_existing.status,
   'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',true);
 end if;
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions
 where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
 if v_latest<>p_expected_version then
  raise exception using errcode='40001',message='RECIPE_BOM_STALE_VERSION';
 end if;
 insert into public.recipe_bom_versions(tenant_id,recipe_id,version,status,payload_sha256,created_by)
 values(p_tenant_id,p_recipe_id,p_version,'draft',v_payload_sha256,p_actor_user_id);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_inventory_item_id:=nullif(v_line->>'inventoryItemId','')::uuid;
  v_child_recipe_id:=nullif(v_line->>'childRecipeId','')::uuid;
  v_quantity:=nullif(v_line->>'quantity','')::numeric;
  v_unit:=nullif(left(btrim(coalesce(v_line->>'unit','')),32),'');
  v_position:=coalesce(nullif(v_line->>'position','')::integer,0);
  if num_nonnulls(v_inventory_item_id,v_child_recipe_id)<>1 or v_quantity is null or v_quantity<=0
   or v_unit is null or v_position<0 then
   raise exception using errcode='22023',message='RECIPE_BOM_LINE_INVALID';
  end if;
  if v_inventory_item_id is not null and not exists(select 1 from public.tenant_inventory_catalog ic
   where ic.tenant_id=p_tenant_id and ic.inventory_item_id=v_inventory_item_id and ic.is_active) then
   raise exception using errcode='42501',message='RECIPE_BOM_INVENTORY_SCOPE_DENIED';
  end if;
  if v_child_recipe_id is not null then
   if not exists(select 1 from public.tenant_recipe_scopes s where s.tenant_id=p_tenant_id
    and s.recipe_id=v_child_recipe_id and s.is_active) then
    raise exception using errcode='42501',message='RECIPE_BOM_CHILD_RECIPE_SCOPE_DENIED';
   end if;
   if not exists(select 1 from public.recipe_bom_versions v where v.tenant_id=p_tenant_id
    and v.recipe_id=v_child_recipe_id and v.status='active') then
    raise exception using errcode='23503',message='RECIPE_BOM_CHILD_RECIPE_NOT_ACTIVE';
   end if;
   with recursive recipe_tree(recipe_id) as (
    select v_child_recipe_id
    union
    select l.child_recipe_id
    from recipe_tree t
    join public.recipe_bom_versions v on v.tenant_id=p_tenant_id and v.recipe_id=t.recipe_id and v.status='active'
    join public.recipe_bom_lines l on l.tenant_id=v.tenant_id and l.recipe_id=v.recipe_id and l.version=v.version
    where l.child_recipe_id is not null
   )
   select exists(select 1 from recipe_tree where recipe_id=p_recipe_id) into v_cycle;
   if v_cycle then raise exception using errcode='23514',message='RECIPE_BOM_CYCLE_DETECTED';end if;
  end if;
  insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,child_recipe_id,quantity,unit,position)
  values(p_tenant_id,p_recipe_id,p_version,v_inventory_item_id,v_child_recipe_id,v_quantity,v_unit,v_position);
  v_line_count:=v_line_count+1;
 end loop;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe_bom_draft_saved','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,
   'expected_version',p_expected_version,'line_count',v_line_count,'payload_sha256',v_payload_sha256));
 return jsonb_build_object('recipeId',p_recipe_id,'version',p_version,'status','draft',
  'lineCount',v_line_count,'payloadSha256',v_payload_sha256,'replayed',false);
end;
$save_bom$;
revoke all on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) from public,anon,authenticated;
grant execute on function public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer) to service_role;

drop function if exists public.resolve_effective_product_price(uuid,uuid,uuid,timestamptz);
create or replace function public.resolve_effective_product_price(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_business_at timestamptz
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_branch public.branches%rowtype;v_price public.pricing_policies%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='PRICING_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id;
 if not found or not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_PRODUCT_SCOPE_DENIED';end if;
 select * into v_price from public.pricing_policies p where p.tenant_id=p_tenant_id and p.product_id=p_product_id
  and p.effective_from<=p_business_at and (p.effective_to is null or p.effective_to>p_business_at)
  and (p.scope='branch' and p.branch_id=p_branch_id or p.scope='regional' and p.region_id=v_branch.region_id or p.scope='central')
 order by case p.scope when 'branch' then 1 when 'regional' then 2 else 3 end,p.effective_from desc limit 1;
 if not found then raise exception 'effective_price_not_found';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,'priceIdr',v_price.price_idr,
  'scope',v_price.scope,'policyVersion',v_price.version,'effectiveFrom',v_price.effective_from);
end $$;
revoke all on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamptz) to service_role;

create or replace function public.set_branch_product_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_product_id uuid,p_available boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_version integer;v_row public.branch_product_availability%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='CATALOG_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='BRANCH_PRODUCT_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active) then raise exception using errcode='42501',message='TENANT_PRODUCT_SCOPE_DENIED';end if;
 select version into v_version from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=p_product_id for update;
 if not found then v_version:=0;end if;
 if v_version<>p_expected_version then raise exception using errcode='40001',message='BRANCH_AVAILABILITY_STALE_VERSION';end if;
 insert into public.branch_product_availability(tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,version,updated_by)
 values(p_tenant_id,p_branch_id,p_product_id,p_available,p_starts_at,p_ends_at,left(p_reason,500),v_version+1,p_actor_user_id)
 on conflict(tenant_id,branch_id,product_id) do update set is_available=excluded.is_available,starts_at=excluded.starts_at,
  ends_at=excluded.ends_at,reason=excluded.reason,version=excluded.version,updated_by=excluded.updated_by,updated_at=now()
 returning * into v_row;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'branch_product_availability_changed','product',p_product_id::text,jsonb_build_object('branch_id',p_branch_id,'available',p_available,'version',v_row.version,'reason',p_reason));
 return jsonb_build_object('productId',v_row.product_id,'branchId',v_row.branch_id,'available',v_row.is_available,'version',v_row.version);
end $$;
revoke all on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) from public,anon,authenticated;
grant execute on function public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamptz,timestamptz,text,integer) to service_role;

create or replace function public.request_product_price_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_scope text,p_branch_id uuid,p_region_id uuid,p_product_id uuid,
 p_price_idr bigint,p_effective_from date,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.pricing_change_requests%rowtype;v_role text;v_hash text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='PRICING_SERVICE_ROLE_REQUIRED';end if;
 if p_scope not in ('central','regional','branch') or p_price_idr is null or p_price_idr<0 or p_effective_from is null
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='PRICING_CHANGE_INPUT_INVALID';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') then raise exception using errcode='42501',message='PRICING_CHANGE_ROLE_DENIED';end if;
 if (p_scope='central' and (p_branch_id is not null or p_region_id is not null))
  or (p_scope='regional' and (p_branch_id is not null or p_region_id is null))
  or (p_scope='branch' and (p_branch_id is null or p_region_id is not null)) then
  raise exception using errcode='22023',message='PRICING_CHANGE_SCOPE_INVALID';end if;
 if p_branch_id is not null and not exists(select 1 from public.branches where id=p_branch_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_BRANCH_SCOPE_DENIED';end if;
 if p_region_id is not null and not exists(select 1 from public.tenant_regions where id=p_region_id and tenant_id=p_tenant_id)
  then raise exception using errcode='42501',message='PRICING_CHANGE_REGION_SCOPE_DENIED';end if;
 if not exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=p_product_id and is_active)
  then raise exception using errcode='42501',message='PRICING_CHANGE_PRODUCT_SCOPE_DENIED';end if;
 v_hash:=encode(extensions.digest(jsonb_build_object('scope',p_scope,'branch',p_branch_id,'region',p_region_id,
  'product',p_product_id,'price',p_price_idr,'effective',p_effective_from,'reason',btrim(p_reason))::text,'sha256'),'hex');
 insert into public.pricing_change_requests(tenant_id,scope,branch_id,region_id,product_id,price_idr,effective_from,reason,idempotency_key,payload_sha256,requested_by)
 values(p_tenant_id,p_scope,p_branch_id,p_region_id,p_product_id,p_price_idr,p_effective_from,left(btrim(p_reason),1000),p_idempotency_key,v_hash,p_actor_user_id)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.pricing_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.payload_sha256<>v_hash then raise exception using errcode='23505',message='PRICING_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pricing.change.requested','pricing_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'scope',p_scope,'branch_id',p_branch_id,'region_id',p_region_id,'product_id',p_product_id,'price_idr',p_price_idr));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','pending_approval','replayed',false);
end $$;
revoke all on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) from public,anon,authenticated;
grant execute on function public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text) to service_role;

create or replace function public.activate_recipe_version(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_version integer,p_effective_from date,
 p_expected_active_version integer,p_approval_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_active integer;v_target public.recipe_bom_versions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ACTIVATION_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_ACTIVATION_BRANCH_SCOPE_DENIED';end if;
 select * into v_req from public.recipe_change_requests where id=p_approval_id and tenant_id=p_tenant_id and recipe_id=p_recipe_id
  and branch_id=p_branch_id and status='rolling_out' and approved_by=p_actor_user_id and proposed_bom_version=p_version for update;
 if not found then raise exception using errcode='42501',message='RECIPE_ACTIVATION_APPROVAL_REQUIRED';end if;
 if p_effective_from is null or p_expected_active_version is null or p_expected_active_version<0 then raise exception using errcode='22023',message='RECIPE_ACTIVATION_INPUT_INVALID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_recipe_id::text||':recipe-activate',0));
 select version into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' for update;
 v_active:=coalesce(v_active,0);
 if v_active<>p_expected_active_version then raise exception using errcode='40001',message='RECIPE_ACTIVE_VERSION_STALE';end if;
 select * into v_target from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version for update;
 if not found or v_target.status<>'draft' then raise exception using errcode='55000',message='RECIPE_DRAFT_VERSION_NOT_FOUND';end if;
 if exists(select 1 from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active' and effective_from>=p_effective_from)
  then raise exception using errcode='22023',message='RECIPE_EFFECTIVE_DATE_NOT_AFTER_ACTIVE_VERSION';end if;
 update public.recipe_bom_versions set status='retired',effective_to=p_effective_from-1 where tenant_id=p_tenant_id and recipe_id=p_recipe_id and status='active';
 update public.recipe_bom_versions set status='active',effective_from=p_effective_from,effective_to=null,approved_by=p_actor_user_id,approved_at=now()
  where tenant_id=p_tenant_id and recipe_id=p_recipe_id and version=p_version;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.version.activated','recipe_bom_version',p_recipe_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'version',p_version,'previous_active_version',v_active,'effective_from',p_effective_from,'approval_id',p_approval_id));
 return jsonb_build_object('recipeId',p_recipe_id,'activeVersion',p_version,'effectiveFrom',p_effective_from,'historicalVersionsImmutable',true);
end $$;
revoke all on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) from public,anon,authenticated;
grant execute on function public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid) to service_role;

create or replace function public.quote_menu_stock_availability(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_service_date date,p_items jsonb,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_item jsonb;v_product uuid;v_qty integer;v_recipe uuid;v_bom integer;v_capacity numeric;
 v_rows jsonb:='[]'::jsonb;v_available boolean:=true;v_hash text;v_saved public.menu_stock_availability_quotes%rowtype;v_result jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='MENU_STOCK_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='MENU_STOCK_BRANCH_SCOPE_DENIED';end if;
 if p_service_date is null or coalesce(jsonb_typeof(p_items),'')<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100
  then raise exception using errcode='22023',message='MENU_STOCK_INPUT_INVALID';end if;
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  v_hash:=encode(extensions.digest(jsonb_build_object('serviceDate',p_service_date,'items',p_items)::text,'sha256'),'hex');
  select * into v_saved from public.menu_stock_availability_quotes where tenant_id=p_tenant_id and branch_id=p_branch_id and idempotency_key=p_idempotency_key for share;
  if found then if v_saved.payload_sha256<>v_hash then raise exception using errcode='23505',message='MENU_STOCK_IDEMPOTENCY_MISMATCH';end if;
   return v_saved.result||jsonb_build_object('replayed',true);end if;
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_product:=nullif(v_item->>'productId','')::uuid;v_qty:=nullif(v_item->>'quantity','')::integer;
  if v_product is null or v_qty is null or v_qty<1 then raise exception using errcode='22023',message='MENU_STOCK_ITEM_INVALID';end if;
  v_capacity:=0;
  if exists(select 1 from public.tenant_product_catalog where tenant_id=p_tenant_id and product_id=v_product and is_active)
   and exists(select 1 from public.branch_product_availability where tenant_id=p_tenant_id and branch_id=p_branch_id and product_id=v_product
    and is_available and (starts_at is null or starts_at<=p_service_date::timestamptz) and (ends_at is null or ends_at>p_service_date::timestamptz)) then
   select r.id,bv.version into v_recipe,v_bom from public.recipes r
    join public.tenant_recipe_scopes s on s.recipe_id=r.id and s.product_id=r.product_id and s.tenant_id=p_tenant_id and s.is_active
    join public.recipe_bom_versions bv on bv.tenant_id=s.tenant_id and bv.recipe_id=s.recipe_id and bv.status='active'
     and bv.effective_from<=p_service_date and (bv.effective_to is null or bv.effective_to>=p_service_date)
    where r.product_id=v_product and r.status='active' and r.effective_from<=p_service_date and (r.effective_to is null or r.effective_to>=p_service_date)
    order by r.version desc,bv.version desc limit 1;
   if found then
    with recursive expanded(recipe_id,bom_version,output_qty,depth,path) as (
     select v_recipe,v_bom,1::numeric,0,array[v_recipe]::uuid[]
     union all
     select l.child_recipe_id,cb.version,e.output_qty*l.quantity/pr.yield_quantity,e.depth+1,e.path||l.child_recipe_id
     from expanded e join public.recipes pr on pr.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.recipe_bom_versions cb on cb.tenant_id=p_tenant_id and cb.recipe_id=l.child_recipe_id and cb.status='active'
      and cb.effective_from<=p_service_date and (cb.effective_to is null or cb.effective_to>=p_service_date)
     where l.child_recipe_id is not null and e.depth<16 and not l.child_recipe_id=any(e.path)
    ), ingredients as (
     select l.inventory_item_id,sum(e.output_qty*l.quantity/r.yield_quantity)::numeric required_qty,l.unit,ii.unit base_unit
     from expanded e join public.recipes r on r.id=e.recipe_id
     join public.recipe_bom_lines l on l.tenant_id=p_tenant_id and l.recipe_id=e.recipe_id and l.version=e.bom_version
     join public.inventory_items ii on ii.id=l.inventory_item_id where l.inventory_item_id is not null
     group by l.inventory_item_id,l.unit,ii.unit
    )
    select coalesce(min(case when ing.unit<>ing.base_unit and cv.factor is null then 0
     else floor(greatest(coalesce(bi.on_hand,0)-coalesce(rv.reserved,0),0)/nullif(ing.required_qty*coalesce(cv.factor,1),0)) end),0)
    into v_capacity from ingredients ing
    left join public.branch_inventory bi on bi.branch_id=p_branch_id and bi.inventory_item_id=ing.inventory_item_id
    left join lateral(select c.factor from public.inventory_uom_conversions c where c.tenant_id=p_tenant_id
     and c.inventory_item_id=ing.inventory_item_id and c.from_unit=ing.unit and c.to_unit=ing.base_unit
     and c.effective_from<=p_service_date and (c.effective_to is null or c.effective_to>=p_service_date)
     order by c.effective_from desc limit 1) cv on true
    left join lateral(select sum(r.planned_quantity) reserved from public.production_prep_plan_reservations r
     where r.tenant_id=p_tenant_id and r.branch_id=p_branch_id and r.inventory_item_id=ing.inventory_item_id and r.status='reserved') rv on true;
   end if;
  end if;
  v_capacity:=coalesce(v_capacity,0);v_rows:=v_rows||jsonb_build_array(jsonb_build_object('productId',v_product,'requestedQuantity',v_qty,'availableQuantity',v_capacity));
  if v_capacity<v_qty then v_available:=false;end if;
 end loop;
 v_result:=jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'serviceDate',p_service_date,'available',v_available,'items',v_rows,'replayed',false);
 if coalesce(length(btrim(p_idempotency_key)),0)>0 then
  insert into public.menu_stock_availability_quotes(tenant_id,branch_id,idempotency_key,payload_sha256,result,created_by)
  values(p_tenant_id,p_branch_id,p_idempotency_key,v_hash,v_result,p_actor_user_id) on conflict(tenant_id,branch_id,idempotency_key) do nothing;
 end if;
 return v_result;
end $$;
revoke all on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) from public,anon,authenticated;
grant execute on function public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text) to service_role;

create or replace function public.request_recipe_change(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_recipe_id uuid,p_change_set jsonb,p_reason text,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_row public.recipe_change_requests%rowtype;v_lines jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_CHANGE_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='RECIPE_CHANGE_BRANCH_SCOPE_DENIED';end if;
 v_lines:=coalesce(p_change_set->'lines',p_change_set->'ingredients');
 if coalesce(jsonb_typeof(p_change_set),'')<>'object' or coalesce(jsonb_typeof(v_lines),'')<>'array' or jsonb_array_length(v_lines)<1
  or length(btrim(coalesce(p_reason,'')))<8 or length(btrim(coalesce(p_idempotency_key,'')))<8 then
  raise exception using errcode='22023',message='RECIPE_CHANGE_INPUT_INVALID';end if;
 if not exists(select 1 from public.tenant_recipe_scopes s join public.tenant_product_catalog c
  on c.tenant_id=s.tenant_id and c.product_id=s.product_id and c.is_active
  where s.tenant_id=p_tenant_id and s.recipe_id=p_recipe_id and s.is_active) then
  raise exception using errcode='42501',message='RECIPE_CHANGE_RECIPE_SCOPE_DENIED';end if;
 insert into public.recipe_change_requests(tenant_id,branch_id,recipe_id,created_by,change_set,reason,effective_from,status,version,idempotency_key)
 values(p_tenant_id,p_branch_id,p_recipe_id,p_actor_user_id,p_change_set,left(btrim(p_reason),1000),
  coalesce(nullif(p_change_set->>'effectiveFrom','')::date,current_date),'draft',1,p_idempotency_key)
 on conflict(tenant_id,idempotency_key) do nothing returning * into v_row;
 if not found then
  select * into v_row from public.recipe_change_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for share;
  if v_row.recipe_id<>p_recipe_id or v_row.branch_id<>p_branch_id or v_row.change_set<>p_change_set then
   raise exception using errcode='23505',message='RECIPE_CHANGE_IDEMPOTENCY_MISMATCH';end if;
  return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status',v_row.status,'version',v_row.version,'replayed',true);
 end if;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.requested','recipe_change_request',v_row.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'recipe_id',p_recipe_id,'reason',p_reason));
 return jsonb_build_object('requestId',v_row.id,'tenantId',p_tenant_id,'status','draft','version',1,'replayed',false);
end $$;
revoke all on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) from public,anon,authenticated;
grant execute on function public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text) to service_role;

create or replace function public.approve_and_rollout_recipe_change(
 p_tenant_id uuid,p_actor_user_id uuid,p_request_id uuid,p_decision text,p_reason text,p_expected_version integer
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_req public.recipe_change_requests%rowtype;v_role text;v_lines jsonb;v_latest integer;v_active integer;v_new integer;v_ack jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='RECIPE_ROLLOUT_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8 or p_expected_version<1 then
  raise exception using errcode='22023',message='RECIPE_ROLLOUT_INPUT_INVALID';end if;
 select * into v_req from public.recipe_change_requests where id=p_request_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='RECIPE_CHANGE_REQUEST_NOT_FOUND';end if;
 if (v_req.status='rolling_out' and p_decision='approve' and v_req.approved_by=p_actor_user_id)
  or (v_req.status='rejected' and p_decision='reject' and v_req.approved_by=p_actor_user_id) then
  select coalesce(jsonb_agg(jsonb_build_object('branchId',branch_id,'status',status) order by branch_id),'[]'::jsonb)
   into v_ack from public.recipe_change_rollout_branches where tenant_id=p_tenant_id and request_id=p_request_id;
  return jsonb_build_object('requestId',p_request_id,'status',v_req.status,'version',v_req.version,
   'bomVersion',v_req.proposed_bom_version,'branchAcknowledgements',coalesce(v_ack,'[]'::jsonb),'replayed',true);
 end if;
 if v_req.version<>p_expected_version then raise exception using errcode='40001',message='RECIPE_CHANGE_STALE_VERSION';end if;
 if v_req.status<>'draft' then raise exception using errcode='55000',message='RECIPE_CHANGE_NOT_PENDING';end if;
 select role into v_role from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if coalesce(v_role,'') not in ('tenant_owner','tenant_admin','head_ops') or v_req.created_by=p_actor_user_id then
  raise exception using errcode='42501',message='RECIPE_CHANGE_APPROVER_REQUIRED';end if;
 if p_decision='reject' then
  update public.recipe_change_requests set status='rejected',approved_by=p_actor_user_id,approved_at=now(),
   decision_reason=left(p_reason,1000),version=version+1 where id=p_request_id returning * into v_req;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'recipe.change.rejected','recipe_change_request',p_request_id::text,jsonb_build_object('tenant_id',p_tenant_id,'reason',p_reason));
  return jsonb_build_object('requestId',p_request_id,'status','rejected','version',v_req.version,'branchAcknowledgements','[]'::jsonb);
 end if;
 v_lines:=coalesce(v_req.change_set->'lines',v_req.change_set->'ingredients');
 select coalesce(max(version),0) into v_latest from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id;
 select coalesce(max(version),0) into v_active from public.recipe_bom_versions where tenant_id=p_tenant_id and recipe_id=v_req.recipe_id and status='active';
 v_new:=v_latest+1;
 update public.recipe_change_requests set status='rolling_out',approved_by=p_actor_user_id,approved_at=now(),
  decision_reason=left(p_reason,1000),proposed_bom_version=v_new,version=version+1 where id=p_request_id returning * into v_req;
 perform public.save_recipe_bom(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,v_lines,v_latest);
 perform public.activate_recipe_version(p_tenant_id,v_req.branch_id,p_actor_user_id,v_req.recipe_id,v_new,
  coalesce(v_req.effective_from,current_date),v_active,p_request_id);
 insert into public.recipe_change_rollout_branches(tenant_id,request_id,branch_id,status)
 select p_tenant_id,p_request_id,b.id,'pending' from public.branches b where b.tenant_id=p_tenant_id
 on conflict(request_id,branch_id) do nothing;
 select coalesce(jsonb_agg(jsonb_build_object('branchId',branch_id,'status',status) order by branch_id),'[]'::jsonb)
 into v_ack from public.recipe_change_rollout_branches where tenant_id=p_tenant_id and request_id=p_request_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'recipe.change.rollout.started','recipe_change_request',p_request_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'bom_version',v_new,'branch_acknowledgements',v_ack));
 return jsonb_build_object('requestId',p_request_id,'status','rolling_out','version',v_req.version,
  'bomVersion',v_new,'branchAcknowledgements',v_ack,'replayed',false);
end $$;
revoke all on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer) to service_role;


-- The legacy global product master must not be directly enumerable or mutable through
-- anon/authenticated Data API roles while PUBLIC_TENANT_ROUTING_RELEASED remains false.
-- Server-side Edge Functions continue to use the explicitly granted service_role.
drop policy if exists "Public can read active Dlice products" on public.products;
revoke all privileges on table public.products from public,anon,authenticated;
revoke all privileges (id,slug,name,description,unit_price_idr,is_active,created_at,updated_at,image_path,category,display_order,badge,stock_tracking_enabled)
 on table public.products from public,anon,authenticated;

commit;

```

## 20261129151238 — pos_refund_void_compensation_atomic

- Current source candidate: `supabase/migrations/20261129151238_pos_refund_void_compensation_atomic.sql`
- Applied body MD5: `1019383ec39ebd9d5d57f53148acaa46`
- Applied body length: 25098 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- POS refunds, unpaid-sale void and compensation, plus partial-refund recognition.
alter table public.refund_records
 add column if not exists tenant_id uuid references public.tenants(id) on delete restrict;
create index if not exists refund_records_tenant_branch_created_idx
 on public.refund_records(tenant_id,branch_id,requested_at desc);
create unique index if not exists refund_records_tenant_idempotency_uidx
 on public.refund_records(tenant_id,idempotency_key) where tenant_id is not null and idempotency_key is not null;
create unique index if not exists finance_journal_pos_refund_source_uidx
 on public.finance_journal_entries(source_type,source_id) where source_type='pos_refund';

create table if not exists public.pos_refund_items (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 refund_id uuid not null references public.refund_records(id) on delete restrict,
 sale_item_id uuid not null references public.pos_sale_items(id) on delete restrict,
 quantity integer not null check(quantity>0),
 amount_idr bigint not null check(amount_idr>0),
 created_at timestamptz not null default now(),
 unique(refund_id,sale_item_id)
);
create index if not exists pos_refund_items_tenant_sale_item_idx on public.pos_refund_items(tenant_id,sale_item_id);
create index if not exists pos_refund_items_branch_created_idx on public.pos_refund_items(branch_id,created_at desc);

create table if not exists public.pos_refund_process_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 refund_id uuid not null references public.refund_records(id) on delete restrict,
 idempotency_key text not null,
 payload_fingerprint text not null check(payload_fingerprint ~ '^[0-9a-f]{64}$'),
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key)
);
create index if not exists pos_refund_process_requests_refund_idx on public.pos_refund_process_requests(refund_id);

create table if not exists public.pos_sale_void_requests (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 branch_id uuid not null references public.branches(id) on delete restrict,
 sale_id uuid not null references public.pos_sales(id) on delete restrict,
 idempotency_key text not null,
 reason text not null check(length(btrim(reason)) between 8 and 500),
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 response jsonb not null,
 created_at timestamptz not null default now(),
 unique(tenant_id,idempotency_key),
 unique(sale_id)
);
create index if not exists pos_sale_void_requests_branch_created_idx on public.pos_sale_void_requests(branch_id,created_at desc);

alter table public.pos_refund_items enable row level security;
alter table public.pos_refund_process_requests enable row level security;
alter table public.pos_sale_void_requests enable row level security;
drop policy if exists pos_refund_items_deny_direct_client_access on public.pos_refund_items;
create policy pos_refund_items_deny_direct_client_access on public.pos_refund_items for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_refund_process_requests_deny_direct_client_access on public.pos_refund_process_requests;
create policy pos_refund_process_requests_deny_direct_client_access on public.pos_refund_process_requests for all to anon,authenticated using(false) with check(false);
drop policy if exists pos_sale_void_requests_deny_direct_client_access on public.pos_sale_void_requests;
create policy pos_sale_void_requests_deny_direct_client_access on public.pos_sale_void_requests for all to anon,authenticated using(false) with check(false);
revoke all on public.pos_refund_items,public.pos_refund_process_requests,public.pos_sale_void_requests from public,anon,authenticated;
grant all on public.pos_refund_items,public.pos_refund_process_requests,public.pos_sale_void_requests to service_role;

-- Payment recognition remains immutable after first successful payment, but allows
-- the derived paid -> partially_refunded -> refunded lifecycle.
create or replace function public.set_pos_sale_payment_recognition()
returns trigger
language plpgsql
set search_path=''
as $$
declare v_timezone text;v_cutoff time;v_policy_version integer;
begin
 select b.timezone,coalesce(p.cutoff_time,time '00:00'),coalesce(p.policy_version,1)
 into v_timezone,v_cutoff,v_policy_version
 from public.branches b left join public.branch_business_day_policies p
  on p.tenant_id=b.tenant_id and p.branch_id=b.id
 where b.id=new.branch_id;
 if v_timezone is null then raise exception using errcode='23503',message='POS_SALE_BRANCH_TIMEZONE_REQUIRED';end if;
 if tg_op='INSERT' and new.payment_status='refunded' then
  raise exception using errcode='23514',message='POS_SALE_REFUND_REQUIRES_PAID_SOURCE';
 elsif tg_op='UPDATE' and old.payment_status in ('paid','partially_refunded','refunded') then
  if new.branch_id is distinct from old.branch_id then raise exception using errcode='42501',message='POS_SALE_PAID_BRANCH_IMMUTABLE';end if;
  if new.paid_at is distinct from old.paid_at or new.paid_at_source is distinct from old.paid_at_source
    or new.business_date is distinct from old.business_date
    or new.business_day_cutoff is distinct from old.business_day_cutoff
    or new.business_day_policy_version is distinct from old.business_day_policy_version then
   raise exception using errcode='42501',message='POS_SALE_PAYMENT_RECOGNITION_IMMUTABLE';
  end if;
  if old.payment_status='refunded' and new.payment_status<>'refunded' then
   raise exception using errcode='23514',message='POS_SALE_REFUND_CANNOT_REOPEN_PAYMENT';
  elsif new.payment_status not in ('paid','partially_refunded','refunded') then
   raise exception using errcode='23514',message='POS_SALE_PAID_STATUS_TERMINAL';
  end if;
  new.paid_at:=old.paid_at;new.paid_at_source:=old.paid_at_source;new.business_date:=old.business_date;
  new.business_day_cutoff:=old.business_day_cutoff;new.business_day_policy_version:=old.business_day_policy_version;
 elsif new.payment_status='paid' then
  new.paid_at:=now();new.paid_at_source:='payment_transition';
  new.business_day_cutoff:=v_cutoff;new.business_day_policy_version:=v_policy_version;
  new.business_date:=(new.paid_at at time zone v_timezone-v_cutoff)::date;
 else
  new.paid_at:=null;new.paid_at_source:=null;new.business_date:=null;
  new.business_day_cutoff:=null;new.business_day_policy_version:=null;
 end if;
 return new;
end $$;

create or replace function public.pos_request_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,
 p_idempotency_key text,p_amount_idr bigint,p_reason text,p_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_refund public.refund_records%rowtype;
 v_item jsonb; v_sale_item_id uuid; v_qty integer; v_line_amount bigint; v_sum bigint:=0;
 v_sold_qty integer; v_refunded_qty integer; v_fp text; v_approval_id uuid; v_existing public.refund_records%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_amount_idr is null or p_amount_idr<=0 or p_reason is null or length(btrim(p_reason)) not between 8 and 500
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>100 then
  raise exception using errcode='22023',message='POS_REFUND_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status not in ('paid','partially_refunded') then raise exception using errcode='23514',message='POS_REFUND_SOURCE_NOT_PAID';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
  'amount',p_amount_idr,'reason',btrim(p_reason),'items',p_items)::text,'sha256'),'hex');
 select * into v_existing from public.refund_records where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_REFUND_IDEMPOTENCY_MISMATCH';end if;
  select id into v_approval_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_sale_item_id:=nullif(v_item->>'sale_item_id','')::uuid;
  v_qty:=nullif(v_item->>'quantity','')::integer;
  v_line_amount:=nullif(v_item->>'amount_idr','')::bigint;
  if v_sale_item_id is null or v_qty is null or v_qty<=0 or v_line_amount is null or v_line_amount<=0 then
   raise exception using errcode='22023',message='POS_REFUND_ITEM_INVALID';
  end if;
  select quantity into v_sold_qty from public.pos_sale_items where id=v_sale_item_id and sale_id=p_sale_id for update;
  if not found then raise exception using errcode='23503',message='POS_REFUND_ITEM_SALE_MISMATCH';end if;
  select coalesce(sum(ri.quantity),0)::integer into v_refunded_qty
   from public.pos_refund_items ri join public.refund_records rr on rr.id=ri.refund_id
   where ri.sale_item_id=v_sale_item_id and rr.status in ('requested','approved','processed');
  if v_qty>v_sold_qty-v_refunded_qty then raise exception using errcode='23514',message='POS_REFUND_ITEM_QUANTITY_EXCEEDED';end if;
  v_sum:=v_sum+v_line_amount;
 end loop;
 if v_sum<>p_amount_idr or p_amount_idr>v_sale.total_idr then raise exception using errcode='23514',message='POS_REFUND_ITEM_TOTAL_MISMATCH';end if;
 insert into public.refund_records(refund_code,order_id,payment_record_id,pos_sale_id,branch_id,tenant_id,amount_idr,reason,status,requested_by,idempotency_key,payload_fingerprint)
 values('DLC-RF-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  null,null,p_sale_id,p_branch_id,p_tenant_id,p_amount_idr,btrim(p_reason),'requested',p_actor_user_id,btrim(p_idempotency_key),v_fp)
 returning * into v_refund;
 for v_item in select value from jsonb_array_elements(p_items) loop
  insert into public.pos_refund_items(tenant_id,branch_id,refund_id,sale_item_id,quantity,amount_idr)
  values(p_tenant_id,p_branch_id,v_refund.id,(v_item->>'sale_item_id')::uuid,(v_item->>'quantity')::integer,(v_item->>'amount_idr')::bigint);
 end loop;
 select id into v_approval_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_requested','refund_record',v_refund.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,'amount_idr',p_amount_idr,'approval_id',v_approval_id));
 return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);
end $$;
revoke all on function public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb) from public,anon,authenticated;
grant execute on function public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb) to service_role;

create or replace function public.pos_decide_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_refund_id uuid,
 p_decision text,p_reason text,p_expected_version integer
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_refund public.refund_records%rowtype; v_approval public.executive_approval_requests%rowtype;
 v_claim jsonb; v_decision jsonb; v_normalized text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_REFUND_DECISION_INVALID';
 end if;
 select * into v_refund from public.refund_records where id=p_refund_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found or v_refund.status<>'requested' then raise exception using errcode='23514',message='POS_REFUND_NOT_REQUESTED';end if;
 select * into v_approval from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=p_refund_id
  order by created_at desc limit 1 for update;
 if not found then raise exception using errcode='P0002',message='POS_REFUND_APPROVAL_NOT_FOUND';end if;
 if p_expected_version is not null and v_approval.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 v_claim:=public.claim_approval(p_actor_user_id,p_tenant_id,array[p_branch_id],v_approval.id,v_approval.version);
 v_normalized:=case when p_decision in ('approve','approved') then 'approve' else 'reject' end;
 v_decision:=public.decide_approval(p_actor_user_id,p_tenant_id,array[p_branch_id],v_approval.id,v_normalized,btrim(p_reason),(v_claim->>'version')::integer);
 select * into v_refund from public.refund_records where id=p_refund_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_'||v_normalized,'refund_record',p_refund_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'approval_id',v_approval.id,'approval_version',v_decision->>'version'));
 return jsonb_build_object('refundId',p_refund_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_refund.status,'approvalId',v_approval.id);
end $$;
revoke all on function public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer) to service_role;

create or replace function public.pos_process_refund_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_refund_id uuid,
 p_idempotency_key text,p_provider_reference text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_refund public.refund_records%rowtype; v_sale public.pos_sales%rowtype;
 v_existing public.pos_refund_process_requests%rowtype; v_fp text; v_refunded bigint; v_response jsonb;
 v_credit_account text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_provider_reference is null or length(btrim(p_provider_reference)) not between 1 and 180 then
  raise exception using errcode='22023',message='POS_REFUND_PROCESS_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 v_fp:=encode(extensions.digest(jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'refund_id',p_refund_id,'provider_reference',btrim(p_provider_reference))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_refund_process_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.payload_fingerprint<>v_fp then raise exception using errcode='23505',message='POS_REFUND_PROCESS_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 select * into v_refund from public.refund_records where id=p_refund_id and tenant_id=p_tenant_id and branch_id=p_branch_id for update;
 if not found or v_refund.status<>'approved' then raise exception using errcode='23514',message='POS_REFUND_NOT_APPROVED';end if;
 if v_refund.requested_by=p_actor_user_id or v_refund.reviewed_by=p_actor_user_id then
  raise exception using errcode='42501',message='POS_REFUND_PROCESSOR_SEPARATION_OF_DUTIES';
 end if;
 update public.refund_records set status='processed',processed_by=p_actor_user_id,external_reference=btrim(p_provider_reference),processed_at=now()
  where id=p_refund_id and status='approved';
 select * into v_sale from public.pos_sales where id=v_refund.pos_sale_id and branch_id=p_branch_id for update;
 if not found then raise exception using errcode='P0002',message='POS_REFUND_SALE_NOT_FOUND';end if;
 select coalesce(sum(amount_idr),0)::bigint into v_refunded from public.refund_records
  where pos_sale_id=v_sale.id and status='processed';
 update public.pos_sales set payment_status=case when v_refunded>=v_sale.total_idr then 'refunded' else 'partially_refunded' end
  where id=v_sale.id and payment_status in ('paid','partially_refunded');
 v_credit_account:=case v_sale.payment_method when 'cash' then 'Cash on Hand' when 'bank_transfer' then 'Bank Clearing'
  when 'qris' then 'QRIS Clearing' else 'Midtrans Clearing' end;
 insert into public.finance_journal_entries(entry_code,branch_id,source_type,source_id,entry_date,debit_account,credit_account,amount_idr,description,status,created_by)
 values(left('POSREFUND-'||v_refund.refund_code,60),p_branch_id,'pos_refund',p_refund_id,current_date,'Sales Returns',v_credit_account,
  v_refund.amount_idr,'POS refund '||v_refund.refund_code,'posted',p_actor_user_id)
 on conflict do nothing;
 v_response:=jsonb_build_object('refundId',p_refund_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','processed',
  'processedAmountIdr',v_refund.amount_idr,'salePaymentStatus',case when v_refunded>=v_sale.total_idr then 'refunded' else 'partially_refunded' end);
 insert into public.pos_refund_process_requests(tenant_id,refund_id,idempotency_key,payload_fingerprint,response)
 values(p_tenant_id,p_refund_id,btrim(p_idempotency_key),v_fp,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_refund_processed','refund_record',p_refund_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',v_sale.id,'amount_idr',v_refund.amount_idr,'provider_reference',btrim(p_provider_reference)));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $$;
revoke all on function public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_process_refund_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

create or replace function public.pos_void_sale_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,
 p_idempotency_key text,p_reason text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_sale public.pos_sales%rowtype; v_existing public.pos_sale_void_requests%rowtype;
 v_movement public.stock_movements%rowtype; v_ticket public.kitchen_tickets%rowtype;
 v_response jsonb; v_restored integer:=0;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120
  or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then
  raise exception using errcode='22023',message='POS_SALE_VOID_INPUT_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.pos_sale_void_requests where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_existing.sale_id<>p_sale_id or v_existing.reason<>btrim(p_reason) then raise exception using errcode='23505',message='POS_SALE_VOID_IDEMPOTENCY_MISMATCH';end if;
  return v_existing.response||jsonb_build_object('idempotentReplay',true);
 end if;
 select s.* into v_sale from public.pos_sales s join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id for update of s;
 if not found or v_sale.payment_status<>'pending' then raise exception using errcode='23514',message='POS_SALE_NOT_VOIDABLE';end if;
 if exists(select 1 from public.pos_sale_tenders where sale_id=p_sale_id) then raise exception using errcode='23514',message='POS_SALE_HAS_TENDER';end if;
 if exists(select 1 from public.pos_payment_intents where sale_id=p_sale_id and status='pending') then
  raise exception using errcode='55000',message='POS_MIDTRANS_CANCEL_PROVIDER_REQUIRED';
 end if;
 if exists(select 1 from public.pos_manual_payment_submissions s left join public.pos_manual_payment_decisions d on d.submission_id=s.id
  where s.sale_id=p_sale_id and (d.id is null or d.decision='approved')) then
  raise exception using errcode='55000',message='POS_MANUAL_PAYMENT_SUBMISSION_MUST_BE_RESOLVED';
 end if;
 if exists(select 1 from public.kitchen_tickets where pos_sale_id=p_sale_id and status not in ('queued','accepted','cancelled')) then
  raise exception using errcode='55000',message='POS_KITCHEN_TICKET_ALREADY_IN_PRODUCTION';
 end if;
 for v_movement in select * from public.stock_movements where reference_type='pos_sale' and reference_id=p_sale_id and movement_type='issue' for update loop
  update public.branch_inventory set on_hand=on_hand+v_movement.quantity,updated_at=now()
   where branch_id=v_movement.branch_id and inventory_item_id=v_movement.inventory_item_id;
  if not found then raise exception using errcode='23503',message='POS_VOID_INVENTORY_BALANCE_NOT_FOUND';end if;
  insert into public.stock_movements(branch_id,inventory_item_id,movement_type,quantity,reference_type,reference_id,notes,created_by)
  values(v_movement.branch_id,v_movement.inventory_item_id,'adjustment_in',v_movement.quantity,'pos_sale_void',p_sale_id,
   'Reversal of issue movement '||v_movement.id::text||' for voided sale '||v_sale.transaction_code,p_actor_user_id);
  v_restored:=v_restored+1;
 end loop;
 for v_ticket in select * from public.kitchen_tickets where pos_sale_id=p_sale_id and status in ('queued','accepted') for update loop
  update public.kitchen_tickets set status='cancelled',cancelled_at=now(),version=version+1,updated_at=now() where id=v_ticket.id;
  insert into public.kitchen_ticket_events(tenant_id,branch_id,ticket_id,actor_user_id,old_status,new_status,expected_version,source_event_id,notes)
  values(p_tenant_id,p_branch_id,v_ticket.id,p_actor_user_id,v_ticket.status,'cancelled',v_ticket.version,
   'pos-void:'||p_sale_id::text||':'||v_ticket.id::text,btrim(p_reason)) on conflict do nothing;
 end loop;
 update public.pos_sales set payment_status='voided' where id=p_sale_id and branch_id=p_branch_id;
 update public.pos_payment_intents set status='cancelled',updated_at=now() where sale_id=p_sale_id and status in ('failed','expired');
 v_response:=jsonb_build_object('saleId',p_sale_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','voided','restoredStockMovements',v_restored);
 insert into public.pos_sale_void_requests(tenant_id,branch_id,sale_id,idempotency_key,reason,actor_user_id,response)
 values(p_tenant_id,p_branch_id,p_sale_id,btrim(p_idempotency_key),btrim(p_reason),p_actor_user_id,v_response);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'pos_sale_voided','pos_sale',p_sale_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'reason',btrim(p_reason),'restored_stock_movements',v_restored));
 return v_response||jsonb_build_object('idempotentReplay',false);
end $$;
revoke all on function public.pos_void_sale_atomic(uuid,uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_void_sale_atomic(uuid,uuid,uuid,uuid,text,text) to service_role;

```

## 20261203140629 — pos_cash_preallocated_tender_finalization

- Current source candidate: `supabase/migrations/20261203134000_pos_cash_preallocated_tender_finalization.sql`
- Applied body MD5: `d37cf041de9e4e7538751ee4aa6acdda`
- Applied body length: 2968 characters
- Archive status: exact database body preserved; source divergence unresolved

```sql
-- Finalize the cash tender row already allocated by erp_create_pos_sale_idempotent.
-- pos_create_order_with_fulfillment_atomic calls pos_record_tender_atomic afterwards
-- to materialize the immutable receipt, Finance journal and audit/idempotency records.
-- Reuse exactly one actor-bound preallocated cash tender instead of inserting a duplicate.
begin;

do $migration$
declare
  v_definition text;
  v_old text := $old$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total+p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';end if;
 select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
 returning id into v_tender_id;
$old$;
  v_new text := $new$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total=0 then
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
  insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
  values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
  returning id into v_tender_id;
 elsif p_payment_method='cash'
   and v_total=v_sale.total_idr
   and (select count(*) from public.pos_sale_tenders where sale_id=p_sale_id)=1
   and not exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
 then
  select t.id into v_tender_id
  from public.pos_sale_tenders t
  where t.sale_id=p_sale_id
    and t.branch_id=p_branch_id
    and t.tender_sequence=1
    and t.payment_method='cash'
    and t.amount_idr=p_amount_idr
    and t.created_by=p_actor_user_id
    and t.reference is null
  order by t.tender_sequence
  limit 1
  for update;
  if v_tender_id is null then
   raise exception using errcode='23514',message='POS_TENDER_PREALLOCATED_MISMATCH';
  end if;
 else
  raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';
 end if;
$new$;
begin
  v_definition := pg_get_functiondef(
    'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
  );
  if position(v_old in v_definition)=0 then
    raise exception 'pos_record_tender_atomic_preallocation_anchor_missing';
  end if;
  if position('POS_TENDER_PREALLOCATED_MISMATCH' in v_definition)>0 then
    raise exception 'pos_record_tender_atomic_preallocation_patch_already_present';
  end if;
  execute replace(v_definition,v_old,v_new);
end
$migration$;
```

