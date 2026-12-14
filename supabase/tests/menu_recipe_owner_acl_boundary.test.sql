-- Menu/Recipe server-side authorization and confidential BOM boundary.
-- Catalog/pricing/recipe write RPCs are service-role only; authenticated users
-- must go through the authenticated dlice-orders Owner action adapter.
begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.tenant_product_catalog'::regclass),
  'tenant product catalog enforces forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.branch_product_availability'::regclass),
  'branch product availability enforces forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.customer_price_policies'::regclass),
  'customer price policies enforce forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.pricing_change_requests'::regclass),
  'pricing change requests enforce forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.recipe_bom_versions'::regclass),
  'recipe BOM versions enforce forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.recipe_bom_lines'::regclass),
  'recipe BOM lines enforce forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.recipe_change_requests'::regclass),
  'recipe change requests enforce forced RLS');

select ok((select relrowsecurity from pg_class where oid='public.recipes'::regclass),
  'recipes enable RLS');
select ok(exists(select 1 from pg_policies where schemaname='public' and tablename='recipes'
  and policyname='deny_direct_client_access' and roles @> array['anon','authenticated']::name[] and cmd='ALL' and qual='false'),
  'recipes deny direct anon/authenticated access');

select ok(not has_function_privilege('authenticated',to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])'),'EXECUTE'),
  'catalog publication RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)'),'EXECUTE'),
  'branch availability RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)'),'EXECUTE'),
  'effective price resolver RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)'),'EXECUTE'),
  'price change request RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)'),'EXECUTE'),
  'BOM save RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)'),'EXECUTE'),
  'recipe version activation RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)'),'EXECUTE'),
  'recipe change request RPC is service-role only');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)'),'EXECUTE')
  and has_function_privilege('service_role',to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)'),'EXECUTE'),
  'recipe approval and rollout RPC is service-role only');

select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.publish_product_catalog(uuid,uuid,integer,jsonb,jsonb,uuid[])')),
  'catalog publication RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.set_branch_product_availability(uuid,uuid,uuid,uuid,boolean,timestamp with time zone,timestamp with time zone,text,integer)')),
  'branch availability RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.resolve_effective_product_price(uuid,uuid,uuid,uuid,timestamp with time zone)')),
  'effective price resolver RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.request_product_price_change(uuid,uuid,text,uuid,uuid,uuid,bigint,date,text,text)')),
  'price change request RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.save_recipe_bom(uuid,uuid,uuid,uuid,integer,jsonb,integer)')),
  'BOM save RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.activate_recipe_version(uuid,uuid,uuid,uuid,integer,date,integer,uuid)')),
  'recipe version activation RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.request_recipe_change(uuid,uuid,uuid,uuid,jsonb,text,text)')),
  'recipe change request RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid=to_regprocedure('public.approve_and_rollout_recipe_change(uuid,uuid,uuid,text,text,integer)')),
  'recipe approval and rollout RPC is SECURITY INVOKER');

select * from finish();
rollback;
