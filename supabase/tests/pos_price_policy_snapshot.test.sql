BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(30);

SELECT ok(
  (SELECT count(*) = 7 FROM information_schema.columns
   WHERE table_schema='public' AND table_name='pos_sale_items'
     AND column_name IN ('price_policy_id','price_policy_version','price_customer_type',
       'price_scope','price_effective_from','price_resolved_at','price_snapshot')),
  'POS sale items persist all seven Owner price snapshot fields'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
    WHERE conrelid='public.pos_sale_items'::regclass
      AND conname='pos_sale_items_price_snapshot_complete'),
  'new POS items require a complete policy snapshot while historical rows may remain null'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
    WHERE conrelid='public.pos_sale_items'::regclass
      AND conname='pos_sale_items_price_policy_id_fkey'
      AND pg_get_constraintdef(oid) LIKE 'FOREIGN KEY (price_policy_id)%customer_price_policies(id)%ON DELETE RESTRICT'),
  'POS price policy snapshots reference an existing Owner policy and cannot orphan it'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.pos_sale_items'::regclass
      AND tgname='pos_sale_items_price_snapshot_immutable'
      AND NOT tgisinternal),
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
  position('v_product.unit_price_idr' IN
    pg_get_functiondef('public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure)) = 0
  AND position('p.unit_price_idr' IN
    pg_get_functiondef('public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid)'::regprocedure)) = 0,
  'core POS sale has no legacy product unit-price fallback'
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

INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  'b2000000-0000-4000-8000-000000000010','authenticated','authenticated',
  'pos-price-snapshot-owner@invalid.example','',now(),
  '{"platform_owner":true}'::jsonb,'{}'::jsonb,now(),now()
);

INSERT INTO public.admin_profiles(user_id,username,role,display_name,is_active,permissions)
VALUES ('b2000000-0000-4000-8000-000000000010','pos-price-snapshot-owner','owner',
  'POS Price Snapshot Test Owner',true,'["*"]'::jsonb);

INSERT INTO public.tenant_memberships(tenant_id,user_id,role,permissions,status)
VALUES ('b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000010','tenant_owner','["*"]'::jsonb,'active');

INSERT INTO public.branches(id,tenant_id,code,name,status,timezone)
VALUES ('b2000000-0000-4000-8000-000000000101',
  'b2000000-0000-4000-8000-000000000001','POS-PRICE-TEST','POS Price Snapshot Test Branch','active','Asia/Jakarta');

INSERT INTO public.products(id,slug,name,description,unit_price_idr,is_active,category,display_order,stock_tracking_enabled)
VALUES ('b2000000-0000-4000-8000-000000000201','pos-policy-price-test',
  'POS Policy Price Test Product','Disposable test product with deliberately stale legacy price.',
  99000,true,'other',99999,false);

INSERT INTO public.tenant_product_catalog(
  tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
  mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at
) VALUES (
  'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000201',
  1,true,'approved','owner_approved_explicit','pgTAP owner-approved disposable mapping',
  'b2000000-0000-4000-8000-000000000010','b2000000-0000-4000-8000-000000000010',now(),
  'b2000000-0000-4000-8000-000000000010',now()
);

INSERT INTO public.customer_price_policies(
  id,seller_tenant_id,customer_type,scope,branch_id,region_id,product_id,
  min_quantity,max_quantity,unit_price_idr,effective_from,effective_to,version,
  idempotency_key,payload_sha256,created_by
) VALUES (
  'b2000000-0000-4000-8000-000000000301',
  'b2000000-0000-4000-8000-000000000001','standard','central',NULL,NULL,
  'b2000000-0000-4000-8000-000000000201',1,NULL,1234,now()-interval '1 day',NULL,1,
  'pos-price-snapshot-policy-001',
  encode(extensions.digest('pos-price-snapshot-policy-001','sha256'),'hex'),
  'b2000000-0000-4000-8000-000000000010'
);

INSERT INTO public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status)
VALUES ('b2000000-0000-4000-8000-000000000401',
  'b2000000-0000-4000-8000-000000000101',
  'b2000000-0000-4000-8000-000000000010',0,0,'open');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

CREATE TEMP TABLE pos_price_test_result AS
SELECT public.pos_create_order_with_fulfillment_atomic(
  'b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000101',
  'b2000000-0000-4000-8000-000000000010',
  'b2000000-0000-4000-8000-000000000401',
  'pos-price-policy-snapshot-idem-001',
  '[{"slug":"pos-policy-price-test","quantity":2}]'::jsonb,
  'cash',0,'POS price policy snapshot test','Owner policy must override legacy price',
  NULL,'{"order_type":"takeaway"}'::jsonb
) AS response;

CREATE TEMP TABLE pos_price_test_ids AS
SELECT (response->>'sale_id')::uuid AS sale_id FROM pos_price_test_result;

SELECT is(
  (SELECT (response->>'total_idr')::bigint FROM pos_price_test_result),
  2468::bigint,
  'POS sale total uses the approved Owner policy price, not legacy product price 99000'
);
SELECT is(
  (SELECT payment_status FROM public.pos_sales WHERE id=(SELECT sale_id FROM pos_price_test_ids)),
  'paid',
  'cash POS sale becomes paid only after atomic tender finalization'
);
SELECT is(
  (SELECT count(*)::integer FROM public.pos_sale_tenders WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  1,
  'cash POS sale has exactly one finalized tender'
);
SELECT is(
  (SELECT count(*)::integer FROM public.pos_sale_receipts WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  1,
  'cash POS sale has one immutable receipt after tender finalization'
);
SELECT is(
  (SELECT unit_price_idr FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  1234,
  'POS sale item stores the resolved Owner unit price'
);
SELECT is(
  (SELECT price_policy_id FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  'b2000000-0000-4000-8000-000000000301'::uuid,
  'POS sale item stores the exact policy identity'
);
SELECT is(
  (SELECT price_policy_version FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  1,
  'POS sale item stores the policy version'
);
SELECT is(
  (SELECT price_snapshot->>'customerType' FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  'standard',
  'POS snapshot stores the resolved customer type'
);
SELECT is(
  (SELECT price_snapshot->>'scope' FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  'central',
  'POS snapshot stores the resolved policy scope'
);
SELECT is(
  (SELECT (price_snapshot->>'lineTotalIdr')::bigint FROM public.pos_sale_items
   WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)),
  2468::bigint,
  'POS snapshot stores the resolved line total'
);

CREATE TEMP TABLE pos_midtrans_result AS
SELECT public.pos_create_order_with_fulfillment_atomic(
  'b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000101',
  'b2000000-0000-4000-8000-000000000010',
  'b2000000-0000-4000-8000-000000000401',
  'pos-price-policy-midtrans-001',
  '[{"slug":"pos-policy-price-test","quantity":1}]'::jsonb,
  'midtrans',0,'POS Midtrans pending test','Must remain pending until verified webhook',
  NULL,'{"order_type":"takeaway"}'::jsonb
) AS response;
CREATE TEMP TABLE pos_midtrans_ids AS
SELECT (response->>'sale_id')::uuid AS sale_id FROM pos_midtrans_result;

SELECT is(
  (SELECT payment_status FROM public.pos_sales WHERE id=(SELECT sale_id FROM pos_midtrans_ids)),
  'pending',
  'Midtrans POS sale remains pending until a verified provider event'
);
SELECT is(
  (SELECT count(*)::integer FROM public.pos_sale_tenders WHERE sale_id=(SELECT sale_id FROM pos_midtrans_ids)),
  0,
  'Midtrans pending sale has no tender before provider verification'
);
CREATE TEMP TABLE pos_midtrans_intent AS
SELECT public.pos_create_payment_intent_atomic(
  'b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000101',
  'b2000000-0000-4000-8000-000000000010',
  (SELECT sale_id FROM pos_midtrans_ids),
  'pos-price-policy-midtrans-intent-001',
  'midtrans','midtrans'
) AS response;
SELECT ok(
  (SELECT response->>'intentId' IS NOT NULL FROM pos_midtrans_intent)
  AND (SELECT payment_status='pending' FROM public.pos_sales WHERE id=(SELECT sale_id FROM pos_midtrans_ids)),
  'Midtrans payment intent is created while sale remains pending'
);

CREATE TEMP TABLE pos_price_receipt AS
SELECT public.erp_get_pos_receipt(
  'b2000000-0000-4000-8000-000000000101',
  (SELECT sale_id FROM pos_price_test_ids),
  'b2000000-0000-4000-8000-000000000010'
) AS response;

SELECT is(
  (SELECT (response->'snapshot'->'items'->0->'price_snapshot'->>'unitPriceIdr')::bigint
   FROM pos_price_receipt),
  1234::bigint,
  'immutable POS receipt contains the same policy-resolved unit price'
);
SELECT is(
  (SELECT (response->'snapshot'->'items'->0->'price_snapshot'->>'policyVersion')::integer
   FROM pos_price_receipt),
  1,
  'immutable POS receipt contains the policy version'
);

SELECT is(
  (SELECT (response->>'idempotent_replay')::boolean
   FROM (SELECT public.pos_create_order_with_fulfillment_atomic(
     'b2000000-0000-4000-8000-000000000001',
     'b2000000-0000-4000-8000-000000000101',
     'b2000000-0000-4000-8000-000000000010',
     'b2000000-0000-4000-8000-000000000401',
     'pos-price-policy-snapshot-idem-001',
     '[{"slug":"pos-policy-price-test","quantity":2}]'::jsonb,
     'cash',0,'POS price policy snapshot test','Owner policy must override legacy price',
     NULL,'{"order_type":"takeaway"}'::jsonb
   ) AS response) replay),
  true,
  'identical POS retry returns the original sale and snapshot'
);

INSERT INTO public.products(id,slug,name,description,unit_price_idr,is_active,category,display_order,stock_tracking_enabled)
VALUES ('b2000000-0000-4000-8000-000000000202','pos-policy-missing-price-test',
  'POS Missing Policy Test Product','Disposable product without a price policy.',
  77777,true,'other',100000,false);

INSERT INTO public.tenant_product_catalog(
  tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
  mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at
) VALUES (
  'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000202',
  1,true,'approved','owner_approved_explicit','pgTAP owner-approved no-price mapping',
  'b2000000-0000-4000-8000-000000000010','b2000000-0000-4000-8000-000000000010',now(),
  'b2000000-0000-4000-8000-000000000010',now()
);

SELECT throws_ok(
  $$SELECT public.pos_create_order_with_fulfillment_atomic(
    'b2000000-0000-4000-8000-000000000001',
    'b2000000-0000-4000-8000-000000000101',
    'b2000000-0000-4000-8000-000000000010',
    'b2000000-0000-4000-8000-000000000401',
    'pos-price-policy-missing-001',
    '[{"slug":"pos-policy-missing-price-test","quantity":1}]'::jsonb,
    'cash',0,'No policy test','Must fail closed without an Owner policy',
    NULL,'{"order_type":"takeaway"}'::jsonb
  )$$,
  'P0002','CUSTOMER_PRICE_POLICY_NOT_FOUND',
  'POS rejects a published product with no effective Owner price policy'
);
SELECT is(
  (SELECT count(*)::integer FROM public.pos_sales WHERE customer_reference='No policy test'),
  0,
  'failed no-policy POS request persists no sale'
);

SELECT throws_ok(
  $$UPDATE public.pos_sale_items
    SET price_snapshot=price_snapshot || '{"tampered":true}'::jsonb
    WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)$$,
  '55000','POS_PRICE_SNAPSHOT_IMMUTABLE',
  'POS policy snapshot UPDATE is rejected'
);
SELECT throws_ok(
  $$DELETE FROM public.pos_sale_items
    WHERE sale_id=(SELECT sale_id FROM pos_price_test_ids)$$,
  '55000','POS_PRICE_SNAPSHOT_IMMUTABLE',
  'POS policy snapshot DELETE is rejected'
);

SELECT * FROM finish();
ROLLBACK;
