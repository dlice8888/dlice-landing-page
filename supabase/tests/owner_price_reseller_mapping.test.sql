-- Exact-head acceptance for the two source-only Owner pricing and reseller catalog migrations.
begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

select has_column('public','pos_sale_items','price_policy_id','POS item stores resolved policy identity');
select has_column('public','pos_sale_items','price_policy_version','POS item stores immutable policy version');
select has_column('public','pos_sale_items','price_customer_type','POS item stores customer channel');
select has_column('public','pos_sale_items','price_scope','POS item stores policy scope');
select has_column('public','pos_sale_items','price_effective_from','POS item stores policy effective timestamp');
select has_column('public','pos_sale_items','price_resolved_at','POS item stores resolution timestamp');
select has_column('public','pos_sale_items','price_snapshot','POS item stores immutable JSON price snapshot');

select ok(
  exists(select 1 from pg_trigger where tgrelid='public.pos_sale_items'::regclass
    and tgname='pos_sale_items_price_snapshot_immutable' and not tgisinternal),
  'POS price snapshot mutation trigger is installed'
);
select ok(
  to_regprocedure('public.reject_pos_sale_price_snapshot_mutation()') is not null,
  'POS immutable snapshot trigger function exists'
);
select ok(
  has_function_privilege('service_role','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE'),
  'Owner reseller catalog mapping RPC is service-role callable'
);
select ok(
  not has_function_privilege('anon','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE')
  and not has_function_privilege('authenticated','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE'),
  'Owner reseller catalog mapping RPC is not client callable'
);
select ok(
  (select prosecdef and proconfig @> array['search_path=""'] from pg_proc
   where oid='public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)'::regprocedure),
  'Owner reseller catalog mapping RPC is SECURITY DEFINER with empty search path'
);
select ok(
  (select position('platform_owner' in prosrc)>0 and position('owner_approved_explicit' in prosrc)>0
   from pg_proc where oid='public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)'::regprocedure),
  'Owner mapping verifies Platform Owner and records explicit approval provenance'
);
select ok(
  (select position('dlice_resolve_customer_product_price' in pg_get_functiondef(
    'public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure))>0),
  'POS checkout resolves server-side Owner pricing policy'
);
select ok(
  not has_function_privilege('anon','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE')
  and not has_function_privilege('authenticated','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE')
  and not has_function_privilege('service_role','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE'),
  'POS trigger-only function has no direct EXECUTE grants'
);

select * from finish();
rollback;
