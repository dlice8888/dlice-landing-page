-- Contract checks for tenant-scoped POS recipe/BOM consumption.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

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
 '%tenant_recipe_scopes%tenant_product_catalog%recipe_bom_versions%tenant_inventory_catalog%stock_movements%',
 'BOM consumption is scoped to tenant catalog, recipe scope, active BOM and tenant inventory'
);
select alike(
 pg_get_functiondef('public.consume_pos_sale_recipe_bom_atomic(uuid,uuid,uuid)'::regprocedure),
 '%tenant_recipe_bom_enabled%',
 'BOM consumer remains dormant until the tenant enforcement flag is explicitly enabled'
);
select ok(
 position('consume_pos_sale_recipe_bom_atomic' in pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure))>0
 and position('tenant_recipe_bom_enabled' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))>0
 and position('if sold.stock_tracking_enabled and not coalesce' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))>0
 and position('from public.recipe_ingredients' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))>0,
 'legacy recipe consumption is retained only while tenant BOM enforcement is disabled'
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
