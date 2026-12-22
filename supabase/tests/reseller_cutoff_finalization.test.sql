BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(9);
SELECT has_column('public','reseller_sales_orders','pricing_state','orders record provisional/finalized pricing lifecycle');
SELECT has_column('public','reseller_sales_orders','cutoff_at','orders persist timezone-aware H-2 cutoff');
SELECT has_column('public','reseller_sales_orders','finalized_at','orders persist finalization timestamp');
SELECT has_table('public','reseller_sales_order_provisional_items','provisional quantities are stored separately from immutable priced items');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.reseller_sales_order_provisional_items'::regclass),'provisional items enforce RLS');
SELECT ok(NOT has_table_privilege('anon','public.reseller_sales_order_provisional_items','SELECT')
 AND NOT has_table_privilege('authenticated','public.reseller_sales_order_provisional_items','SELECT')
 AND has_table_privilege('service_role','public.reseller_sales_order_provisional_items','SELECT'),'provisional items are service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text)','EXECUTE'),'provisional create RPC is service-role only');
SELECT ok(has_function_privilege('service_role','public.dlice_finalize_due_reseller_sales_orders(integer)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.dlice_finalize_due_reseller_sales_orders(integer)','EXECUTE'),'cutoff finalizer is service-role only');
SELECT is((((date '2026-12-25' - 2)::timestamp AT TIME ZONE 'Asia/Jakarta') AT TIME ZONE 'UTC')::text,
 '2026-12-22 17:00:00'::text,'H-2 cutoff is midnight in Asia/Jakarta, represented as UTC instant');
SELECT * FROM finish();
ROLLBACK;
