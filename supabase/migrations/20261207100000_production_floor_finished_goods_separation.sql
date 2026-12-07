-- Production-floor inventory separation:
-- Raw materials are consumed only by production batches. POS consumes finished-goods
-- outputs from completed batches; it never executes a recipe/BOM.
begin;

create table if not exists public.tenant_finished_goods_policies (
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  tracking_enabled boolean not null default false,
  reason text not null check (length(btrim(reason)) >= 8),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (tenant_id, product_id)
);

alter table public.tenant_finished_goods_policies enable row level security;
drop policy if exists tenant_finished_goods_policies_service_role_only on public.tenant_finished_goods_policies;
create policy tenant_finished_goods_policies_service_role_only
  on public.tenant_finished_goods_policies for all to service_role
  using (true) with check (true);
revoke all on public.tenant_finished_goods_policies from public, anon, authenticated;
grant select, insert, update on public.tenant_finished_goods_policies to service_role;

create table if not exists public.finished_goods_reservations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null references public.branches(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  output_id uuid not null references public.production_batch_outputs(id) on delete restrict,
  batch_id uuid not null references public.production_batches(id) on delete restrict,
  sale_id uuid not null references public.pos_sales(id) on delete restrict,
  sale_item_id uuid not null references public.pos_sale_items(id) on delete restrict,
  quantity numeric(14,3) not null check (quantity > 0),
  status text not null default 'reserved' check (status in ('reserved','consumed','released')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (sale_item_id,output_id)
);
create index if not exists finished_goods_reservations_sale_item_idx
  on public.finished_goods_reservations(sale_item_id,status);
create index if not exists finished_goods_reservations_tenant_branch_idx
  on public.finished_goods_reservations(tenant_id,branch_id,status,created_at);
alter table public.finished_goods_reservations enable row level security;
drop policy if exists finished_goods_reservations_service_role_only on public.finished_goods_reservations;
create policy finished_goods_reservations_service_role_only
  on public.finished_goods_reservations for all to service_role
  using (true) with check (true);
revoke all on public.finished_goods_reservations from public,anon,authenticated;
grant select,insert,update on public.finished_goods_reservations to service_role;

create table if not exists public.finished_goods_movements (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null references public.branches(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  output_id uuid not null references public.production_batch_outputs(id) on delete restrict,
  batch_id uuid not null references public.production_batches(id) on delete restrict,
  sale_id uuid references public.pos_sales(id) on delete restrict,
  sale_item_id uuid references public.pos_sale_items(id) on delete restrict,
  movement_type text not null check (movement_type in ('production_output','sale')),
  quantity numeric(14,3) not null check (quantity > 0),
  created_at timestamptz not null default now(),
  check (
    (movement_type='production_output' and sale_id is null and sale_item_id is null)
    or (movement_type='sale' and sale_id is not null and sale_item_id is not null)
  )
);
create index if not exists finished_goods_movements_tenant_branch_created_idx
  on public.finished_goods_movements(tenant_id, branch_id, created_at desc);
create index if not exists finished_goods_movements_sale_item_idx
  on public.finished_goods_movements(sale_item_id) where movement_type='sale';
create index if not exists finished_goods_movements_output_idx
  on public.finished_goods_movements(output_id, created_at);
create unique index if not exists finished_goods_movements_sale_output_key
  on public.finished_goods_movements(sale_item_id, output_id) where movement_type='sale';
create unique index if not exists finished_goods_movements_batch_output_key
  on public.finished_goods_movements(batch_id, output_id) where movement_type='production_output';

-- Backfill the production-output side of the ledger from already completed batches.
insert into public.finished_goods_movements(
  tenant_id,branch_id,product_id,output_id,batch_id,movement_type,quantity
)
select pbo.tenant_id,pbo.branch_id,pbo.product_id,pbo.id,pbo.batch_id,'production_output',
  coalesce(pb.actual_good_quantity,pbo.available_quantity)
from public.production_batch_outputs pbo
join public.production_batches pb on pb.id=pbo.batch_id
where coalesce(pb.actual_good_quantity,pbo.available_quantity)>0
  and not exists (
    select 1 from public.finished_goods_movements fgm
    where fgm.output_id=pbo.id and fgm.movement_type='production_output'
  )
on conflict do nothing;
create or replace function public.reject_finished_goods_movement_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode='55000', message='FINISHED_GOODS_MOVEMENT_IMMUTABLE';
end;
$$;
revoke all on function public.reject_finished_goods_movement_mutation() from public,anon,authenticated,service_role;
drop trigger if exists finished_goods_movements_immutable on public.finished_goods_movements;
create trigger finished_goods_movements_immutable
  before update or delete on public.finished_goods_movements
  for each row execute function public.reject_finished_goods_movement_mutation();

alter table public.finished_goods_movements enable row level security;
drop policy if exists finished_goods_movements_service_role_only on public.finished_goods_movements;
create policy finished_goods_movements_service_role_only
  on public.finished_goods_movements for all to service_role
  using (true) with check (true);
revoke all on public.finished_goods_movements from public, anon, authenticated;
grant select, insert on public.finished_goods_movements to service_role;

-- Production batch completion is the only normal source of Finished Goods.
-- Keep the existing production output trigger, but append its immutable ledger event.
create or replace function public.record_production_batch_output()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid;
  v_product uuid;
  v_output_id uuid;
begin
  if new.status='completed' and old.status is distinct from 'completed'
     and coalesce(new.actual_good_quantity,0)>0 then
    select b.tenant_id,r.product_id into v_tenant,v_product
    from public.branches b
    join public.recipes r on r.id=new.recipe_id
    where b.id=new.branch_id;
    if v_tenant is null or v_product is null then
      raise exception 'production_batch_tenant_or_product_missing';
    end if;
    if not exists (
      select 1 from public.tenant_product_catalog tpc
      where tpc.tenant_id=v_tenant and tpc.product_id=v_product
        and tpc.is_active=true and tpc.mapping_status='approved'
    ) then
      raise exception using errcode='42501',message='PRODUCTION_OUTPUT_PRODUCT_NOT_IN_TENANT_CATALOG';
    end if;
    if not exists (
      select 1 from public.tenant_recipe_scopes trs
      where trs.tenant_id=v_tenant and trs.recipe_id=new.recipe_id
        and trs.product_id=v_product and trs.is_active
    ) then
      raise exception using errcode='42501',message='PRODUCTION_OUTPUT_RECIPE_NOT_IN_TENANT_SCOPE';
    end if;

    insert into public.production_batch_outputs(
      tenant_id,branch_id,batch_id,product_id,available_quantity
    ) values(v_tenant,new.branch_id,new.id,v_product,new.actual_good_quantity)
    on conflict(batch_id) do nothing
    returning id into v_output_id;
    if v_output_id is null then
      select pbo.id into v_output_id
      from public.production_batch_outputs pbo where pbo.batch_id=new.id;
    end if;
    if v_output_id is null then raise exception 'production_finished_goods_output_missing';end if;

    insert into public.finished_goods_movements(
      tenant_id,branch_id,product_id,output_id,batch_id,movement_type,quantity
    ) values(v_tenant,new.branch_id,v_product,v_output_id,new.id,'production_output',new.actual_good_quantity)
    on conflict do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.record_production_batch_output() from public,anon,authenticated,service_role;

create or replace function public.set_tenant_finished_goods_tracking_atomic(
  p_tenant_id uuid,
  p_product_id uuid,
  p_actor_user_id uuid,
  p_enabled boolean,
  p_reason text
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare v_old boolean := false;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='FINISHED_GOODS_POLICY_SERVICE_ROLE_REQUIRED';
  end if;
  if p_enabled is null or length(btrim(coalesce(p_reason,''))) < 8 then
    raise exception using errcode='22023', message='FINISHED_GOODS_POLICY_INPUT_INVALID';
  end if;
  if not exists (
    select 1
    from public.admin_profiles ap
    join auth.users au on au.id=ap.user_id
    where ap.user_id=p_actor_user_id
      and ap.role='owner'
      and ap.is_active=true
      and au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) then
    raise exception using errcode='42501', message='PLATFORM_OWNER_REQUIRED';
  end if;
  if p_enabled and not exists (
    select 1 from public.tenant_product_catalog tpc
    where tpc.tenant_id=p_tenant_id and tpc.product_id=p_product_id
      and tpc.is_active=true and tpc.mapping_status='approved'
  ) then
    raise exception using errcode='23514', message='FINISHED_GOODS_PRODUCT_CATALOG_NOT_APPROVED';
  end if;
  if p_enabled and not exists (
    select 1 from public.production_batch_outputs pbo
    where pbo.tenant_id=p_tenant_id and pbo.product_id=p_product_id
      and pbo.available_quantity > pbo.reserved_quantity
  ) then
    raise exception using errcode='23514', message='FINISHED_GOODS_INITIAL_PRODUCTION_OUTPUT_REQUIRED';
  end if;
  if p_enabled and exists (
    select 1 from public.pos_sales s
    join public.branches b on b.id=s.branch_id
    join public.pos_sale_items si on si.sale_id=s.id
    where b.tenant_id=p_tenant_id and si.product_id=p_product_id
      and s.payment_status='pending'
  ) then
    raise exception using errcode='23514', message='FINISHED_GOODS_PENDING_SALES_EXIST';
  end if;
  if p_enabled and exists (
    select 1
    from public.production_batch_outputs pbo
    left join lateral (
      select sum(case when fgm.movement_type='production_output' then fgm.quantity
                      when fgm.movement_type='sale' then -fgm.quantity
                      else 0 end) as ledger_balance
      from public.finished_goods_movements fgm
      where fgm.output_id=pbo.id
    ) l on true
    where pbo.tenant_id=p_tenant_id and pbo.product_id=p_product_id
      and coalesce(l.ledger_balance,0)<>pbo.available_quantity
  ) then
    raise exception using errcode='23514', message='FINISHED_GOODS_LEDGER_RECONCILIATION_REQUIRED';
  end if;
  if not p_enabled and exists (
    select 1 from public.finished_goods_reservations r
    where r.tenant_id=p_tenant_id and r.product_id=p_product_id and r.status='reserved'
  ) then
    raise exception using errcode='23514', message='FINISHED_GOODS_PENDING_RESERVATIONS_EXIST';
  end if;
  select coalesce(tfp.tracking_enabled,false) into v_old
  from public.tenant_finished_goods_policies tfp
  where tfp.tenant_id=p_tenant_id and tfp.product_id=p_product_id
  for update;
  v_old := coalesce(v_old,false);
  insert into public.tenant_finished_goods_policies(
    tenant_id,product_id,tracking_enabled,reason,updated_by,updated_at
  ) values (p_tenant_id,p_product_id,p_enabled,left(btrim(p_reason),500),p_actor_user_id,now())
  on conflict (tenant_id,product_id) do update
    set tracking_enabled=excluded.tracking_enabled,
        reason=excluded.reason,
        updated_by=excluded.updated_by,
        updated_at=now();
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'tenant_finished_goods_tracking_changed','tenant_product',p_product_id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'product_id',p_product_id,
      'previous_enabled',v_old,'enabled',p_enabled,'reason',left(btrim(p_reason),500)));
  return jsonb_build_object('tenantId',p_tenant_id,'productId',p_product_id,
    'previousEnabled',v_old,'enabled',p_enabled);
end;
$$;
revoke all on function public.set_tenant_finished_goods_tracking_atomic(uuid,uuid,uuid,boolean,text)
  from public, anon, authenticated;
grant execute on function public.set_tenant_finished_goods_tracking_atomic(uuid,uuid,uuid,boolean,text)
  to service_role;

create or replace function public.consume_finished_goods_for_pos_sale()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_tenant_id uuid;
  v_item record;
  v_output record;
  v_reservation record;
  v_remaining numeric(14,3);
  v_take numeric(14,3);
  v_reserved_total numeric(14,3);
  v_movement_total numeric(14,3);
begin
  if tg_op='UPDATE' and old.payment_status='paid' and new.payment_status='paid' then return new; end if;
  select b.tenant_id into v_tenant_id
  from public.branches b where b.id=new.branch_id;
  if v_tenant_id is null then
    raise exception using errcode='23503', message='FINISHED_GOODS_TENANT_SCOPE_UNRESOLVED';
  end if;

  for v_item in
    select si.id as sale_item_id,si.product_id,si.quantity::numeric as quantity
    from public.pos_sale_items si
    join public.tenant_finished_goods_policies tfp
      on tfp.tenant_id=v_tenant_id and tfp.product_id=si.product_id
     and tfp.tracking_enabled=true
    where si.sale_id=new.id
    order by si.id
  loop
    if not exists (
      select 1 from public.tenant_product_catalog tpc
      where tpc.tenant_id=v_tenant_id and tpc.product_id=v_item.product_id
        and tpc.is_active=true and tpc.mapping_status='approved'
    ) then
      raise exception using errcode='23514',message='FINISHED_GOODS_PRODUCT_CATALOG_NOT_APPROVED';
    end if;

    select coalesce(sum(fgm.quantity),0) into v_movement_total
    from public.finished_goods_movements fgm
    where fgm.sale_item_id=v_item.sale_item_id and fgm.movement_type='sale';
    select coalesce(sum(fgr.quantity),0) into v_reserved_total
    from public.finished_goods_reservations fgr
    where fgr.sale_item_id=v_item.sale_item_id and fgr.status='reserved';

    if new.payment_status='pending' then
      if v_movement_total>0 then
        raise exception using errcode='23514',message='FINISHED_GOODS_PAID_SALE_CANNOT_RETURN_TO_PENDING';
      end if;
      if v_reserved_total>0 then
        if v_reserved_total<>v_item.quantity then
          raise exception using errcode='23514',message='FINISHED_GOODS_PARTIAL_RESERVATION';
        end if;
        continue;
      end if;
      v_remaining:=v_item.quantity;
      for v_output in
        select pbo.id,pbo.batch_id,pbo.available_quantity,pbo.reserved_quantity
        from public.production_batch_outputs pbo
        where pbo.tenant_id=v_tenant_id and pbo.branch_id=new.branch_id
          and pbo.product_id=v_item.product_id
          and pbo.available_quantity>pbo.reserved_quantity
        order by pbo.created_at,pbo.id
        for update
      loop
        exit when v_remaining<=0;
        v_take:=least(v_remaining,v_output.available_quantity-v_output.reserved_quantity);
        if v_take<=0 then continue; end if;
        update public.production_batch_outputs
        set reserved_quantity=reserved_quantity+v_take,updated_at=now()
        where id=v_output.id and available_quantity-reserved_quantity>=v_take;
        if not found then
          raise exception using errcode='40001',message='FINISHED_GOODS_RESERVATION_CONCURRENTLY_CHANGED';
        end if;
        insert into public.finished_goods_reservations(
          tenant_id,branch_id,product_id,output_id,batch_id,sale_id,sale_item_id,quantity,status
        ) values(v_tenant_id,new.branch_id,v_item.product_id,v_output.id,v_output.batch_id,
          new.id,v_item.sale_item_id,v_take,'reserved');
        v_remaining:=v_remaining-v_take;
      end loop;
      if v_remaining>0 then
        raise exception using errcode='23514',message='FINISHED_GOODS_INSUFFICIENT_STOCK';
      end if;

    elsif new.payment_status='paid' then
      if v_movement_total>0 then
        if v_movement_total<>v_item.quantity then
          raise exception using errcode='23514',message='FINISHED_GOODS_PARTIAL_SALE_LEDGER';
        end if;
        continue;
      end if;
      if v_reserved_total>0 then
        if v_reserved_total<>v_item.quantity then
          raise exception using errcode='23514',message='FINISHED_GOODS_PARTIAL_RESERVATION';
        end if;
        for v_reservation in
          select fgr.* from public.finished_goods_reservations fgr
          where fgr.sale_item_id=v_item.sale_item_id and fgr.status='reserved'
          order by fgr.created_at,fgr.id
          for update
        loop
          update public.production_batch_outputs
          set available_quantity=available_quantity-v_reservation.quantity,
              reserved_quantity=reserved_quantity-v_reservation.quantity,
              updated_at=now()
          where id=v_reservation.output_id
            and available_quantity>=v_reservation.quantity
            and reserved_quantity>=v_reservation.quantity;
          if not found then
            raise exception using errcode='40001',message='FINISHED_GOODS_RESERVED_STOCK_CONCURRENTLY_CHANGED';
          end if;
          insert into public.finished_goods_movements(
            tenant_id,branch_id,product_id,output_id,batch_id,sale_id,sale_item_id,movement_type,quantity
          ) values(v_tenant_id,new.branch_id,v_item.product_id,v_reservation.output_id,
            v_reservation.batch_id,new.id,v_item.sale_item_id,'sale',v_reservation.quantity);
          update public.finished_goods_reservations
          set status='consumed',updated_at=now()
          where id=v_reservation.id and status='reserved';
        end loop;
      else
        v_remaining:=v_item.quantity;
        for v_output in
          select pbo.id,pbo.batch_id,pbo.available_quantity,pbo.reserved_quantity
          from public.production_batch_outputs pbo
          where pbo.tenant_id=v_tenant_id and pbo.branch_id=new.branch_id
            and pbo.product_id=v_item.product_id
            and pbo.available_quantity>pbo.reserved_quantity
          order by pbo.created_at,pbo.id
          for update
        loop
          exit when v_remaining<=0;
          v_take:=least(v_remaining,v_output.available_quantity-v_output.reserved_quantity);
          if v_take<=0 then continue; end if;
          update public.production_batch_outputs
          set available_quantity=available_quantity-v_take,updated_at=now()
          where id=v_output.id and available_quantity-reserved_quantity>=v_take;
          if not found then
            raise exception using errcode='40001',message='FINISHED_GOODS_STOCK_CONCURRENTLY_CHANGED';
          end if;
          insert into public.finished_goods_movements(
            tenant_id,branch_id,product_id,output_id,batch_id,sale_id,sale_item_id,movement_type,quantity
          ) values(v_tenant_id,new.branch_id,v_item.product_id,v_output.id,v_output.batch_id,
            new.id,v_item.sale_item_id,'sale',v_take);
          v_remaining:=v_remaining-v_take;
        end loop;
        if v_remaining>0 then
          raise exception using errcode='23514',message='FINISHED_GOODS_INSUFFICIENT_STOCK';
        end if;
      end if;

    elsif new.payment_status in ('voided','refunded','partially_refunded') then
      for v_reservation in
        select fgr.* from public.finished_goods_reservations fgr
        where fgr.sale_item_id=v_item.sale_item_id and fgr.status='reserved'
        order by fgr.created_at,fgr.id
        for update
      loop
        update public.production_batch_outputs
        set reserved_quantity=reserved_quantity-v_reservation.quantity,updated_at=now()
        where id=v_reservation.output_id and reserved_quantity>=v_reservation.quantity;
        if not found then
          raise exception using errcode='40001',message='FINISHED_GOODS_RESERVATION_RELEASE_CONCURRENTLY_CHANGED';
        end if;
        update public.finished_goods_reservations
        set status='released',updated_at=now()
        where id=v_reservation.id and status='reserved';
      end loop;
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function public.consume_finished_goods_for_pos_sale() from public, anon, authenticated, service_role;
drop trigger if exists pos_sales_consume_finished_goods on public.pos_sales;
create constraint trigger pos_sales_consume_finished_goods
  after insert or update on public.pos_sales
  deferrable initially deferred
  for each row execute function public.consume_finished_goods_for_pos_sale();

create or replace function public.reconcile_finished_goods_ledger(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_product_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_rows jsonb;
  v_bad integer;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501',message='FINISHED_GOODS_RECONCILIATION_SERVICE_ROLE_REQUIRED';
  end if;
  if not exists (
    select 1 from public.branches b
    where b.id=p_branch_id and b.tenant_id=p_tenant_id
  ) then
    raise exception using errcode='42501',message='FINISHED_GOODS_RECONCILIATION_BRANCH_SCOPE_DENIED';
  end if;
  select
    count(*) filter(where coalesce(l.ledger_balance,0)<>pbo.available_quantity)::integer,
    coalesce(jsonb_agg(jsonb_build_object(
      'outputId',pbo.id,'batchId',pbo.batch_id,'productId',pbo.product_id,
      'availableQuantity',pbo.available_quantity,'reservedQuantity',pbo.reserved_quantity,
      'ledgerBalance',coalesce(l.ledger_balance,0),
      'matches',coalesce(l.ledger_balance,0)=pbo.available_quantity
    ) order by pbo.created_at,pbo.id),'[]'::jsonb)
  into v_bad,v_rows
  from public.production_batch_outputs pbo
  left join lateral (
    select sum(case when fgm.movement_type='production_output' then fgm.quantity
                    when fgm.movement_type='sale' then -fgm.quantity
                    else 0 end) as ledger_balance
    from public.finished_goods_movements fgm
    where fgm.output_id=pbo.id
  ) l on true
  where pbo.tenant_id=p_tenant_id and pbo.branch_id=p_branch_id
    and pbo.product_id=p_product_id;
  return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'productId',p_product_id,
    'reconciled',coalesce(v_bad,0)=0,'mismatchCount',coalesce(v_bad,0),'outputs',coalesce(v_rows,'[]'::jsonb));
end;
$$;
revoke all on function public.reconcile_finished_goods_ledger(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.reconcile_finished_goods_ledger(uuid,uuid,uuid) to service_role;

-- Retire the legacy order trigger that consumed raw-material BOM at payment/fulfillment.
drop trigger if exists dlice_order_recipe_stock_consumption on public.orders;

create or replace function public.dlice_consume_order_recipe_stock()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  return new;
end;
$$;
revoke all on function public.dlice_consume_order_recipe_stock() from public, anon, authenticated, service_role;

-- The POS BOM helper is deliberately inert: recipe/BOM is a production-only secret,
-- never a sale-time stock calculation.
create or replace function public.consume_pos_sale_recipe_bom_atomic(
  p_branch_id uuid, p_sale_id uuid, p_actor_user_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='POS_RECIPE_BOM_HELPER_SERVICE_ROLE_REQUIRED';
  end if;
  if not exists (
    select 1 from public.pos_sales s
    join public.branches b on b.id=s.branch_id
    where s.id=p_sale_id and s.branch_id=p_branch_id
  ) then
    raise exception using errcode='42501', message='POS_RECIPE_BOM_SALE_SCOPE_DENIED';
  end if;
  return jsonb_build_object('saleId',p_sale_id,'snapshotCount',0,
    'replayed',false,'skipped',true,'reason','production_floor_consumes_raw_materials');
end;
$$;
revoke all on function public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid)
  from public, anon, authenticated;
grant execute on function public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid)
  to service_role;

-- Remove both legacy POS ingredient-consumption paths from the idempotent checkout.
do $migration$
declare
  v_def text;
  v_start integer;
  v_end integer;
  v_anchor text := '  -- Deduct theoretical recipe consumption only for products explicitly enabled for stock tracking.';
  v_after text := '  update public.kitchen_ticket_items kti set';
begin
  v_def := pg_get_functiondef(
    'public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure
  );
  v_start := position(v_anchor in v_def);
  v_end := position(v_after in v_def);
  if v_start = 0 or v_end = 0 or v_end <= v_start then
    raise exception 'POS_LEGACY_RAW_MATERIAL_CONSUMPTION_ANCHOR_MISSING';
  end if;
  v_def := substring(v_def from 1 for v_start-1)
    || E'  -- Raw materials are issued only by production batch completion. POS consumes finished goods via deferred ledger trigger.\n\n'
    || substring(v_def from v_end);
  execute v_def;
end;
$migration$;


-- Restore the staging-only recipe-scope mapper into the migration lineage.
-- This source is now explicit and Owner-only so a clean disposable replay has the same contract.
create or replace function public.map_tenant_recipe_scope(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_actor_user_id uuid,
  p_recipe_id uuid,
  p_product_id uuid,
  p_evidence_reference text
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_existing public.tenant_recipe_scopes%rowtype;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_SERVICE_ROLE_REQUIRED';
  end if;
  if not exists (
    select 1 from public.admin_profiles ap
    join auth.users au on au.id=ap.user_id
    where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
      and au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) then
    raise exception using errcode='42501',message='PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED';
  end if;
  if not exists (
    select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id
  ) then
    raise exception using errcode='42501',message='TENANT_RECIPE_SCOPE_BRANCH_DENIED';
  end if;
  if p_recipe_id is null or p_product_id is null
    or length(btrim(coalesce(p_evidence_reference,''))) not between 1 and 240
    or not exists (
      select 1 from public.tenant_product_catalog tpc
      where tpc.tenant_id=p_tenant_id and tpc.product_id=p_product_id
        and tpc.is_active=true and tpc.mapping_status='approved'
    )
    or not exists (
      select 1 from public.recipes r
      where r.id=p_recipe_id and r.product_id=p_product_id and r.status='active'
    ) then
    raise exception using errcode='22023',message='TENANT_RECIPE_SCOPE_INPUT_INVALID';
  end if;

  select * into v_existing from public.tenant_recipe_scopes
  where tenant_id=p_tenant_id and recipe_id=p_recipe_id for update;
  if found then
    if v_existing.product_id<>p_product_id then
      raise exception using errcode='23505',message='TENANT_RECIPE_SCOPE_PRODUCT_COLLISION';
    end if;
    if v_existing.is_active then
      return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,
        'productId',p_product_id,'replayed',true);
    end if;
    update public.tenant_recipe_scopes
    set is_active=true,approved_by=p_actor_user_id,approved_at=now()
    where tenant_id=p_tenant_id and recipe_id=p_recipe_id;
  else
    insert into public.tenant_recipe_scopes(
      tenant_id,recipe_id,product_id,is_active,approved_by,approved_at
    ) values(p_tenant_id,p_recipe_id,p_product_id,true,p_actor_user_id,now());
  end if;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'tenant_recipe_scope_mapped','tenant_recipe_scope',p_recipe_id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'product_id',p_product_id,'evidence_reference',left(btrim(p_evidence_reference),240)));
  return jsonb_build_object('tenantId',p_tenant_id,'recipeId',p_recipe_id,
    'productId',p_product_id,'replayed',false);
end;
$$;
revoke all on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)
  from public,anon,authenticated;
grant execute on function public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)
  to service_role;

-- Defense in depth: all recipe/BOM authoring, approval, activation, mapping and costing RPCs
-- require the Platform Owner identity even when invoked through a service-role Edge Function.
do $owner_recipe_guard$
declare
  v_signature text;
  v_def text;
  v_marker integer;
  v_end_pos integer;
  v_cut integer;
  v_anchor text;
  v_signatures text[] := array[
    'public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)',
    'public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)',
    'public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)',
    'public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)',
    'public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)',
    'public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)',
    'public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)',
    'public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)',
    'public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)'
  ];
begin
  foreach v_signature in array v_signatures loop
    v_def := pg_get_functiondef(v_signature::regprocedure);
    if position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in v_def)=0 then
      v_marker := position('if coalesce(auth.jwt()->>' in lower(v_def));
      if v_marker=0 then
        raise exception 'PLATFORM_OWNER_RECIPE_GUARD_SERVICE_ROLE_ANCHOR_MISSING:%',v_signature;
      end if;
      v_end_pos := position('end if;' in substring(v_def from v_marker));
      if v_end_pos=0 then
        raise exception 'PLATFORM_OWNER_RECIPE_GUARD_END_ANCHOR_MISSING:%',v_signature;
      end if;
      v_cut := v_marker+v_end_pos-1+length('end if;');
      v_def := substring(v_def from 1 for v_cut)
        || E'
 if not exists (
  select 1 from public.admin_profiles ap
  join auth.users au on au.id=ap.user_id
  where ap.user_id=p_actor_user_id and ap.role=''owner'' and ap.is_active=true
    and au.raw_app_meta_data->''platform_owner''=''true''::jsonb
 ) then raise exception using errcode=''42501'',message=''PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED'';end if;
'
        || substring(v_def from v_cut+1);
      execute v_def;
    end if;
    execute format('revoke all on function %s from public,anon,authenticated',v_signature::regprocedure);
    execute format('grant execute on function %s to service_role',v_signature::regprocedure);
  end loop;

  -- Keep separation of duties, but allow an independently acting Platform Owner to approve.
  v_def := pg_get_functiondef('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)'::regprocedure);
  if position('if coalesce(v_role,'''') not in (''tenant_owner'',''tenant_admin'',''head_ops'') or v_req.created_by=p_actor_user_id then' in v_def)>0 then
    v_def := replace(v_def,
      'if coalesce(v_role,'''') not in (''tenant_owner'',''tenant_admin'',''head_ops'') or v_req.created_by=p_actor_user_id then',
      'if (coalesce(v_role,'''') not in (''tenant_owner'',''tenant_admin'',''head_ops'') and not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id where ap.user_id=p_actor_user_id and ap.role=''owner'' and ap.is_active=true and au.raw_app_meta_data->''platform_owner''=''true''::jsonb)) or v_req.created_by=p_actor_user_id then');
    execute v_def;
  else
    raise exception 'PLATFORM_OWNER_RECIPE_APPROVAL_ROLE_ANCHOR_MISSING';
  end if;

  v_def := pg_get_functiondef('public.erp_activate_recipe(uuid,uuid)'::regprocedure);
  if position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in v_def)=0 then
    v_anchor := E'begin
';
    v_marker := position(v_anchor in v_def);
    if v_marker=0 then raise exception 'PLATFORM_OWNER_RECIPE_ACTIVATION_ANCHOR_MISSING';end if;
    v_cut := v_marker+length(v_anchor)-1;
    v_def := substring(v_def from 1 for v_cut)
      || E' if coalesce(auth.jwt()->>''role'','''')<>''service_role'' then raise exception using errcode=''42501'',message=''RECIPE_ACTIVATION_SERVICE_ROLE_REQUIRED'';end if;
 if not exists (
  select 1 from public.admin_profiles ap
  join auth.users au on au.id=ap.user_id
  where ap.user_id=p_actor_user_id and ap.role=''owner'' and ap.is_active=true
    and au.raw_app_meta_data->''platform_owner''=''true''::jsonb
 ) then raise exception using errcode=''42501'',message=''PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED'';end if;
'
      || substring(v_def from v_cut+1);
    execute v_def;
  end if;
  execute 'revoke all on function public.erp_activate_recipe(uuid,uuid) from public,anon,authenticated';
  execute 'grant execute on function public.erp_activate_recipe(uuid,uuid) to service_role';

  -- Production completion accepts raw-material ingredient IDs/quantities; until a sealed
  -- production-kit workflow exists, only the Owner may submit that confidential payload.
  v_def := pg_get_functiondef('public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid)'::regprocedure);
  if position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in v_def)=0 then
    v_anchor := E'begin
';
    v_marker := position(v_anchor in v_def);
    if v_marker=0 then raise exception 'PLATFORM_OWNER_PRODUCTION_COMPLETION_ANCHOR_MISSING';end if;
    v_cut := v_marker+length(v_anchor)-1;
    v_def := substring(v_def from 1 for v_cut)
      || E' if coalesce(auth.jwt()->>''role'','''')<>''service_role'' then raise exception using errcode=''42501'',message=''PRODUCTION_COMPLETION_SERVICE_ROLE_REQUIRED'';end if;
 if not exists (
  select 1 from public.admin_profiles ap
  join auth.users au on au.id=ap.user_id
  where ap.user_id=p_actor_user_id and ap.role=''owner'' and ap.is_active=true
    and au.raw_app_meta_data->''platform_owner''=''true''::jsonb
 ) then raise exception using errcode=''42501'',message=''PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED'';end if;
'
      || substring(v_def from v_cut+1);
    execute v_def;
  end if;
  execute 'revoke all on function public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid) from public,anon,authenticated';
  execute 'grant execute on function public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid) to service_role';
end;
$owner_recipe_guard$;

commit;
