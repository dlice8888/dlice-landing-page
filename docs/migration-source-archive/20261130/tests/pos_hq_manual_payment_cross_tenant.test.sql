BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(70);

SELECT ok(to_regprocedure('public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)') IS NULL,
  'new Midtrans payment-intent creation RPC is removed');
SELECT ok(to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)') IS NULL,
  'new Midtrans Snap attachment RPC is removed');
SELECT ok(to_regprocedure('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)') IS NOT NULL,
  'legacy provider-event applier remains for already-issued historic intents');
SELECT ok(to_regclass('public.pos_payment_intents') IS NOT NULL, 'historic Midtrans intent ledger is retained');
SELECT ok(to_regclass('public.pos_provider_events') IS NOT NULL, 'historic provider-event ledger is retained');

SELECT ok(position('POS_MANUAL_PAYMENT_RESELLER_ONLY' in pg_get_functiondef('public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure)) = 0,
  'POS order creation no longer restricts manual payments to Reseller');
SELECT ok(position($methods$'cash','bank_transfer','qris'$methods$ in pg_get_functiondef('public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure)) > 0,
  'POS order creation accepts cash, bank transfer and QRIS only');
SELECT ok(position($midtrans$'midtrans'$midtrans$ in pg_get_functiondef('public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure)) = 0,
  'POS order creation does not accept new Midtrans checkout');

SELECT ok(position('POS_MANUAL_PAYMENT_RESELLER_ONLY' in pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure)) = 0,
  'manual proof submission supports Standard and Reseller');
SELECT ok(position('POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID' in pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure)) > 0,
  'manual proof remains tenant and branch path scoped');
SELECT ok(position('POS_MANUAL_PAYMENT_AMOUNT_MISMATCH' in pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure)) > 0,
  'manual proof must match exact sale amount');
SELECT ok(position('POS_SERVICE_ROLE_REQUIRED' in pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure)) > 0,
  'manual proof submission remains service-role-only');

SELECT ok(position('POS_MANUAL_PAYMENT_RESELLER_ONLY' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) = 0,
  'manual tender allocation supports Standard and Reseller');
SELECT ok(position('POS_MANUAL_PAYMENT_APPROVAL_INVALID' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'manual tender still requires a matching approved decision');
SELECT ok(position('POS_SERVICE_ROLE_REQUIRED' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'manual tender allocation remains service-role-only');

SELECT ok(position('POS_TENDER_HQ_AUTHORITY_REQUIRED' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'manual tender allocation independently revalidates HQ authority');
SELECT ok(position('jp.is_head_office is true and jp.is_active is true' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'manual tender allocation requires an active Head Office position');
SELECT ok(position('ba.starts_on<=current_date' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0
  AND position('ba.ends_on is null or ba.ends_on>=current_date' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'manual tender allocation requires a date-valid HQ assignment');
SELECT ok(position('if p_payment_method=''cash'' then' in pg_get_functiondef('public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure)) > 0,
  'cash tender remains branch-scoped while manual tender uses HQ authority');

SELECT ok(position($owner$raw_app_meta_data->'platform_owner'='true'::jsonb$owner$ in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval requires JSON boolean Platform Owner claim');
SELECT ok(position('jp.is_head_office is true' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval recognizes active Head Office assignment');
SELECT ok(position('jp.default_permissions @> ''["finance"]''::jsonb' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval requires Head Office finance permission');
SELECT ok(position('jp.is_head_office is true and jp.is_active is true' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval requires active Head Office job position');
SELECT ok(position('ap.permissions ? ''finance''' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval requires active admin finance permission');
SELECT ok(position('POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval prevents submitter self-approval');
SELECT ok(position('pos_record_tender_atomic' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)) > 0,
  'manual approval atomically finalizes tender and receipt');

SELECT ok(position('POS_MANUAL_SETTLEMENT_RESELLER_ONLY' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) = 0,
  'manual settlement reconciliation supports Standard and Reseller');
SELECT ok(position('jp.is_head_office is true' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'settlement reconciliation recognizes Head Office Finance');
SELECT ok(position('jp.is_head_office is true and jp.is_active is true' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'settlement reconciliation requires active Head Office job position');
SELECT ok(position('ap.permissions ? ''finance''' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'settlement reconciliation requires active admin finance permission');
SELECT ok(position($midtrans$payment_method='midtrans'$midtrans$ in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'historic Midtrans settlement verification remains available');

SELECT ok(position('POS_PAYMENT_METHOD_DISABLED' in pg_get_functiondef('public.enforce_pos_tenant_payment_policy()'::regprocedure)) > 0,
  'sale insert policy blocks disabled payment methods including Midtrans');
SELECT ok(position('POS_HQ_BANK_TRANSFER_NOT_CONFIGURED' in pg_get_functiondef('public.enforce_pos_tenant_payment_policy()'::regprocedure)) > 0,
  'bank transfer requires active global HQ settings');
SELECT ok(position('POS_HQ_QRIS_NOT_CONFIGURED' in pg_get_functiondef('public.enforce_pos_tenant_payment_policy()'::regprocedure)) > 0,
  'QRIS requires active global HQ setting and stored QR asset');

SELECT ok(NOT has_function_privilege('anon','public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure,'EXECUTE'),
  'anon cannot execute manual approval RPC');
SELECT ok(has_function_privilege('service_role','public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure,'EXECUTE'),
  'service_role can execute manual approval RPC');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.pos_manual_payment_submissions'::regclass),
  'manual submission ledger has RLS enabled');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.pos_payment_intents'::regclass),
  'legacy Midtrans intent ledger remains RLS protected');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.pos_provider_events'::regclass),
  'legacy Midtrans event ledger remains RLS protected');
SELECT ok(NOT has_table_privilege('authenticated','public.pos_payment_intents','SELECT'),
  'authenticated users cannot directly read legacy Midtrans intents');
SELECT ok(NOT has_table_privilege('authenticated','public.pos_provider_events','SELECT'),
  'authenticated users cannot directly read legacy Midtrans events');
SELECT ok(NOT has_function_privilege('anon','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure,'EXECUTE')
  AND NOT has_function_privilege('authenticated','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure,'EXECUTE'),
  'legacy Midtrans provider event applier is not callable by client roles');
SELECT ok(has_function_privilege('service_role','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)'::regprocedure,'EXECUTE'),
  'legacy Midtrans provider event applier remains service-role-only for pending historic intents');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.payment_settlements'::regclass),
  'payment settlement ledger has RLS enabled');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.payment_settlement_items'::regclass),
  'payment settlement item ledger has RLS enabled');
SELECT ok(NOT has_table_privilege('authenticated','public.payment_settlements','SELECT'),
  'authenticated users cannot directly read settlement ledger');
SELECT ok(NOT has_table_privilege('authenticated','public.payment_settlement_items','SELECT'),
  'authenticated users cannot directly read settlement item ledger');
SELECT ok(position('where id=p_settlement_id and tenant_id=p_tenant_id' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'HQ settlement RPC locks the settlement row inside the supplied tenant');
SELECT ok(position('for update of s for share of b' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure)) > 0,
  'HQ settlement reconciliation locks each paid sale and its tenant branch against concurrent reassignment');
SELECT ok(NOT has_function_privilege('authenticated','public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure,'EXECUTE'),
  'authenticated users cannot execute cross-tenant settlement RPC directly');
SELECT ok(has_function_privilege('service_role','public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure,'EXECUTE'),
  'service-role Edge adapter can execute the cross-tenant settlement RPC');
SELECT ok(position('executive_approval_actor_role' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))=0,
  'manual payment approval rejects tenant and branch finance role fallback');
SELECT ok(position('tenant_memberships' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure))=0,
  'global POS settlement reconciliation requires HQ Finance or Platform Owner, not tenant membership roles');
SELECT ok(position('ba.starts_on<=current_date' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0
  AND position('ba.ends_on is null or ba.ends_on>=current_date' in pg_get_functiondef('public.pos_decide_manual_payment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
  'manual approval requires an active date-valid Head Office Finance assignment');
SELECT ok(position('ba.starts_on<=current_date' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure))>0
  AND position('ba.ends_on is null or ba.ends_on>=current_date' in pg_get_functiondef('public.pos_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb)'::regprocedure))>0,
  'settlement reconciliation requires an active date-valid Head Office Finance assignment');
SELECT ok(has_function_privilege('service_role','public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure,'EXECUTE'),
  'service-role Edge adapter can create HQ POS settlements');
SELECT ok(NOT has_function_privilege('authenticated','public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure,'EXECUTE'),
  'authenticated users cannot execute the settlement creation RPC directly');
SELECT ok(position('p_payment_method NOT IN (''bank_transfer'',''qris'')' in pg_get_functiondef('public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure))>0,
  'atomic HQ settlement creation rejects Midtrans and other unsupported methods');
SELECT ok(position('p_gross_amount_idr-p_fee_amount_idr' in pg_get_functiondef('public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure))>0,
  'atomic HQ settlement creation persists computed net amount');
SELECT ok(position('POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED' in pg_get_functiondef('public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure))>0,
  'atomic HQ settlement creation verifies Platform Owner or active HQ Finance');
SELECT ok(position('hq_pos_settlement_created' in pg_get_functiondef('public.pos_create_settlement_atomic(uuid,uuid,text,text,date,bigint,bigint,bigint,text,text)'::regprocedure))>0,
  'atomic HQ settlement creation writes an audit event');
SELECT ok(
  position('insert into public.pos_sale_tenders' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))>0
  AND position('on conflict (sale_id,tender_sequence) do nothing' in lower(pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure)))>0,
  'idempotent sale builder preallocates one cash tender with a database duplicate guard');
SELECT ok(position('pos_record_tender_atomic' in pg_get_functiondef('public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure))>0,
  'atomic order finalizer allocates cash tender exactly once through tender RPC');
SELECT ok(NOT has_table_privilege('authenticated','public.pos_manual_payment_submissions','SELECT'),
  'authenticated users cannot directly read manual submission ledger');

SELECT ok(to_regprocedure('public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)') IS NULL,
  'new Midtrans intent creation RPC remains decommissioned');
SELECT ok(to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)') IS NULL,
  'new Snap attachment RPC remains decommissioned');

SELECT ok(to_regprocedure('public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)') IS NOT NULL,
  'legacy Midtrans provider-event applier is retained');
SELECT ok(
 has_function_privilege('service_role','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)','EXECUTE')
 AND NOT has_function_privilege('anon','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.pos_apply_provider_event_atomic(uuid,uuid,text,text,text,boolean,text,uuid,bigint,text,text,text,text,text)','EXECUTE'),
 'legacy provider-event applier remains service-role-only'
);
SELECT ok(to_regclass('public.pos_payment_intents') IS NOT NULL,
  'historical Midtrans payment intent ledger is retained');
SELECT ok(to_regclass('public.pos_provider_events') IS NOT NULL,
  'historical Midtrans provider event ledger is retained');

SELECT * FROM finish();
ROLLBACK;
