BEGIN;
SELECT plan(15);

SELECT ok(NOT has_function_privilege('anon', 'public.erp_guard_journal_period()', 'EXECUTE'),
  'anon cannot execute journal-period trigger function');
SELECT ok(NOT has_function_privilege('authenticated', 'public.erp_guard_journal_period()', 'EXECUTE'),
  'authenticated cannot execute journal-period trigger function');
SELECT ok(NOT has_function_privilege('anon', 'public.erp_guard_refund_amount()', 'EXECUTE'),
  'anon cannot execute refund-guard trigger function');
SELECT ok(NOT has_function_privilege('authenticated', 'public.erp_guard_refund_amount()', 'EXECUTE'),
  'authenticated cannot execute refund-guard trigger function');
SELECT ok(NOT has_function_privilege('anon', 'public.set_updated_at()', 'EXECUTE'),
  'anon cannot execute updated-at trigger function');
SELECT ok(NOT has_function_privilege('authenticated', 'public.set_updated_at()', 'EXECUTE'),
  'authenticated cannot execute updated-at trigger function');

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND has_function_privilege('anon', p.oid, 'EXECUTE')
), 'anon cannot execute any public-schema RPC');

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
    AND p.oid <> to_regprocedure('public.pos_resolve_tenant_account_type(uuid)')
), 'authenticated cannot execute any public-schema RPC except the reviewed tenant account-type resolver');

SELECT ok(
  has_function_privilege('authenticated', 'public.pos_resolve_tenant_account_type(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.pos_resolve_tenant_account_type(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('service_role', 'public.pos_resolve_tenant_account_type(uuid)', 'EXECUTE'),
  'tenant account-type resolver is callable only by authenticated, subject to its in-function membership and platform-owner checks'
);

-- Emit the exact callable functions missing the service-role grant when the
-- aggregate assertion fails; this keeps ACL failures actionable without weakening it.
SELECT diag('Callable public functions missing service_role EXECUTE: ' || coalesce((
  SELECT string_agg(p.oid::regprocedure::text, ', ' ORDER BY p.oid::regprocedure::text)
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prorettype <> 'trigger'::regtype
    -- The legacy no-actor overload is deliberately disabled; only the audited overload is callable.
    AND p.oid <> to_regprocedure('public.saas_record_usage(uuid,text,bigint,text,text,text,jsonb,timestamptz)')
    AND p.oid <> to_regprocedure('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)')
    AND p.oid <> to_regprocedure('public.pos_resolve_tenant_account_type(uuid)')
    -- This RPC intentionally fails closed until canonical reseller dispatch/POD evidence exists.
    AND p.oid <> to_regprocedure('public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)')
    -- Legacy hash-only supplier settlement is intentionally disabled; only verified evidence reconciliation is callable.
    AND p.oid <> to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)')
    AND NOT has_function_privilege('service_role', p.oid, 'EXECUTE')
), '(none)'));

-- Trigger-returning functions are invoked by PostgreSQL through their trigger
-- bindings, not directly by service_role/PostgREST. Keep their EXECUTE ACL
-- revoked; require service_role EXECUTE only for callable public RPCs.
SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prorettype <> 'trigger'::regtype
    -- The legacy no-actor overload is intentionally disabled and tested below.
    AND p.oid <> to_regprocedure('public.saas_record_usage(uuid,text,bigint,text,text,text,jsonb,timestamptz)')
    AND p.oid <> to_regprocedure('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)')
    AND p.oid <> to_regprocedure('public.pos_resolve_tenant_account_type(uuid)')
    -- This RPC intentionally fails closed until canonical reseller dispatch/POD evidence exists.
    AND p.oid <> to_regprocedure('public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)')
    -- Legacy hash-only supplier settlement is intentionally disabled; only verified evidence reconciliation is callable.
    AND p.oid <> to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)')
    AND NOT has_function_privilege('service_role', p.oid, 'EXECUTE')
), 'service_role retains EXECUTE on all callable public-schema RPCs');

SELECT ok(
  to_regprocedure('public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)') IS NOT NULL
  AND NOT has_function_privilege('service_role', 'public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text)', 'EXECUTE'),
  'reseller fulfillment revenue recognition stays unavailable to API roles until canonical dispatch/POD evidence and branch scope are implemented'
);

SELECT ok(
  NOT has_function_privilege('service_role', 'public.saas_record_usage(uuid,text,bigint,text,text,text,jsonb,timestamptz)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.saas_record_usage(uuid,text,bigint,text,text,text,jsonb,timestamptz)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.saas_record_usage(uuid,text,bigint,text,text,text,jsonb,timestamptz)', 'EXECUTE'),
  'legacy SaaS usage RPC without actor/audit context is disabled for every API role'
);

SELECT ok(
  NOT has_function_privilege('service_role', 'public.prevent_pos_sale_receipt_mutation()', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.prevent_pos_sale_receipt_mutation()', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.prevent_pos_sale_receipt_mutation()', 'EXECUTE'),
  'immutable receipt trigger function is not directly executable by API roles');

SELECT ok(
  NOT has_function_privilege('service_role', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)', 'EXECUTE'),
  'legacy historical Cash RPC is disabled and only the approved audited RPC is callable by service_role');

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_default_acl d
  JOIN pg_namespace n ON n.oid = d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  WHERE n.nspname = 'public'
    AND d.defaclobjtype = 'f'
    AND d.defaclrole = 'postgres'::regrole
    AND a.grantee IN (0, 'anon'::regrole, 'authenticated'::regrole)
    AND a.privilege_type = 'EXECUTE'
), 'postgres default privileges do not grant public RPC EXECUTE to client roles');

SELECT * FROM finish();
ROLLBACK;
