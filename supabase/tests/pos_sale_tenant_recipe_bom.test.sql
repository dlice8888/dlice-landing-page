-- Contract checks for tenant-scoped POS recipe/BOM consumption.
begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

select ok(
 exists(select 1 from information_schema.tables where table_schema='public' and table_name='pos_sale_recipe_snapshots'),
 'POS sale recipe snapshot table exists'
);
select ok(
 exists(select 1 from pg_indexes where schemaname='public' and tablename='pos_sale_recipe_snapshots' and indexname='pos_sale_recipe_snapshots_sale_item_id_key'),
 'one immutable recipe snapshot is enforced per sale item'
);
select ok(
 exists(select 1 from pg_trigger where tgrelid='public.pos_sale_recipe_snapshots'::regclass and tgname='pos_sale_recipe_snapshots_immutable' and not tgisinternal),
 'recipe snapshot update/delete is guarded by an immutable trigger'
);
select ok(
 (select relrowsecurity from pg_class where oid='public.pos_sale_recipe_snapshots'::regclass),
 'recipe snapshots have row-level security enabled'
);
select ok(
 not has_table_privilege('authenticated','public.pos_sale_recipe_snapshots','SELECT'),
 'authenticated users cannot directly read recipe snapshots'
);
select ok(
 not has_function_privilege('authenticated','public.reject_pos_sale_recipe_snapshot_mutation()','EXECUTE')
 and not has_function_privilege('service_role','public.reject_pos_sale_recipe_snapshot_mutation()','EXECUTE'),
 'immutable trigger function is not directly executable by application roles'
);
select ok(
 not (select prosecdef from pg_proc where oid='public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid)'::regprocedure),
 'BOM consumption helper remains SECURITY INVOKER'
);
select alike(
 pg_get_functiondef('public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid)'::regprocedure),
 '%production_floor_consumes_raw_materials%',
 'POS BOM helper is inert because raw materials are consumed by production batches'
);
select ok(
 position('Deduct theoretical recipe consumption' in pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure))=0
 and position('from public.recipe_ingredients' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))=0,
 'POS checkout contains no direct recipe ingredient consumption'
);
select ok(
 not exists(select 1 from pg_trigger where tgrelid='public.orders'::regclass and tgname='dlice_order_recipe_stock_consumption' and not tgisinternal),
 'legacy order payment trigger no longer consumes raw materials'
);
select ok(
 exists(select 1 from pg_trigger where tgrelid='public.pos_sales'::regclass and tgname='pos_sales_consume_finished_goods' and not tgisinternal),
 'paid POS sales defer finished-goods consumption until sale items exist'
);
select ok(
 exists(select 1 from information_schema.tables where table_schema='public' and table_name='finished_goods_movements')
 and exists(select 1 from information_schema.tables where table_schema='public' and table_name='tenant_finished_goods_policies')
 and exists(select 1 from information_schema.tables where table_schema='public' and table_name='finished_goods_reservations'),
 'finished goods have tenant policy, payment reservations, and immutable movement ledger'
);
select ok(
 not has_table_privilege('authenticated','public.finished_goods_movements','SELECT')
 and not has_table_privilege('authenticated','public.tenant_finished_goods_policies','SELECT')
 and not has_table_privilege('authenticated','public.finished_goods_reservations','SELECT'),
 'finished-goods ledger, reservations and policy are not directly readable by authenticated clients'
);
select alike(
 pg_get_functiondef('public.set_tenant_finished_goods_tracking_atomic(uuid,uuid,uuid,boolean,text)'::regprocedure),
 '%PLATFORM_OWNER_REQUIRED%FINISHED_GOODS_INITIAL_PRODUCTION_OUTPUT_REQUIRED%FINISHED_GOODS_LEDGER_RECONCILIATION_REQUIRED%',
 'only Platform Owner can enable finished-goods tracking after approved catalog and initial production output'
);
select alike(
 pg_get_functiondef('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)'::regprocedure),
 '%PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED%',
 'database recipe authoring RPC requires Platform Owner even when invoked with service role'
);
select alike(
 pg_get_functiondef('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)'::regprocedure),
 '%PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED%raw_app_meta_data%v_req.created_by=p_actor_user_id%',
 'Platform Owner approval remains separated from the Owner who created the change request'
);
select alike(
 pg_get_functiondef('public.erp_complete_production_batch(uuid,numeric,numeric,jsonb,uuid)'::regprocedure),
 '%PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED%',
 'raw-material consumption payload for production completion is Owner-only'
);
select ok(
 position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in pg_get_functiondef('public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)'::regprocedure))>0
 and position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in pg_get_functiondef('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)'::regprocedure))>0
 and position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in pg_get_functiondef('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)'::regprocedure))>0
 and position('PLATFORM_OWNER_RECIPE_ACCESS_REQUIRED' in pg_get_functiondef('public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)'::regprocedure))>0,
 'all recipe-derived prep, routing, mapping and consumption RPCs require Platform Owner'
);
select ok(
 exists(select 1 from pg_trigger where tgrelid='public.finished_goods_movements'::regclass and tgname='finished_goods_movements_immutable' and not tgisinternal)
 and not has_function_privilege('authenticated','public.reject_finished_goods_movement_mutation()','EXECUTE')
 and not has_function_privilege('service_role','public.reject_finished_goods_movement_mutation()','EXECUTE'),
 'finished-goods movement ledger is append-only and trigger function is not directly executable'
);
select ok(
 has_table_privilege('service_role','public.finished_goods_movements','SELECT')
 and has_table_privilege('service_role','public.finished_goods_movements','INSERT')
 and not has_table_privilege('service_role','public.finished_goods_movements','UPDATE')
 and not has_table_privilege('service_role','public.finished_goods_movements','DELETE'),
 'service role can append/read Finished Goods ledger but cannot mutate or delete ledger rows'
);
select alike(
 pg_get_functiondef('public.record_production_batch_output()'::regprocedure),
 '%finished_goods_movements%production_output%',
 'production completion appends Finished Goods output to the immutable ledger'
);
select alike(
 pg_get_functiondef('public.consume_finished_goods_for_pos_sale()'::regprocedure),
 '%FINISHED_GOODS_INSUFFICIENT_STOCK%status=''reserved''%status=''consumed''%status=''released''%',
 'pending sales reserve finished goods, paid sales consume them, and void/refund releases unconsumed reservations'
);

select ok(
 not (select prosecdef from pg_proc where oid='public.set_tenant_recipe_bom_enforcement_atomic(uuid,uuid,boolean,text)'::regprocedure),
 'tenant BOM enforcement toggle remains SECURITY INVOKER'
);
select alike(
 pg_get_functiondef('public.set_tenant_recipe_bom_enforcement_atomic(uuid,uuid,boolean,text)'::regprocedure),
 '%platform_owner_required%tenant_recipe_bom_setup_incomplete%',
 'only Platform Owner can enable tenant BOM after catalog, recipe, BOM, inventory and UOM readiness checks'
);

select * from finish();
rollback;
