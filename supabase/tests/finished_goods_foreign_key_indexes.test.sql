-- Foreign-key index coverage for the Finished Goods production and POS path.
begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_movements_branch_id_idx'),
  'Finished Goods movement branch foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_movements_product_id_idx'),
  'Finished Goods movement product foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_movements_sale_id_idx'),
  'Finished Goods movement sale foreign key is indexed');

select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_reservations_batch_id_idx'),
  'Finished Goods reservation batch foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_reservations_branch_id_idx'),
  'Finished Goods reservation branch foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_reservations_output_id_idx'),
  'Finished Goods reservation output foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_reservations_product_id_idx'),
  'Finished Goods reservation product foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='finished_goods_reservations_sale_id_idx'),
  'Finished Goods reservation sale foreign key is indexed');

select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='production_batch_outputs_branch_batch_idx'),
  'Production output branch/batch composite foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='production_batch_outputs_product_id_idx'),
  'Production output product foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='production_batch_outputs_tenant_product_idx'),
  'Production output tenant/product composite foreign key is indexed');

select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='tenant_finished_goods_policies_product_id_idx'),
  'Finished Goods policy product foreign key is indexed');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='tenant_finished_goods_policies_updated_by_idx'),
  'Finished Goods policy updated-by foreign key is indexed');

select * from finish();
rollback;
