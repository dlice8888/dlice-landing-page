-- Inventory/Warehouse service boundary and client denial contracts.
-- This test verifies schema/ACL only; it creates no inventory fixtures.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(29);

SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.inventory_uom_conversions'::regclass),'UOM conversions enforce forced RLS');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.inventory_item_costs'::regclass),'inventory item costs enforce forced RLS');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.tenant_inventory_catalog'::regclass),'tenant inventory catalog enforces forced RLS');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='public.tenant_inventory_catalog_mapping_events'::regclass),'inventory catalog mapping events enforce forced RLS');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.inventory_waste_events'::regclass),'inventory waste events enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_count_items'::regclass),'stock count items enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_counts'::regclass),'stock counts enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_movements'::regclass),'stock movements enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_transfer_items'::regclass),'stock transfer items enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_transfers'::regclass),'stock transfers enable RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.warehouses'::regclass),'warehouses enable RLS');

SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='inventory_waste_events' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'inventory waste direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='stock_count_items' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock count item direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='stock_counts' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock count direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='stock_movements' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock movement direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='stock_transfer_items' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock transfer item direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='stock_transfers' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'stock transfer direct client access is denied');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='warehouses' AND policyname='deny_direct_client_access' AND qual='false' AND with_check='false'),'warehouse direct client access is denied');

SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='inventory_uom_conversions' AND policyname='service_role_only' AND roles::text='{service_role}'),'UOM conversion writes are service-role only');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='inventory_item_costs' AND policyname='service_role_only' AND roles::text='{service_role}'),'inventory cost access is service-role only');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='tenant_inventory_catalog' AND policyname='service_role_only' AND roles::text='{service_role}'),'tenant inventory catalog access is service-role only');
SELECT ok(exists(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='tenant_inventory_catalog_mapping_events' AND policyname='service_role_only' AND roles::text='{service_role}'),'inventory mapping audit access is service-role only');

SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.map_tenant_inventory_item(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'tenant inventory mapping RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_create_stock_count(text,uuid,jsonb,uuid,text,text)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_create_stock_count(text,uuid,jsonb,uuid,text,text)'),'EXECUTE'),'stock count creation RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_update_stock_count_item(uuid,uuid,numeric)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_update_stock_count_item(uuid,uuid,numeric)'),'EXECUTE'),'stock count item update RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_post_stock_count(uuid,uuid)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_post_stock_count(uuid,uuid)'),'EXECUTE'),'stock count posting RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_create_stock_transfer(text,uuid,uuid,jsonb,uuid,text,text)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_create_stock_transfer(text,uuid,uuid,jsonb,uuid,text,text)'),'EXECUTE'),'stock transfer creation RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_transition_stock_transfer(uuid,uuid,text)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_transition_stock_transfer(uuid,uuid,text)'),'EXECUTE'),'stock transfer transition RPC is service-role only');
SELECT ok(NOT has_function_privilege('authenticated',to_regprocedure('public.erp_record_inventory_waste(uuid,uuid,numeric,text,text,uuid,text)'),'EXECUTE') AND has_function_privilege('service_role',to_regprocedure('public.erp_record_inventory_waste(uuid,uuid,numeric,text,text,uuid,text)'),'EXECUTE'),'inventory waste recording RPC is service-role only');

SELECT * FROM finish();
ROLLBACK;
