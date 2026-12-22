BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(57);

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
 ('c6000000-0000-4000-8000-000000000010','authenticated','authenticated','reseller-order-owner@invalid.example','{"platform_owner":true}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000011','authenticated','authenticated','reseller-order-unassigned@invalid.example','{}','{}',now(),now(),now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.admin_profiles(user_id,role,display_name,is_active,permissions)
VALUES
 ('c6000000-0000-4000-8000-000000000010','owner','Reseller Order QA Owner',true,'["orders"]'),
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

INSERT INTO public.products(id,slug,name,description,unit_price_idr,is_active)
VALUES
 ('c6000000-0000-4000-8000-000000000202','reseller-order-qa-future-product','Reseller Order QA Future Product','Future tier fixture',1000,true),
 ('c6000000-0000-4000-8000-000000000203','reseller-order-qa-expired-product','Reseller Order QA Expired Product','Expired tier fixture',1000,true),
 ('c6000000-0000-4000-8000-000000000204','reseller-order-qa-no-tier-product','Reseller Order QA No Tier Product','Missing tier fixture',1000,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,mapping_evidence_reference)
VALUES ('00000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000201',1,true,'approved','owner_approved_explicit','pgtap://reseller-sales-order-fixture')
ON CONFLICT (tenant_id,product_id) DO UPDATE
SET is_active=true,mapping_status='approved';

INSERT INTO public.tenant_product_catalog(tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,mapping_evidence_reference)
VALUES
 ('00000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000202',1,true,'approved','owner_approved_explicit','pgtap://reseller-future-tier'),
 ('00000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000203',1,true,'approved','owner_approved_explicit','pgtap://reseller-expired-tier'),
 ('00000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000204',1,true,'approved','owner_approved_explicit','pgtap://reseller-no-tier')
ON CONFLICT (tenant_id,product_id) DO UPDATE
SET is_active=true,mapping_status='approved';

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

-- Quantity tiers are intentionally per SKU: 1-9, 10-20, and 21+.
-- Future and expired tiers must not be selected at the database's current timestamp.
INSERT INTO public.customer_price_policies(
 id,seller_tenant_id,customer_type,scope,product_id,min_quantity,max_quantity,unit_price_idr,
 effective_from,effective_to,version,idempotency_key,payload_sha256,created_by
)
VALUES
 ('c6000000-0000-4000-8000-000000000302','00000000-0000-4000-8000-000000000001',
  'reseller','central','c6000000-0000-4000-8000-000000000201',1,9,950,
  now()-interval '1 day',NULL,1,'rso-price-tier-qa-02',repeat('b',64),
  'c6000000-0000-4000-8000-000000000010'),
 ('c6000000-0000-4000-8000-000000000303','00000000-0000-4000-8000-000000000001',
  'reseller','central','c6000000-0000-4000-8000-000000000201',21,NULL,850,
  now()-interval '1 day',NULL,1,'rso-price-tier-qa-03',repeat('c',64),
  'c6000000-0000-4000-8000-000000000010'),
 ('c6000000-0000-4000-8000-000000000304','00000000-0000-4000-8000-000000000001',
  'reseller','central','c6000000-0000-4000-8000-000000000202',30,39,800,
  now()+interval '1 day',NULL,1,'rso-price-tier-qa-04',repeat('d',64),
  'c6000000-0000-4000-8000-000000000010'),
 ('c6000000-0000-4000-8000-000000000305','00000000-0000-4000-8000-000000000001',
  'reseller','central','c6000000-0000-4000-8000-000000000203',40,49,750,
  now()-interval '2 days',now()-interval '1 day',1,'rso-price-tier-qa-05',repeat('e',64),
  'c6000000-0000-4000-8000-000000000010')
ON CONFLICT (id) DO NOTHING;

-- Standard retail tier 1 must match reseller tier 1 at the persisted cutoff.
INSERT INTO public.customer_price_policies(
 id,seller_tenant_id,customer_type,scope,product_id,min_quantity,max_quantity,unit_price_idr,
 effective_from,effective_to,version,idempotency_key,payload_sha256,created_by
)
VALUES (
 'c6000000-0000-4000-8000-000000000306','00000000-0000-4000-8000-000000000001',
 'standard','central','c6000000-0000-4000-8000-000000000201',1,NULL,950,
 now()-interval '1 day',NULL,1,'rso-price-standard-tier1-qa',repeat('f',64),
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


CREATE TEMP TABLE reseller_tier_boundary_orders(label text PRIMARY KEY, result jsonb);
INSERT INTO reseller_tier_boundary_orders(label,result)
SELECT cases.label,
 public.dlice_create_reseller_sales_order(
  'c6000000-0000-4000-8000-000000000010',
  'c6000000-0000-4000-8000-000000000101',
  current_date+10,
  jsonb_build_array(jsonb_build_object('product_id','c6000000-0000-4000-8000-000000000201','quantity',cases.quantity)),
  'rso-tier-boundary-'||cases.label
 )
FROM (VALUES ('minimum',10),('maximum',20),('lower_tier_minimum',1),('lower_tier_maximum',9),('upper_tier_minimum',21),('upper_tier_open_ended',100))
 AS cases(label,quantity);

SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='minimum'),
 900::bigint,'quantity at the 10-unit tier minimum resolves the tier inclusively'
);
SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='maximum'),
 900::bigint,'quantity at the 20-unit tier maximum resolves the tier inclusively'
);
SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='lower_tier_minimum'),
 950::bigint,'lower quantity tier minimum is inclusive'
);
SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='lower_tier_maximum'),
 950::bigint,'lower quantity tier maximum is inclusive'
);
SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='upper_tier_minimum'),
 850::bigint,'upper quantity tier minimum is inclusive'
);
SELECT is(
 (SELECT oi.unit_price_idr FROM reseller_tier_boundary_orders b
  JOIN public.reseller_sales_order_items oi ON oi.order_id=(b.result->>'orderId')::uuid
  WHERE b.label='upper_tier_open_ended'),
 850::bigint,'open-ended upper tier accepts quantities above its minimum'
);

SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
  'c6000000-0000-4000-8000-000000000010','c6000000-0000-4000-8000-000000000101',
  current_date+10,'[{"product_id":"c6000000-0000-4000-8000-000000000202","quantity":30}]'::jsonb,
  'rso-future-tier-deny-01')$$,
 'P0002','RESELLER_PRICE_TIER_NOT_FOUND',
 'future-dated quantity tier is not active before its effective_from'
);
SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
  'c6000000-0000-4000-8000-000000000010','c6000000-0000-4000-8000-000000000101',
  current_date+10,'[{"product_id":"c6000000-0000-4000-8000-000000000203","quantity":40}]'::jsonb,
  'rso-expired-tier-deny-01')$$,
 'P0002','RESELLER_PRICE_TIER_NOT_FOUND',
 'expired quantity tier is not active after its effective_to'
);
SELECT throws_ok(
 $$SELECT public.dlice_create_reseller_sales_order(
  'c6000000-0000-4000-8000-000000000010','c6000000-0000-4000-8000-000000000101',
  current_date+10,'[{"product_id":"c6000000-0000-4000-8000-000000000204","quantity":50}]'::jsonb,
  'rso-missing-tier-deny-01')$$,
 'P0002','RESELLER_PRICE_TIER_NOT_FOUND',
 'quantity without any configured tier is rejected'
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


-- Tenant Owner membership alone must not bypass the active branch-assignment boundary.
DELETE FROM public.branch_assignments
WHERE user_id='c6000000-0000-4000-8000-000000000010'
  AND branch_id='c6000000-0000-4000-8000-000000000101';
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_assignments
 WHERE user_id='c6000000-0000-4000-8000-000000000010'
   AND branch_id='c6000000-0000-4000-8000-000000000101'),
 'tenant owner fixture has no branch assignment before negative scope test');

SELECT throws_ok(
 $q$SELECT public.dlice_list_reseller_sales_orders(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',50)$q$,
 '42501','RESELLER_BRANCH_SCOPE_DENIED',
 'tenant Owner without active branch assignment cannot list reseller orders'
);

INSERT INTO public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by,created_at,updated_at)
SELECT 'c6000000-0000-4000-8000-000000000101','c6000000-0000-4000-8000-000000000010',
       position.id,'active',current_date,'c6000000-0000-4000-8000-000000000010',now(),now()
FROM public.job_positions position
WHERE position.is_active IS TRUE
ORDER BY position.id
LIMIT 1
ON CONFLICT DO NOTHING;

-- New provisional lifecycle: no amount or immutable price evidence exists before cutoff.
CREATE TEMP TABLE reseller_provisional_created AS
SELECT public.dlice_create_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',
 current_date+10,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
 'rso-provisional-create-qa-01',
 'Cutoff lifecycle E2E'
) AS result;

SELECT throws_ok(
 $q$SELECT public.dlice_create_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000011',
 'c6000000-0000-4000-8000-000000000101',
 current_date+10,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":12}]'::jsonb,
 'rso-provisional-unassigned-create-qa-01',
 'Unassigned branch actor'
 )$q$,
 '42501','RESELLER_BRANCH_SCOPE_DENIED',
 'active tenant membership without branch assignment cannot create a reseller order'
);
SELECT is((SELECT result->>'pricingState' FROM reseller_provisional_created),'provisional',
 'new lifecycle creates a provisional order before cutoff');
SELECT throws_ok(
 $q$SELECT public.dlice_list_reseller_sales_orders(
 'c6000000-0000-4000-8000-000000000011',
 'c6000000-0000-4000-8000-000000000101',50)$q$,
 '42501','RESELLER_BRANCH_SCOPE_DENIED',
 'tenant membership without branch assignment cannot list reseller order history'
);
SELECT is(
 (SELECT approval_status FROM public.reseller_sales_orders
  WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 'pending','new reseller order starts with pending HQ approval');
SELECT is(
 (SELECT count(*)::integer FROM public.reseller_order_approvals
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
    AND approval_type='order' AND decision='pending'),
 1,'provisional order creates exactly one pending HQ order approval');
SELECT is(
 (SELECT count(*)::integer FROM public.reseller_sales_order_items
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 0,'provisional order has no priced order items before cutoff');
SELECT is(
 (SELECT count(*)::integer FROM public.reseller_order_price_snapshots
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 0,'provisional order has no immutable price snapshots before cutoff');

-- Edit uses a stable idempotency key. Replaying the same payload is safe; changing payload is rejected.
CREATE TEMP TABLE reseller_provisional_edit AS
SELECT public.dlice_edit_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 1,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":15}]'::jsonb,
 'rso-provisional-edit-qa-01'
) AS result;
SELECT throws_ok(
 $q$SELECT public.dlice_edit_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000011',
 'c6000000-0000-4000-8000-000000000101',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 2,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":15}]'::jsonb,
 'rso-provisional-unassigned-edit-qa-01'
 )$q$,
 '42501','RESELLER_BRANCH_SCOPE_DENIED',
 'active tenant membership without branch assignment cannot edit a reseller order'
);
SELECT is((SELECT (result->>'replayed')::boolean FROM reseller_provisional_edit),false,
 'first provisional edit applies the requested quantities');
SELECT is((SELECT (result->>'stateVersion')::integer FROM reseller_provisional_edit),2,
 'provisional edit advances optimistic state version');
SELECT ok((SELECT (public.dlice_edit_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 1,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":15}]'::jsonb,
 'rso-provisional-edit-qa-01'
 )->>'replayed')::boolean),'same edit idempotency key replays the original result');
SELECT throws_ok(
 $q$SELECT public.dlice_edit_reseller_sales_order_provisional(
 'c6000000-0000-4000-8000-000000000010',
 'c6000000-0000-4000-8000-000000000101',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 1,
 '[{"product_id":"c6000000-0000-4000-8000-000000000201","quantity":16}]'::jsonb,
 'rso-provisional-edit-qa-01' )$q$,
 '23505','RESELLER_ORDER_EDIT_IDEMPOTENCY_MISMATCH',
 'rejects an edit idempotency key reused with a different payload'
);

-- Simulate a persisted cutoff instant in the past, then run the same trusted PostgreSQL wrapper used by pg_cron.
UPDATE public.reseller_sales_orders
SET cutoff_at=statement_timestamp()-interval '1 minute'
WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created);
SELECT throws_ok(
 $q$UPDATE public.reseller_sales_orders
   SET payment_status='paid'
   WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created )$q$,
 '55000','RESELLER_PRICE_FINALIZATION_REQUIRED',
 'payment status cannot change while the order price is provisional'
);
SELECT set_config('request.jwt.claims','{}',true);
CREATE TEMP TABLE reseller_cron_finalization AS
SELECT internal.run_reseller_cutoff_finalizer(100) AS result;
SELECT is((SELECT result->>'status' FROM reseller_cron_finalization),'succeeded',
 'database scheduler wrapper finalizes due orders without a service-role JWT');
SELECT is(
 (SELECT pricing_state FROM public.reseller_sales_orders
  WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 'finalized','scheduler transitions the order to finalized');
SELECT is(
 (SELECT total_idr::bigint FROM public.reseller_sales_orders
  WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 13500::bigint,'finalizer applies the highest reached quantity tier to the edited quantity');
SELECT is(
 (SELECT count(*)::integer FROM public.reseller_order_price_snapshots
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 1,'finalizer writes one immutable price snapshot per product line');
SELECT is(
 (SELECT unit_price_idr::bigint FROM public.reseller_sales_order_items
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 900::bigint,'finalizer resolves the 10-20 unit tier from Owner policy');
SELECT is(
 (SELECT count(*)::integer FROM internal.reseller_cutoff_finalizer_runs
  WHERE status='succeeded' AND finalized_count>=1 AND failed_count=0),
 1,'scheduler execution ledger records the successful finalization');
SELECT ok(EXISTS(
 SELECT 1 FROM public.reseller_order_events
 WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
   AND event_type='order.price_finalized'
),'finalization appends an immutable audit timeline event');
SELECT ok((public.dlice_finalize_reseller_sales_order(
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
 )->>'replayed')::boolean,'repeated finalization safely replays the finalized order');
SELECT throws_ok(
 $q$UPDATE public.reseller_sales_orders
   SET payment_status='paid'
   WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)$q$,
 '55000','RESELLER_ORDER_APPROVAL_REQUIRED',
 'payment remains blocked after cutoff until HQ approves the finalized order'
);
-- Approval RPCs are intentionally service_role-only; emulate the trusted Edge Function JWT in this isolated test transaction.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT is(
 jsonb_array_length((public.dlice_list_reseller_order_approvals(
 'c6000000-0000-4000-8000-000000000010',50)->'approvals')),
 1,'Owner approval inbox lists finalized reseller orders awaiting decision');
SELECT throws_ok(
 $q$SELECT public.dlice_decide_reseller_order_approval(
 'c6000000-0000-4000-8000-000000000011',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 'approved','Not an Owner decision')$q$,
 '42501','ACTIVE_PLATFORM_OWNER_REQUIRED',
 'non-Owner cannot approve a reseller order');
CREATE TEMP TABLE reseller_order_approval_decision AS
SELECT public.dlice_decide_reseller_order_approval(
 'c6000000-0000-4000-8000-000000000010',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 'approved','Verified final quantity and price policy'
) AS result;
SELECT is((SELECT result->>'decision' FROM reseller_order_approval_decision),'approved',
 'Platform Owner can approve the finalized reseller order');
SELECT is(
 (SELECT approval_status FROM public.reseller_sales_orders
  WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)),
 'approved','approval decision updates the order approval state');
SELECT ok((public.dlice_decide_reseller_order_approval(
 'c6000000-0000-4000-8000-000000000010',
 (SELECT (result->>'orderId')::uuid FROM reseller_provisional_created),
 'approved','Verified final quantity and price policy'
 )->>'replayed')::boolean,'same approval decision and reason replay idempotently');
SELECT is(
 (SELECT decision FROM public.reseller_order_approvals
  WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
    AND approval_type='order'),
 'approved','approval record preserves the Owner decision');
SELECT throws_ok(
 $q$UPDATE public.reseller_order_approvals SET decision='rejected'
   WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
     AND approval_type='order'$q$,
 '55000','RESELLER_ORDER_APPROVAL_IMMUTABLE',
 'decided HQ approval record cannot be changed or deleted'
);
SELECT ok(EXISTS(
 SELECT 1 FROM public.reseller_order_events
 WHERE order_id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created)
   AND event_type='order.approved'
),'Owner decision appends an order approval audit event');
SELECT set_config('request.jwt.claims','{}',true);
SELECT lives_ok(
 $q$UPDATE public.reseller_sales_orders
   SET payment_status='paid'
   WHERE id=(SELECT (result->>'orderId')::uuid FROM reseller_provisional_created )$q$,
 'payment status may advance only after price finalization and HQ approval'
);

SELECT * FROM finish();
ROLLBACK;
