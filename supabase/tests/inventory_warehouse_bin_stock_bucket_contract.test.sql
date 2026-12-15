-- Inventory v2 schema/ACL contract. No fixture data is created.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(18);

SELECT ok(to_regclass('public.warehouse_bins') IS NOT NULL,'warehouse bins table exists');
SELECT ok(to_regclass('public.inventory_stock_ledger') IS NOT NULL,'immutable stock ledger exists');
SELECT ok(to_regclass('public.inventory_replenishment_policies') IS NOT NULL,'replenishment policy table exists');
SELECT ok(to_regclass('public.inventory_stock_balances') IS NOT NULL,'derived stock balance view exists');
SELECT ok(to_regclass('public.inventory_replenishment_suggestions') IS NOT NULL,'replenishment suggestion view exists');

SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.warehouse_bins'::regclass),'warehouse bins enforce forced RLS');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.inventory_stock_ledger'::regclass),'stock ledger enforces forced RLS');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.inventory_replenishment_policies'::regclass),'replenishment policies enforce forced RLS');

SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='warehouse_bins' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'warehouse bins deny direct client access');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='inventory_stock_ledger' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock ledger denies direct client access');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='inventory_replenishment_policies' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'replenishment policies deny direct client access');

SELECT ok(NOT has_table_privilege('anon','public.inventory_stock_ledger','SELECT')
  AND NOT has_table_privilege('authenticated','public.inventory_stock_ledger','SELECT')
  AND has_table_privilege('service_role','public.inventory_stock_ledger','SELECT'),'stock ledger is service-role only');
SELECT ok(NOT has_table_privilege('authenticated','public.inventory_stock_balances','SELECT')
  AND has_table_privilege('service_role','public.inventory_stock_balances','SELECT'),'stock balance view is service-role only');

SELECT ok(to_regprocedure('public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)') IS NOT NULL,'ledger posting RPC exists');
SELECT ok(NOT has_function_privilege('anon',to_regprocedure('public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)'),'EXECUTE'),'ledger posting RPC is service-role only');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid=to_regprocedure('public.inventory_post_stock_ledger(uuid,uuid,uuid,uuid,uuid,text,text,numeric,text,text,uuid,text,uuid)'))::text,'{"search_path=\"\""}','ledger posting RPC uses empty search_path');
SELECT ok(exists(SELECT 1 FROM pg_trigger WHERE tgrelid='public.inventory_stock_ledger'::regclass
  AND tgname='inventory_stock_ledger_append_only' AND NOT tgisinternal),'stock ledger rejects update/delete through append-only trigger');
SELECT ok(NOT has_table_privilege('service_role','public.inventory_stock_ledger','UPDATE')
  AND NOT has_table_privilege('service_role','public.inventory_stock_ledger','DELETE')
  AND NOT has_table_privilege('service_role','public.inventory_stock_ledger','INSERT'),
  'service role cannot mutate stock ledger directly; writes must use controlled RPC');

SELECT * FROM finish();
ROLLBACK;
