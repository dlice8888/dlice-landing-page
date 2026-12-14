-- Sales may consume Finished Goods only; raw-material consumption is production-only.
-- This is a schema/trigger contract test. It creates no operational fixtures.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

select ok(
  exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relname='pos_sales'
      and t.tgname='pos_sales_consume_finished_goods' and not t.tgisinternal
  ),
  'POS sales are wired to the Finished Goods consumption trigger'
);

select ok(
  position('finished_goods_movements' in lower(pg_get_functiondef(
    to_regprocedure('public.consume_finished_goods_for_pos_sale()')
  ))) > 0
  and position('production_batch_outputs' in lower(pg_get_functiondef(
    to_regprocedure('public.consume_finished_goods_for_pos_sale()')
  ))) > 0,
  'POS consumption reads production outputs and writes the Finished Goods ledger'
);

select ok(
  position('stock_movements' in lower(pg_get_functiondef(
    to_regprocedure('public.consume_finished_goods_for_pos_sale()')
  ))) = 0
  and position('recipe_ingredients' in lower(pg_get_functiondef(
    to_regprocedure('public.consume_finished_goods_for_pos_sale()')
  ))) = 0
  and position('public.recipes' in lower(pg_get_functiondef(
    to_regprocedure('public.consume_finished_goods_for_pos_sale()')
  ))) = 0,
  'POS sale path never consumes raw-material stock or reads confidential recipe composition'
);

select ok(
  position('erp_record_stock_movement' in lower(pg_get_functiondef(
    to_regprocedure('public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid)')
  ))) > 0
  and position('production_consumptions' in lower(pg_get_functiondef(
    to_regprocedure('public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid)')
  ))) > 0,
  'Raw-material stock movements are recorded by production batch completion'
);

select ok(
  exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relname='production_batches'
      and t.tgname='trg_record_production_batch_output' and not t.tgisinternal
  ),
  'Completed production batches are the source trigger for Finished Goods outputs'
);

select ok(
  position('production_output' in lower(pg_get_functiondef(
    to_regprocedure('public.record_production_batch_output()')
  ))) > 0
  and position('finished_goods_movements' in lower(pg_get_functiondef(
    to_regprocedure('public.record_production_batch_output()')
  ))) > 0,
  'Production output is posted as an immutable Finished Goods ledger event'
);

select ok(
  exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    join pg_proc p on p.oid=t.tgfoid
    where n.nspname='public' and c.relname='finished_goods_movements'
      and t.tgname='finished_goods_movements_immutable'
      and p.proname='reject_finished_goods_movement_mutation'
      and not t.tgisinternal
  ),
  'Finished Goods ledger UPDATE and DELETE are rejected'
);

select * from finish();
rollback;
