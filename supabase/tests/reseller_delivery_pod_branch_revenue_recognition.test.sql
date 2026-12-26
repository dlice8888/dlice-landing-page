BEGIN;
SELECT plan(45);

SELECT ok(to_regclass('public.reseller_order_delivery_dispatches') IS NOT NULL, 'delivery dispatch ledger exists');
SELECT ok(to_regclass('public.reseller_order_delivery_dispatch_items') IS NOT NULL, 'delivery dispatch item ledger exists');
SELECT ok(to_regclass('public.reseller_order_delivery_proofs') IS NOT NULL, 'delivery proof ledger exists');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_dispatches'::regclass), 'dispatch RLS is enabled');
SELECT ok((SELECT relforcerowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_dispatches'::regclass), 'dispatch RLS is forced');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_dispatch_items'::regclass), 'dispatch item RLS is enabled');
SELECT ok((SELECT relforcerowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_dispatch_items'::regclass), 'dispatch item RLS is forced');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_proofs'::regclass), 'proof RLS is enabled');
SELECT ok((SELECT relforcerowsecurity FROM pg_class WHERE oid='public.reseller_order_delivery_proofs'::regclass), 'proof RLS is forced');

SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_dispatches','SELECT'), 'service_role can read dispatches');
SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_dispatches','INSERT'), 'service_role can create dispatches');
SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_dispatches','UPDATE'), 'service_role can update dispatch state');
SELECT ok(NOT has_table_privilege('anon','public.reseller_order_delivery_dispatches','SELECT'), 'anon cannot read dispatches');
SELECT ok(NOT has_table_privilege('authenticated','public.reseller_order_delivery_dispatches','SELECT'), 'authenticated cannot read dispatches');
SELECT ok(NOT has_table_privilege('authenticated','public.reseller_order_delivery_dispatches','INSERT'), 'authenticated cannot create dispatches');

SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_dispatch_items','SELECT'), 'service_role can read delivered items');
SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_dispatch_items','INSERT'), 'service_role can create delivered items');
SELECT ok(NOT has_table_privilege('anon','public.reseller_order_delivery_dispatch_items','SELECT'), 'anon cannot read delivered items');
SELECT ok(NOT has_table_privilege('authenticated','public.reseller_order_delivery_dispatch_items','INSERT'), 'authenticated cannot create delivered items');

SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_proofs','SELECT'), 'service_role can read POD evidence');
SELECT ok(has_table_privilege('service_role','public.reseller_order_delivery_proofs','INSERT'), 'service_role can append POD evidence');
SELECT ok(NOT has_table_privilege('anon','public.reseller_order_delivery_proofs','SELECT'), 'anon cannot read POD evidence');
SELECT ok(NOT has_table_privilege('authenticated','public.reseller_order_delivery_proofs','INSERT'), 'authenticated cannot write POD evidence');

SELECT ok(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)') IS NOT NULL, 'POD recognition RPC exists');
SELECT ok(has_function_privilege('service_role','public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)','EXECUTE'), 'service_role can execute POD recognition RPC');
SELECT ok(NOT has_function_privilege('authenticated','public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)','EXECUTE'), 'authenticated cannot execute POD recognition RPC');
SELECT ok(NOT has_function_privilege('anon','public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)','EXECUTE'), 'anon cannot execute POD recognition RPC');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid=to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)')), 'POD recognition RPC is SECURITY DEFINER');
SELECT ok((SELECT coalesce(array_to_string(proconfig,','),'') LIKE '%search_path=%' FROM pg_proc WHERE oid=to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)')), 'POD recognition RPC pins search_path');

SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='reseller_delivery_items_immutable' AND NOT tgisinternal), 'delivery item immutability trigger exists');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='reseller_delivery_proofs_immutable' AND NOT tgisinternal), 'delivery proof immutability trigger exists');
SELECT ok(has_function_privilege('service_role','public.dlice_reject_reseller_delivery_evidence_mutation()','EXECUTE'), 'service_role can execute evidence guard trigger function');
SELECT ok(NOT has_function_privilege('authenticated','public.dlice_reject_reseller_delivery_evidence_mutation()','EXECUTE'), 'authenticated cannot execute evidence guard trigger function');

SELECT ok(position('RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition requires service role');
SELECT ok(position('RESELLER_VERIFIED_POD_REQUIRED' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition requires verified POD');
SELECT ok(position('RESELLER_FULFILLMENT_BRANCH_ASSIGNMENT_REQUIRED' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition requires seller branch assignment');
SELECT ok(position('RESELLER_DELIVERED_QUANTITY_EXCEEDS_ORDER' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition caps delivered quantity');
SELECT ok(position('RESELLER_FULFILLMENT_EXCEEDS_ORDER_TOTAL' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition caps cumulative amount');
SELECT ok(position('reseller_customer_advance' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition debits customer advance');
SELECT ok(position('reseller_sales_revenue' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition credits sales revenue');
SELECT ok(position('idempotency_key' in pg_get_functiondef(to_regprocedure('public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)'))) > 0, 'recognition is idempotent');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conname='reseller_delivery_dispatch_idempotency_key'), 'dispatch idempotency is unique');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conname='reseller_delivery_dispatch_branch_fk'), 'dispatch is constrained to seller branch tenant');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conname='reseller_delivery_proof_evidence_check'), 'POD proof evidence shape is constrained');
SELECT ok(position('RESELLER_DELIVERY_EVIDENCE_IMMUTABLE' in pg_get_functiondef(to_regprocedure('public.dlice_reject_reseller_delivery_evidence_mutation()'))) > 0, 'POD evidence mutation is rejected');

SELECT * FROM finish();
ROLLBACK;
