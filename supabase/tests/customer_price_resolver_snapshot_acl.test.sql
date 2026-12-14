-- Owner pricing resolver ACL, precedence and immutable checkout snapshot contracts.
begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

select ok(
  has_function_privilege('service_role','public.dlice_resolve_customer_product_price(uuid,text,uuid,uuid,integer,timestamp with time zone)','EXECUTE')
  and not has_function_privilege('authenticated','public.dlice_resolve_customer_product_price(uuid,text,uuid,uuid,integer,timestamp with time zone)','EXECUTE'),
  'customer price resolver is service-role only'
);
select ok(
  has_function_privilege('service_role','public.dlice_set_customer_price_tier(uuid,uuid,text,text,uuid,uuid,uuid,integer,integer,bigint,timestamp with time zone,timestamp with time zone,text,text)','EXECUTE')
  and not has_function_privilege('authenticated','public.dlice_set_customer_price_tier(uuid,uuid,text,text,uuid,uuid,uuid,integer,integer,bigint,timestamp with time zone,timestamp with time zone,text,text)','EXECUTE'),
  'Owner policy mutation RPC is service-role only'
);
select ok(
  has_function_privilege('service_role','public.dlice_list_customer_price_policies(uuid,uuid,text)','EXECUTE')
  and not has_function_privilege('authenticated','public.dlice_list_customer_price_policies(uuid,uuid,text)','EXECUTE'),
  'Owner policy listing RPC is service-role only'
);
select ok(
  (select prosecdef and proconfig @> array['search_path=""'] from pg_proc
   where oid='public.dlice_resolve_customer_product_price(uuid,text,uuid,uuid,integer,timestamp with time zone)'::regprocedure),
  'price resolver is SECURITY DEFINER with empty search path'
);
select ok(
  (select prosecdef and proconfig @> array['search_path=""'] from pg_proc
   where oid='public.dlice_set_customer_price_tier(uuid,uuid,text,text,uuid,uuid,uuid,integer,integer,bigint,timestamp with time zone,timestamp with time zone,text,text)'::regprocedure),
  'Owner policy mutation is SECURITY DEFINER with empty search path'
);
select ok(
  (select prosecdef and proconfig @> array['search_path=""'] from pg_proc
   where oid='public.dlice_list_customer_price_policies(uuid,uuid,text)'::regprocedure),
  'Owner policy listing is SECURITY DEFINER with empty search path'
);
select ok(
  (select prosrc like '%mapping_status%approved%' and prosrc like '%effective_from%'
    and prosrc like '%effective_to%' from pg_proc
   where oid='public.dlice_resolve_customer_product_price(uuid,text,uuid,uuid,integer,timestamp with time zone)'::regprocedure),
  'resolver requires approved tenant catalog mapping and effective policy window'
);
select ok(
  (select prosrc like '%WHEN policy.scope=''branch''%' and prosrc like '%WHEN policy.scope=''regional''%'
    and prosrc like '%WHEN policy.scope=''central''%' from pg_proc
   where oid='public.dlice_resolve_customer_product_price(uuid,text,uuid,uuid,integer,timestamp with time zone)'::regprocedure),
  'resolver precedence is branch then regional then central'
);
select ok(
  exists(select 1 from pg_trigger t
    where t.tgrelid='public.order_items'::regclass
      and t.tgname='order_items_price_snapshot_immutable' and not t.tgisinternal
      and pg_get_triggerdef(t.oid) ilike '%BEFORE DELETE OR UPDATE%'),
  'order item price snapshot is guarded before update and delete'
);
select ok(
  (select prosrc like '%order_item_price_snapshot_backfill_forbidden%'
      and prosrc like '%order_item_price_snapshot_immutable%'
      and prosrc like '%OLD.price_snapshot IS NOT NULL%'
    from pg_proc where oid='public.dlice_reject_order_item_price_snapshot_mutation()'::regprocedure),
  'snapshot backfill and post-checkout mutation are rejected'
);

select * from finish();
rollback;
