begin;
select plan(70);

select ok(to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])') is not null,'Menu RPC: publish_product_catalog');
select ok(to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)') is not null,'Menu RPC: map_tenant_inventory_item');
select ok(to_regprocedure('public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)') is not null,'Menu RPC: map_tenant_recipe_scope');
select ok(to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)') is not null,'Menu RPC: set_branch_product_availability');
select ok(to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)') is not null,'Menu RPC: resolve_effective_product_price');
select ok(to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)') is not null,'Menu RPC: request_product_price_change');
select ok(to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)') is not null,'Menu RPC: save_recipe_bom');
select ok(to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)') is not null,'Menu RPC: activate_recipe_version');
select ok(to_regprocedure('public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text)') is not null,'Menu RPC: quote_menu_stock_availability');
select ok(to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)') is not null,'Menu RPC: request_recipe_change');
select ok(to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)') is not null,'Menu RPC: approve_and_rollout_recipe_change');

select ok(to_regprocedure('public.list_kitchen_station_board(uuid,uuid,uuid,uuid)') is not null,'Kitchen RPC: list_kitchen_station_board');
select ok(to_regprocedure('public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text)') is not null,'Kitchen RPC: dispatch_kitchen_ticket_atomic');
select ok(to_regprocedure('public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamp with time zone,integer)') is not null,'Kitchen RPC: evaluate_kitchen_prep_sla_atomic');
select ok(to_regprocedure('public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text)') is not null,'Kitchen RPC: transition_kitchen_ticket_scoped');
select ok(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)') is not null,'Kitchen RPC: calculate_recipe_yield_cost');
select ok(to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)') is not null,'Kitchen RPC: create_production_prep_plan');
select ok(to_regprocedure('public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)') is not null,'Kitchen RPC: complete_production_batch_scoped');
select ok(to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)') is not null,'Kitchen RPC: reconcile_production_batch_ledger');
select ok(to_regprocedure('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)') is not null,'Kitchen RPC: route_production_mode');

select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.pricing_change_requests'::regclass),'pricing_change_requests has forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.menu_stock_availability_quotes'::regclass),'menu_stock_availability_quotes has forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.production_batch_reservations'::regclass),'production_batch_reservations has forced RLS');

select ok(exists(select 1 from pg_constraint where conrelid='public.branches'::regclass and conname='branches_tenant_region_scope_fk'),'branch region FK is tenant-composite');
select ok(exists(select 1 from pg_constraint where conrelid='public.production_prep_plan_items'::regclass and contype='f'
 and pg_get_constraintdef(oid) ilike 'FOREIGN KEY (tenant_id, branch_id, plan_id)%'),'prep item FK binds tenant, branch and plan');
select ok(exists(select 1 from pg_constraint where conrelid='public.production_prep_plan_reservations'::regclass and contype='f'
 and pg_get_constraintdef(oid) ilike 'FOREIGN KEY (tenant_id, branch_id, plan_item_id)%'),'prep reservation FK binds tenant, branch and item');
select ok(exists(select 1 from pg_constraint where conrelid='public.production_batch_reservations'::regclass and contype='f'
 and pg_get_constraintdef(oid) ilike 'FOREIGN KEY (tenant_id, branch_id, output_id)%'),'batch reservation FK binds tenant, branch and output');

select ok(exists(select 1 from pg_indexes where schemaname='public' and tablename='production_prep_plans'
 and indexdef ilike '%UNIQUE% (tenant_id, branch_id, idempotency_key)%'),'prep plan idempotency is branch-scoped');
select ok(exists(select 1 from pg_indexes where schemaname='public' and tablename='production_jobs'
 and indexdef ilike '%UNIQUE% (tenant_id, branch_id, idempotency_key)%'),'production job idempotency is branch-scoped');

select ok(pg_get_functiondef(to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)')) ilike '%status%planned%','prep plan response uses planned state');
select ok(pg_get_functiondef(to_regprocedure('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)')) ilike '%reservationId%','batch production route returns reservationId');
select ok(pg_get_functiondef(to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)')) ilike '%left join%' and
 pg_get_functiondef(to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)')) ilike '%sm.id is null%','production reconciliation detects missing stock movement');
select ok(pg_get_functiondef(to_regprocedure('public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text)')) ilike '%KDS_PRODUCT_NOT_IN_TENANT_CATALOG%','KDS dispatch requires active tenant catalog mapping');

select ok(has_function_privilege('service_role',to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])'),'EXECUTE'),'service_role can execute publish_product_catalog');
select ok(has_function_privilege('service_role',to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'service_role can execute map_tenant_inventory_item');
select ok(has_function_privilege('service_role',to_regprocedure('public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'service_role can execute map_tenant_recipe_scope');
select ok(has_function_privilege('service_role',to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)'),'EXECUTE'),'service_role can execute set_branch_product_availability');
select ok(has_function_privilege('service_role',to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)'),'EXECUTE'),'service_role can execute resolve_effective_product_price');
select ok(has_function_privilege('service_role',to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)'),'EXECUTE'),'service_role can execute request_product_price_change');
select ok(has_function_privilege('service_role',to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)'),'EXECUTE'),'service_role can execute save_recipe_bom');
select ok(has_function_privilege('service_role',to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)'),'EXECUTE'),'service_role can execute activate_recipe_version');
select ok(has_function_privilege('service_role',to_regprocedure('public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text)'),'EXECUTE'),'service_role can execute quote_menu_stock_availability');
select ok(has_function_privilege('service_role',to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)'),'EXECUTE'),'service_role can execute request_recipe_change');
select ok(has_function_privilege('service_role',to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)'),'EXECUTE'),'service_role can execute approve_and_rollout_recipe_change');
select ok(has_function_privilege('service_role',to_regprocedure('public.list_kitchen_station_board(uuid,uuid,uuid,uuid)'),'EXECUTE'),'service_role can execute list_kitchen_station_board');
select ok(has_function_privilege('service_role',to_regprocedure('public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text)'),'EXECUTE'),'service_role can execute dispatch_kitchen_ticket_atomic');
select ok(has_function_privilege('service_role',to_regprocedure('public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamp with time zone,integer)'),'EXECUTE'),'service_role can execute evaluate_kitchen_prep_sla_atomic');
select ok(has_function_privilege('service_role',to_regprocedure('public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text)'),'EXECUTE'),'service_role can execute transition_kitchen_ticket_scoped');
select ok(has_function_privilege('service_role',to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)'),'EXECUTE'),'service_role can execute calculate_recipe_yield_cost');
select ok(has_function_privilege('service_role',to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)'),'EXECUTE'),'service_role can execute create_production_prep_plan');
select ok(has_function_privilege('service_role',to_regprocedure('public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)'),'EXECUTE'),'service_role can execute complete_production_batch_scoped');
select ok(has_function_privilege('service_role',to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)'),'EXECUTE'),'service_role can execute reconcile_production_batch_ledger');
select ok(has_function_privilege('service_role',to_regprocedure('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)'),'EXECUTE'),'service_role can execute route_production_mode');
with rpc(oid) as (
 select unnest(array[
  to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])')::oid,
  to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)')::oid,
  to_regprocedure('public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)')::oid,
  to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)')::oid,
  to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)')::oid,
  to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)')::oid,
  to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)')::oid,
  to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)')::oid,
  to_regprocedure('public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text)')::oid,
  to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)')::oid,
  to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)')::oid,
  to_regprocedure('public.list_kitchen_station_board(uuid,uuid,uuid,uuid)')::oid,
  to_regprocedure('public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text)')::oid,
  to_regprocedure('public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamp with time zone,integer)')::oid,
  to_regprocedure('public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text)')::oid,
  to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')::oid,
  to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)')::oid,
  to_regprocedure('public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)')::oid,
  to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)')::oid,
  to_regprocedure('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)')::oid
 ]::oid[])
)
select ok(not exists(select 1 from rpc where has_function_privilege('anon',oid,'EXECUTE')),'anon cannot execute any adapter RPC');
with rpc(oid) as (
 select unnest(array[
  to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])')::oid,
  to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)')::oid,
  to_regprocedure('public.map_tenant_recipe_scope(uuid,uuid,uuid,uuid,uuid,text)')::oid,
  to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)')::oid,
  to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)')::oid,
  to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)')::oid,
  to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)')::oid,
  to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)')::oid,
  to_regprocedure('public.quote_menu_stock_availability(uuid,uuid,uuid,date,jsonb,text)')::oid,
  to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)')::oid,
  to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)')::oid,
  to_regprocedure('public.list_kitchen_station_board(uuid,uuid,uuid,uuid)')::oid,
  to_regprocedure('public.dispatch_kitchen_ticket_atomic(uuid,uuid,uuid,text,uuid,text)')::oid,
  to_regprocedure('public.evaluate_kitchen_prep_sla_atomic(uuid,uuid,uuid,timestamp with time zone,integer)')::oid,
  to_regprocedure('public.transition_kitchen_ticket_scoped(uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text)')::oid,
  to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')::oid,
  to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)')::oid,
  to_regprocedure('public.complete_production_batch_scoped(uuid,uuid,uuid,numeric,numeric,jsonb,uuid)')::oid,
  to_regprocedure('public.reconcile_production_batch_ledger(uuid,uuid,uuid)')::oid,
  to_regprocedure('public.route_production_mode(uuid,uuid,uuid,uuid,numeric,uuid,text)')::oid
 ]::oid[])
)
select ok(not exists(select 1 from rpc where has_function_privilege('authenticated',oid,'EXECUTE')),'authenticated cannot execute any adapter RPC');

select ok(not has_function_privilege('anon',to_regprocedure('public.record_production_batch_output()'),'EXECUTE'),'anon cannot execute production output trigger function');
select ok(pg_get_functiondef(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')) ilike '%p_effective_date%' and
 pg_get_functiondef(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')) ilike '%effective_from<=p_effective_date%',
 'recipe costing resolves BOM, UOM and cost using the supplied effective date');
select ok(pg_get_functiondef(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')) ilike '%bv.effective_from<=p_effective_date%',
 'active root BOM version must be effective on the requested date');
select ok(pg_get_functiondef(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')) ilike '%RECIPE_BOM_DEPTH_LIMIT_EXCEEDED%',
 'recipe costing rejects BOM deeper than supported limit');
select ok(pg_get_functiondef(to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)')) ilike '%RECIPE_BOM_DEPTH_LIMIT_EXCEEDED%',
 'prep planning rejects BOM deeper than supported limit');
select ok(pg_get_functiondef(to_regprocedure('public.calculate_recipe_yield_cost(uuid,uuid,uuid,uuid,integer,numeric,numeric,date)')) ilike '%RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE%',
 'recipe costing rejects child recipes without an effective BOM version');
select ok(pg_get_functiondef(to_regprocedure('public.create_production_prep_plan(uuid,uuid,uuid,date,uuid,text,jsonb,text)')) ilike '%RECIPE_BOM_CHILD_VERSION_NOT_EFFECTIVE%',
 'prep planning rejects child recipes without an effective BOM version');
select ok(pg_get_functiondef(to_regprocedure('public.record_production_batch_output()')) ilike '%tenant_recipe_scopes%',
 'production output requires tenant-scoped recipe membership');


select ok(not exists(
 select 1 from pg_policies
 where schemaname='public' and tablename='products' and cmd in ('SELECT','ALL')
  and roles && array['public','anon','authenticated']::name[]
),'legacy global products have no direct public/anon/authenticated read policy');
select ok(not has_table_privilege('anon','public.products','SELECT'),'anon cannot read global products directly');
select ok(not (has_table_privilege('anon','public.products','INSERT') or has_table_privilege('anon','public.products','UPDATE') or has_table_privilege('anon','public.products','DELETE')),'anon cannot mutate global products directly');
select ok(not has_table_privilege('authenticated','public.products','SELECT'),'authenticated cannot read global products directly');
select ok(not (has_table_privilege('authenticated','public.products','INSERT') or has_table_privilege('authenticated','public.products','UPDATE') or has_table_privilege('authenticated','public.products','DELETE')),'authenticated cannot mutate global products directly');
select ok(not exists(
 select 1 from information_schema.column_privileges
 where table_schema='public' and table_name='products' and grantee in ('PUBLIC','anon','authenticated')
),'global products have no residual public column-level privileges');
select ok(has_table_privilege('service_role','public.products','SELECT'),'service_role retains backend product catalog access');

select * from finish();
rollback;
