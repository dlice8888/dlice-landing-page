BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(15);

-- Deterministic fixtures; the transaction is rolled back after assertions.
INSERT INTO public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
VALUES
 ('c6000000-0000-4000-8000-000000000001','qa-reseller-order-test','Reseller Order Test','trial','starter','{}','reseller')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
VALUES
 ('00000000-0000-4000-8000-000000000001','dlice-default','D''Lice Default','active','starter','{}','standard')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,email_confirmed_at,created_at,updated_at)
VALUES
 ('c6000000-0000-4000-8000-000000000010','authenticated','authenticated','reseller-order-owner@invalid.example','{}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000011','authenticated','authenticated','reseller-order-unassigned@invalid.example','{}','{}',now(),now(),now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.admin_profiles(user_id,role,display_name,is_active,permissions)
VALUES
 ('c6000000-0000-4000-8000-000000000010','branch_worker','Reseller Order QA Owner',true,'["orders"]'),
 ('c6000000-0000-4000-8000-000000000011','branch_worker','Reseller Order QA Unassigned',true,'["orders"]')
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.tenant_memberships(tenant_id,user_id,role,permissions,status)
VALUES
 ('c6000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000010','branch_manager','["orders"]','active'),
 ('c6000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000011','branch_manager','["orders"]','active')
ON CONFLICT (tenant_id,user_id) DO NOTHING;

INSERT INTO public.branches(id,tenant_id,code,name,status,timezone)
VALUES ('c6000000-0000-4000-8000-000000000101','c6000000-0000-4000-8000-000000000001',
 'RSO-QA-01','Reseller Order QA','active','Asia/Jakarta')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by,created_at,updated_at)
SELECT 'c6000000-0000-4000-8000-000000000101','c6000000-0000-4000-8000-000000000010',
       position.id,'active',current_date,'c6000000-0000-4000-8000-000000000010',now(),now()
FROM public.job_positions position
WHERE position.is_active IS TRUE
ORDER BY position.id
LIMIT 1
ON CONFLICT DO NOTHING;

INSERT INTO public.products(id,slug,name,description,unit_price_idr,is_active)
VALUES ('c6000000-0000-4000-8000-000000000201','reseller-order-qa-product','Reseller Order QA Product',
 'Disposable product fixture',1000,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,mapping_evidence_reference)
VALUES ('00000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000201',1,true,'approved','owner_approved_explicit','pgtap://reseller-sales-order-fixture')
ON CONFLICT (tenant_id,product_id) DO UPDATE
SET is_active=true,mapping_status='published';

INSERT INTO public.customer_price_policies(
 id,seller_tenant_id,customer_type,scope,product_id,min_quantity,max_quantity,unit_price_idr,
 effective_from,effective_to,version,idempotency_key,payload_sha256,created_by
)
VALUES (
 'c6000000-0000-4000-8000-000000000301','00000000-0000-4000-8000-000000000001',
 'reseller','central','c6000000-0000-4000-8000-000000000201',10,20,900,
 now()-interval '1 day',NULL,1,'rso-price-tier-qa-01',repeat('a',64),
 'c6000000-0000-4000-8000-000000000010'
)
ON CONFLICT (id) DO NOTHING;

SELECT ok(
  (SELECT bool_and(c.relrowsecurity AND c.relforcerowsecurity)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND c.relname IN (
     'reseller_sales_orders','reseller_sales_order_items','reseller_order_price_snapshots',
     'reseller_order_events','reseller_order_approvals','reseller_order_idempotency'
   )),
  'all reseller order tables enable and force RLS'
);

SELECT ok(
  NOT has_table_privilege('anon','public.reseller_sales_orders','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_sales_orders','SELECT')
  AND NOT has_table_privilege('anon','public.reseller_sales_order_items','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_sales_order_items','SELECT')
  AND NOT has_table_privilege('anon','public.reseller_order_price_snapshots','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_order_price_snapshots','SELECT')
  AND NOT has_table_privilege('anon','public.reseller_order_events','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_order_events','SELECT')
  AND NOT has_table_privilege('anon','public.reseller_order_approvals','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_order_approvals','SELECT')
  AND NOT has_table_privilege('anon','public.reseller_order_idempotency','SELECT')
  AND NOT has_table_privilege('authenticated','public.reseller_order_idempotency','SELECT')
  AND has_table_privilege('service_role','public.reseller_sales_orders','SELECT'),
  'all six reseller order tables deny direct client reads while trusted service role retains access'
);

SELECT ok(
  has_function_privilege('service_role','public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text)','EXECUTE')
  AND NOT has_function_privilege('anon','public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text)','EXECUTE'),
  'order creation RPC is executable only by service_role'
);

SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
   'c6000000-0000-4000-8000-000000000010',
   'c6000000-0000-4000-8000-000000000101',
   current_date+10,
   '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
   'rso-auth-role-deny-01'
 )$$,
 '42501','TRUSTED_RESELLER_EDGE_CALL_REQUIRED',
 'rejects a non-service-role JWT even when the actor UUID is supplied'
);

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
   'c6000000-0000-4000-8000-000000000011',
   'c6000000-0000-4000-8000-000000000101',
   current_date+10,
   '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
   'rso-branch-deny-01'
 )$$,
 '42501','RESELLER_BRANCH_SCOPE_DENIED',
 'rejects an active tenant member without assignment to the requested branch'
);

CREATE TEMP TABLE reseller_order_created AS
SELECT public.dlice_create_reseller_sales_order(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',
 current_date+10,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
 'rso-order-create-qa-01'
) AS result;

SELECT is((SELECT result->>'paymentStatus' FROM reseller_order_created),'unpaid',
 'new reseller order starts unpaid, independently of order status');

SELECT is(
 (SELECT oi.unit_price_idr FROM public.reseller_sales_order_items oi
  JOIN public.reseller_sales_orders o ON o.id=oi.order_id
  WHERE o.submitted_by='c6000000-0000-4000-8000-000000000010'
    AND o.reseller_tenant_id='c6000000-0000-4000-8000-000000000001'
  ORDER BY o.created_at DESC LIMIT 1),
 900::bigint,
 'server resolves the effective quantity tier instead of accepting client price'
);

SELECT is(
 (SELECT count(*)::integer FROM public.reseller_order_price_snapshots snapshot
  JOIN public.reseller_sales_orders o ON o.id=snapshot.order_id
  WHERE o.submitted_by='c6000000-0000-4000-8000-000000000010'
    AND o.reseller_tenant_id='c6000000-0000-4000-8000-000000000001'),
 1,
 'order creation persists an immutable price-policy snapshot'
);

SELECT is(
 (SELECT count(*)::integer FROM public.reseller_order_events event
  JOIN public.reseller_sales_orders o ON o.id=event.order_id
  WHERE o.submitted_by='c6000000-0000-4000-8000-000000000010'
    AND o.reseller_tenant_id='c6000000-0000-4000-8000-000000000001'
    AND event.event_type='order.submitted'),
 1,
 'order creation appends its initial audit timeline event'
);

SELECT ok(
 (SELECT (public.dlice_create_reseller_sales_order(
   'c6000000-0000-4000-8000-000000000010',
   'c6000000-0000-4000-8000-000000000101',
   current_date+10,
   '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
   'rso-order-create-qa-01'
 )->>'replayed')::boolean),
 'same idempotency key and payload replay the original order'
);

SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
   'c6000000-0000-4000-8000-000000000010',
   'c6000000-0000-4000-8000-000000000101',
   current_date+10,
   '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":13}]'::jsonb,
   'rso-order-create-qa-01'
 )$$,
 '23505','RESELLER_ORDER_IDEMPOTENCY_MISMATCH',
 'rejects reuse of an idempotency key with a different payload'
);

SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
   'c6000000-0000-4000-8000-000000000010',
   'c6000000-0000-4000-8000-000000000101',
   current_date+1,
   '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
   'rso-cutoff-deny-qa-01'
 )$$,
 'P0001','RESELLER_H2_CUTOFF_PASSED',
 'rejects a new order when local time has reached the H-2 cutoff'
);

SELECT ok(
 has_function_privilege('service_role','public.dlice_list_reseller_order_catalog(uuid,uuid)','EXECUTE')
 AND has_function_privilege('service_role','public.dlice_list_reseller_sales_orders(uuid,uuid,integer)','EXECUTE')
 AND NOT has_function_privilege('anon','public.dlice_list_reseller_order_catalog(uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_list_reseller_order_catalog(uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('anon','public.dlice_list_reseller_sales_orders(uuid,uuid,integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_list_reseller_sales_orders(uuid,uuid,integer)','EXECUTE'),
 'catalog and order-history RPCs are executable only by service_role'
);

SELECT throws_ok(
 $$UPDATE public.reseller_order_price_snapshots
   SET unit_price_idr=unit_price_idr+1
   WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_order_created)$$,
 '55000','RESELLER_ORDER_EVIDENCE_IMMUTABLE',
 'rejects mutation of the historical price snapshot'
);

SELECT throws_ok(
 $$UPDATE public.reseller_order_events
   SET metadata='{"tampered":true}'::jsonb
   WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_order_created)$$,
 '55000','RESELLER_ORDER_EVIDENCE_IMMUTABLE',
 'rejects mutation of the immutable order timeline'
);

SELECT * FROM finish();
ROLLBACK;
