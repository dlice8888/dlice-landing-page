BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(14);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)'::regprocedure),
  'Owner reseller-catalog mapping RPC exists'
);
SELECT ok(
  (SELECT prosecdef AND proconfig @> ARRAY['search_path=""'] FROM pg_proc
   WHERE oid='public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)'::regprocedure),
  'reseller-catalog mapping RPC is SECURITY DEFINER with empty search_path'
);
SELECT ok(
  has_function_privilege('service_role','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE')
  AND NOT has_function_privilege('anon','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb)','EXECUTE'),
  'reseller-catalog mapping RPC is service-role-only'
);

CREATE TEMP TABLE reseller_catalog_seller_tenant AS
SELECT id FROM public.tenants
WHERE slug='dlice-default' AND account_type='standard' AND status IN ('active','trial');
SELECT is((SELECT count(*)::integer FROM reseller_catalog_seller_tenant),1,
 'canonical D’Lice seller tenant exists exactly once in the disposable replay fixture');

INSERT INTO public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
VALUES ('b3000000-0000-4000-8000-000000000002','reseller-catalog-test','Reseller Catalog Test','active','starter','{}','reseller');

INSERT INTO auth.users(
 id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES
 ('b3000000-0000-4000-8000-000000000010','authenticated','authenticated','reseller-catalog-owner@invalid.example','',now(),
  '{"platform_owner":true}'::jsonb,'{}'::jsonb,now(),now()),
 ('b3000000-0000-4000-8000-000000000011','authenticated','authenticated','reseller-catalog-user@invalid.example','',now(),
  '{}'::jsonb,'{}'::jsonb,now(),now());

INSERT INTO public.admin_profiles(user_id,username,role,display_name,is_active,permissions)
VALUES ('b3000000-0000-4000-8000-000000000010','reseller-catalog-owner','owner','Reseller Catalog Owner',true,'[]'::jsonb);

INSERT INTO public.tenant_memberships(tenant_id,user_id,role,permissions,status)
VALUES ('b3000000-0000-4000-8000-000000000002','b3000000-0000-4000-8000-000000000011',
  'tenant_owner','["catalog"]'::jsonb,'active');

INSERT INTO public.branches(id,tenant_id,code,name,status,timezone)
VALUES ('b3000000-0000-4000-8000-000000000101','b3000000-0000-4000-8000-000000000002',
  'RES-CATALOG-01','Reseller Catalog Test Branch','active','Asia/Jakarta');

INSERT INTO public.products(id,slug,name,description,unit_price_idr,is_active,category,display_order,stock_tracking_enabled)
VALUES
 ('b3000000-0000-4000-8000-000000000201','reseller-catalog-test-product','Reseller Catalog Test Product','Disposable non-QA product.',99000,true,'other',99001,false),
 ('b3000000-0000-4000-8000-000000000202','qa-reseller-catalog-test-product','[TEST ONLY] QA Reseller Catalog Product','Must never be mapped to a reseller catalog.',99000,true,'other',99002,false);

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

CREATE TEMP TABLE reseller_catalog_map_result AS
SELECT public.dlice_map_reseller_order_catalog_atomic(
 'b3000000-0000-4000-8000-000000000010',
 (SELECT id FROM reseller_catalog_seller_tenant),
 '[{"product_id":"b3000000-0000-4000-8000-000000000201","evidence_reference":"OWNER-APPROVAL-RESELLER-CATALOG-001"}]'::jsonb
) AS response;

SELECT is((SELECT (response->>'mapped_count')::integer FROM reseller_catalog_map_result),1,
 'Owner can map one active non-QA product into the reseller catalog');

SELECT ok(
 EXISTS (SELECT 1 FROM public.tenant_product_catalog
  WHERE tenant_id=(SELECT id FROM reseller_catalog_seller_tenant)
    AND product_id='b3000000-0000-4000-8000-000000000201'
    AND is_active AND mapping_status='approved'
    AND mapping_source='owner_approved_explicit'),
 'Owner mapping is active, approved and explicitly sourced'
);
SELECT ok(
 (SELECT published_at IS NULL AND published_by IS NULL FROM public.tenant_product_catalog
  WHERE tenant_id=(SELECT id FROM reseller_catalog_seller_tenant)
    AND product_id='b3000000-0000-4000-8000-000000000201'),
 'reseller mapping does not publish the product to public branches'
);
SELECT is(
 (SELECT count(*)::integer FROM public.branch_product_capacity
  WHERE product_id='b3000000-0000-4000-8000-000000000201'),
 0,
 'reseller mapping creates no public branch capacity'
);
SELECT is(
 (SELECT count(*)::integer FROM public.admin_audit_logs
  WHERE actor_user_id='b3000000-0000-4000-8000-000000000010'
    AND action='reseller.catalog.product.mapped'
    AND entity_id=(SELECT id::text FROM reseller_catalog_seller_tenant)||':b3000000-0000-4000-8000-000000000201'),
 1,
 'reseller catalog mapping creates an Owner audit event'
);

SELECT is(
 (SELECT (public.dlice_map_reseller_order_catalog_atomic(
   'b3000000-0000-4000-8000-000000000010',
   (SELECT id FROM reseller_catalog_seller_tenant),
   '[{"product_id":"b3000000-0000-4000-8000-000000000201","evidence_reference":"OWNER-APPROVAL-RESELLER-CATALOG-001"}]'::jsonb
 )->'mappings'->0->>'catalog_version')::integer),
 1,
 'repeating the same Owner mapping does not advance the catalog version'
);

INSERT INTO public.customer_price_policies(
 id,seller_tenant_id,customer_type,scope,branch_id,region_id,product_id,
 min_quantity,max_quantity,unit_price_idr,effective_from,effective_to,version,
 idempotency_key,payload_sha256,created_by
) VALUES (
 'b3000000-0000-4000-8000-000000000301',
 (SELECT id FROM reseller_catalog_seller_tenant),'reseller','central',NULL,NULL,
 'b3000000-0000-4000-8000-000000000201',10,NULL,8000,now()-interval '1 day',NULL,1,
 'reseller-catalog-tier-001',
 encode(extensions.digest('reseller-catalog-tier-001','sha256'),'hex'),
 'b3000000-0000-4000-8000-000000000010'
);

CREATE TEMP TABLE reseller_catalog_list AS
SELECT public.dlice_list_reseller_order_catalog(
 'b3000000-0000-4000-8000-000000000011',
 'b3000000-0000-4000-8000-000000000101'
) AS response;

SELECT is(
 (SELECT jsonb_array_length(response->'catalog') FROM reseller_catalog_list),
 1,
 'mapped and priced product appears in the authenticated reseller catalog'
);
SELECT is(
 (SELECT (response->'catalog'->0->'tiers'->0->>'unit_price_idr')::bigint FROM reseller_catalog_list),
 8000::bigint,
 'reseller catalog exposes only the Owner-approved quantity tier'
);

SELECT throws_ok(
 $$SELECT public.dlice_map_reseller_order_catalog_atomic(
   'b3000000-0000-4000-8000-000000000010',
   (SELECT id FROM reseller_catalog_seller_tenant),
   '[{"product_id":"b3000000-0000-4000-8000-000000000202","evidence_reference":"OWNER-APPROVAL-QA-001"}]'::jsonb
 )$$,
 '42501','RESELLER_CATALOG_PRODUCT_NOT_ELIGIBLE',
 'QA-only products cannot be mapped into the reseller catalog'
);

SELECT throws_ok(
 $$SELECT public.dlice_map_reseller_order_catalog_atomic(
   'b3000000-0000-4000-8000-000000000011',
   (SELECT id FROM reseller_catalog_seller_tenant),
   '[{"product_id":"b3000000-0000-4000-8000-000000000201","evidence_reference":"NOT-OWNER-001"}]'::jsonb
 )$$,
 '42501','RESELLER_CATALOG_PLATFORM_OWNER_REQUIRED',
 'non-Owner identity cannot map products into the reseller catalog'
);

SELECT * FROM finish();
ROLLBACK;
