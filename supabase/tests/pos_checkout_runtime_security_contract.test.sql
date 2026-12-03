-- Read-only catalog contract for the POS checkout lifecycle already present in staging.
-- This protects the absorbed schema/RPC surface from privilege or RLS regressions.
begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

select ok((select relrowsecurity from pg_class where oid='public.pos_checkout_idempotency_requests'::regclass), 'checkout idempotency table has RLS enabled');
select ok((select relrowsecurity from pg_class where oid='public.pos_held_orders'::regclass), 'held orders table has RLS enabled');
select ok((select relrowsecurity from pg_class where oid='public.pos_sale_receipts'::regclass), 'sale receipts table has RLS enabled');
select ok((select relrowsecurity from pg_class where oid='public.pos_sale_tenders'::regclass), 'sale tenders table has RLS enabled');

select ok(not (select prosecdef from pg_proc where oid='public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure), 'idempotent sale RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid='public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb)'::regprocedure), 'split tender RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid='public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb)'::regprocedure), 'hold order RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid='public.erp_resume_pos_order(uuid,uuid,uuid)'::regprocedure), 'resume order RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid='public.erp_get_pos_receipt(uuid,uuid,uuid)'::regprocedure), 'receipt RPC is SECURITY INVOKER');
select ok(not (select prosecdef from pg_proc where oid='public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)'::regprocedure), 'atomic fulfillment order RPC is SECURITY INVOKER');

select ok(has_function_privilege('service_role','public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)','EXECUTE'), 'service_role can execute idempotent sale RPC');
select ok(has_function_privilege('service_role','public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb)','EXECUTE'), 'service_role can execute split tender RPC');
select ok(has_function_privilege('service_role','public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb)','EXECUTE'), 'service_role can execute hold order RPC');
select ok(has_function_privilege('service_role','public.erp_resume_pos_order(uuid,uuid,uuid)','EXECUTE'), 'service_role can execute resume order RPC');
select ok(has_function_privilege('service_role','public.erp_get_pos_receipt(uuid,uuid,uuid)','EXECUTE'), 'service_role can execute receipt RPC');
select ok(has_function_privilege('service_role','public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)','EXECUTE'), 'service_role can execute atomic fulfillment order RPC');

select ok(not has_function_privilege('anon','public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)','EXECUTE') and not has_function_privilege('authenticated','public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)','EXECUTE'), 'sale RPC is not executable by anon or authenticated');
select ok(not has_function_privilege('anon','public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb)','EXECUTE') and not has_function_privilege('authenticated','public.erp_create_pos_sale_split_tender_idempotent(uuid,uuid,jsonb,bigint,text,text,uuid,text,jsonb)','EXECUTE'), 'split tender RPC is not executable by anon or authenticated');
select ok(not has_function_privilege('anon','public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb)','EXECUTE') and not has_function_privilege('authenticated','public.erp_hold_pos_order(uuid,uuid,uuid,text,jsonb)','EXECUTE'), 'hold order RPC is not executable by anon or authenticated');
select ok(not has_function_privilege('anon','public.erp_resume_pos_order(uuid,uuid,uuid)','EXECUTE') and not has_function_privilege('authenticated','public.erp_resume_pos_order(uuid,uuid,uuid)','EXECUTE'), 'resume order RPC is not executable by anon or authenticated');
select ok(not has_function_privilege('anon','public.erp_get_pos_receipt(uuid,uuid,uuid)','EXECUTE') and not has_function_privilege('authenticated','public.erp_get_pos_receipt(uuid,uuid,uuid)','EXECUTE'), 'receipt RPC is not executable by anon or authenticated');
select ok(not has_function_privilege('anon','public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)','EXECUTE') and not has_function_privilege('authenticated','public.pos_create_order_with_fulfillment_atomic(uuid,uuid,uuid,uuid,text,jsonb,text,bigint,text,text,jsonb,jsonb)','EXECUTE'), 'atomic fulfillment order RPC is not executable by anon or authenticated');

select * from finish();
rollback;
