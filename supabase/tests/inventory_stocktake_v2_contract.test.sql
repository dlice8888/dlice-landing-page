-- Inventory v2 stocktake lifecycle contracts. No fixture data is created.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(13);

SELECT ok((SELECT count(*)=6 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='stock_counts'
  AND column_name IN ('tenant_id','warehouse_id','bin_id','stock_bucket','expected_ledger_at','approved_by')),
  'stock count header carries tenant/warehouse/bin/bucket snapshot and approval scope');
SELECT ok((SELECT count(*)=5 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='stock_count_items'
  AND column_name IN ('counted_unit','expected_quantity_base','counted_quantity_base','conversion_id','variance_quantity_base')),
  'stock count items retain source UOM, base quantities, conversion and variance');
SELECT ok(to_regprocedure('public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)') IS NOT NULL,
  'v2 stocktake creation RPC exists');
SELECT ok(to_regprocedure('public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)') IS NOT NULL,
  'v2 UOM-aware count entry RPC exists');
SELECT ok(to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)') IS NOT NULL,
  'v2 independent approval and ledger posting RPC exists');

SELECT ok(NOT has_function_privilege('anon',to_regprocedure('public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)'),'EXECUTE'),
  'stocktake creation is service-role only');
SELECT ok(NOT has_function_privilege('anon',to_regprocedure('public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)'),'EXECUTE'),
  'stocktake count entry is service-role only');
SELECT ok(NOT has_function_privilege('anon',to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)'),'EXECUTE'),
  'stocktake approval and posting are service-role only');

SELECT is((SELECT proconfig FROM pg_proc WHERE oid=to_regprocedure('public.inventory_create_stock_count_v2(text,uuid,uuid,uuid,uuid,text,jsonb,uuid,text,text)'))::text,
  '{"search_path=\"\""}','stocktake creation uses empty search_path');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid=to_regprocedure('public.inventory_update_stock_count_item_v2(uuid,uuid,numeric,text,uuid)'))::text,
  '{"search_path=\"\""}','stocktake count entry uses empty search_path');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid=to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)'))::text,
  '{"search_path=\"\""}','stocktake posting uses empty search_path');

SELECT ok((SELECT prosrc LIKE '%INVENTORY_STOCK_COUNT_APPROVAL_SOD_DENIED%'
  FROM pg_proc WHERE oid=to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)')),
  'stocktake posting enforces independent approver SoD');
SELECT ok((SELECT prosrc LIKE '%INVENTORY_STOCK_COUNT_STALE_SNAPSHOT_RECOUNT_REQUIRED%'
  FROM pg_proc WHERE oid=to_regprocedure('public.inventory_post_stock_count_v2(uuid,uuid)')),
  'stocktake posting rejects stale ledger snapshots');

SELECT * FROM finish();
ROLLBACK;
