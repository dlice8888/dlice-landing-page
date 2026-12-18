BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(20);

SELECT ok(
  (SELECT count(*) = 7 FROM information_schema.columns
   WHERE table_schema='public' AND table_name='pos_sale_items'
     AND column_name IN ('price_policy_id','price_policy_version','price_customer_type',
       'price_scope','price_effective_from','price_resolved_at','price_snapshot')),
  'POS sale items persist all seven Owner price snapshot fields'
);
SELECT has_check(
  'public','pos_sale_items','pos_sale_items_price_snapshot_complete',
  'new POS items require a complete policy snapshot while historical rows may remain null'
);
SELECT has_trigger(
  'public','pos_sale_items','pos_sale_items_price_snapshot_immutable',
  'POS price policy snapshots have an immutable update/delete guard'
);
SELECT ok(
  NOT has_function_privilege('anon','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE')
  AND NOT has_function_privilege('service_role','public.reject_pos_sale_price_snapshot_mutation()','EXECUTE'),
  'price snapshot trigger function is not directly executable by application roles'
);
SELECT ok(
  NOT (SELECT prosecdef FROM pg_proc
       WHERE oid='public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure),
  'core POS sale pricing function remains SECURITY INVOKER'
);
SELECT ok(
  position('dlice_resolve_customer_product_price' IN
    pg_get_functiondef('public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure)) > 0,
  'core POS sale resolves the effective Owner price policy in the database'
);
SELECT ok(
  position('unit_price_idr' IN
    pg_get_functiondef('public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure)) = 0,
  'core POS sale has no legacy products.unit_price_idr fallback'
);
SELECT ok(
  position('price_snapshot' IN
    pg_get_functiondef('public.erp_get_pos_receipt(uuid,uuid,uuid)'::regprocedure)) > 0,
  'immutable POS receipt includes the sale-time price policy snapshot'
);
SELECT ok(
  has_function_privilege('service_role','public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)','EXECUTE'),
  'core POS sale function remains service-role-only'
);

INSERT INTO public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
VALUES ('b2000000-0000-4000-8000-000000000001','pos-price-snapshot-test','POS Price Snapshot Test','active','starter','{}','standard');

INSERT INTO public.auth_users(id) VALUES ('b2000000-0000-4000-8000-000000000010');
