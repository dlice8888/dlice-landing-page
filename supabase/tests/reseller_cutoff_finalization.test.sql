BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(32);
SELECT has_column('public','reseller_sales_orders','pricing_state','orders record provisional/finalized pricing lifecycle');
SELECT has_column('public','reseller_sales_orders','approval_status','new reseller orders carry a separate HQ approval state');
SELECT ok(to_regprocedure('public.dlice_list_reseller_order_approvals(uuid,integer)') IS NOT NULL,
 'Owner approval inbox RPC exists');
SELECT ok(to_regprocedure('public.dlice_decide_reseller_order_approval(uuid,uuid,text,text)') IS NOT NULL,
 'Owner order decision RPC exists');
SELECT ok(has_function_privilege('service_role','public.dlice_list_reseller_order_approvals(uuid,integer)','EXECUTE')
 AND has_function_privilege('service_role','public.dlice_decide_reseller_order_approval(uuid,uuid,text,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_list_reseller_order_approvals(uuid,integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_decide_reseller_order_approval(uuid,uuid,text,text)','EXECUTE'),
 'approval RPCs are service-role-only');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public'
 AND indexname='reseller_order_approvals_order_type_unique')
 AND (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.reseller_order_approvals'::regclass),
 'approval records are unique per order/type and forced-RLS');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.reseller_order_approvals'::regclass
 AND tgname='reseller_order_approval_immutable' AND NOT tgisinternal),
 'approval decisions have an immutable transition trigger');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.reseller_order_approvals'::regclass
 AND conname='reseller_order_approvals_decision_reason_check'),
 'approved/rejected decisions require a reason');
SELECT has_table('internal','reseller_cutoff_finalizer_runs','internal cron execution ledger records every finalizer run');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='internal.reseller_cutoff_finalizer_runs'::regclass)
 AND NOT has_table_privilege('anon','internal.reseller_cutoff_finalizer_runs','SELECT')
 AND NOT has_table_privilege('authenticated','internal.reseller_cutoff_finalizer_runs','SELECT')
 AND NOT has_table_privilege('service_role','internal.reseller_cutoff_finalizer_runs','SELECT'),
 'finalizer run ledger is forced-RLS and inaccessible to API roles');
SELECT ok(has_function_privilege('postgres','internal.run_reseller_cutoff_finalizer(integer)','EXECUTE')
 AND NOT has_function_privilege('service_role','internal.run_reseller_cutoff_finalizer(integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','internal.run_reseller_cutoff_finalizer(integer)','EXECUTE'),
 'scheduler wrapper can only be invoked by the database owner');
SELECT ok(EXISTS(SELECT 1 FROM cron.job WHERE jobname='dlice-reseller-cutoff-finalizer'
 AND schedule='* * * * *' AND username='postgres' AND active),
 'independent Postgres cron invokes the cutoff finalizer every minute');
SELECT ok(position('session_user<>''postgres''' in pg_get_functiondef('public.dlice_finalize_due_reseller_sales_orders(integer)'::regprocedure))>0
 AND position('session_user<>''postgres''' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))>0,
 'only service-role requests or postgres scheduler context can execute finalization');
SELECT has_column('public','reseller_sales_orders','cutoff_at','orders persist timezone-aware H-2 cutoff');
SELECT has_column('public','reseller_sales_orders','finalized_at','orders persist finalization timestamp');
SELECT has_table('public','reseller_sales_order_provisional_items','provisional quantities are stored separately from immutable priced items');
SELECT has_table('public','reseller_sales_order_edit_idempotency','provisional edit retries have durable idempotency evidence');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.reseller_sales_order_edit_idempotency'::regclass)
 AND NOT has_table_privilege('anon','public.reseller_sales_order_edit_idempotency','SELECT')
 AND NOT has_table_privilege('authenticated','public.reseller_sales_order_edit_idempotency','SELECT'),'edit idempotency evidence enforces RLS and denies client access');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.reseller_sales_order_provisional_items'::regclass),'provisional items enforce RLS');
SELECT ok(NOT has_table_privilege('anon','public.reseller_sales_order_provisional_items','SELECT')
 AND NOT has_table_privilege('authenticated','public.reseller_sales_order_provisional_items','SELECT')
 AND has_table_privilege('service_role','public.reseller_sales_order_provisional_items','SELECT'),'provisional items are service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text)','EXECUTE'),'provisional create RPC is service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_edit_reseller_sales_order_provisional(uuid,uuid,uuid,integer,jsonb,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_edit_reseller_sales_order_provisional(uuid,uuid,uuid,integer,jsonb,text)','EXECUTE'),'provisional edit RPC is service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_finalize_reseller_sales_order(uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_finalize_reseller_sales_order(uuid)','EXECUTE'),'single-order finalizer is service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_finalize_due_reseller_sales_orders(integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_finalize_due_reseller_sales_orders(integer)','EXECUTE'),'cutoff batch finalizer is service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_list_reseller_sales_orders(uuid,uuid,integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_list_reseller_sales_orders(uuid,uuid,integer)','EXECUTE'),'reseller order list RPC is service-role only');
SELECT ok(NOT has_function_privilege('anon','public.dlice_guard_reseller_payment_before_finalization()','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_guard_reseller_payment_before_finalization()','EXECUTE')
 AND has_function_privilege('service_role','public.dlice_guard_reseller_payment_before_finalization()','EXECUTE'),'payment guard trigger function is not exposed to client roles');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.reseller_sales_orders'::regclass
 AND tgname='reseller_payment_requires_finalized_price' AND NOT tgisinternal),'payment status changes are blocked before price finalization');
SELECT ok(to_regclass('public.reseller_sales_orders_finalization_key_unique') IS NOT NULL,'finalization key is unique and retry-safe');
SELECT ok(position('cp.effective_from<=v_order.cutoff_at' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))>0
 AND position('cp.effective_to>v_order.cutoff_at' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))>0
 AND position('cp.effective_from<=statement_timestamp()' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))=0,
 'policy effective window is resolved at the persisted cutoff instant, not delayed execution time');
SELECT ok(position('RESELLER_TIER1_RETAIL_PRICE_PARITY_REQUIRED' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))>0
 AND position('customer_type=''standard''' in pg_get_functiondef('public.dlice_finalize_reseller_sales_order(uuid)'::regprocedure))>0,
 'reseller tier 1 must equal the standard buyer retail policy at cutoff');
SELECT ok(position('FOR UPDATE SKIP LOCKED' in pg_get_functiondef('public.dlice_finalize_due_reseller_sales_orders(integer)'::regprocedure))>0,
 'concurrent finalizer workers do not claim the same due order');
SELECT is((((date '2026-12-25' - 2)::timestamp AT TIME ZONE 'Asia/Jakarta') AT TIME ZONE 'UTC')::text,
 '2026-12-22 17:00:00'::text,'H-2 cutoff is midnight in Asia/Jakarta, represented as UTC instant');
SELECT * FROM finish();
ROLLBACK;
