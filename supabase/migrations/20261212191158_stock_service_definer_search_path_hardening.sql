-- Harden service-role-only stock workflow SECURITY DEFINER functions.
-- All table references in these function bodies are schema-qualified public.*;
-- pg_catalog remains implicitly available when search_path is empty.
ALTER FUNCTION public.erp_create_stock_count(text,uuid,jsonb,uuid,text,text) SET search_path = '';
ALTER FUNCTION public.erp_create_stock_transfer(text,uuid,uuid,jsonb,uuid,text,text) SET search_path = '';
ALTER FUNCTION public.erp_post_stock_count(uuid,uuid) SET search_path = '';
ALTER FUNCTION public.erp_transition_stock_transfer(uuid,uuid,text) SET search_path = '';
ALTER FUNCTION public.erp_update_stock_count_item(uuid,uuid,numeric) SET search_path = '';
