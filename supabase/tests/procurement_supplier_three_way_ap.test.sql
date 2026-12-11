begin;
select plan(16);

select has_table('public','procurement_ap_finance_account_mappings','AP account mapping table exists');
select has_table('public','procurement_ap_postings','AP posting table exists');
select has_function('public','procurement_match_supplier_invoice',array['uuid','jsonb','bigint','uuid'],'hardened match RPC exists');
select has_function('public','procurement_approve_supplier_invoice',array['uuid','uuid','text'],'independent approval RPC exists');
select has_function('public','procurement_prepare_supplier_ap_journal',array['uuid','uuid','text','uuid'],'draft AP RPC exists');
select has_function('public','procurement_finalize_supplier_ap_journal',array['uuid','uuid'],'posted AP RPC exists');

select ok(coalesce((select relrowsecurity from pg_class where oid='public.procurement_ap_postings'::regclass),false),'AP postings RLS enabled');
select ok(not has_table_privilege('anon','public.procurement_ap_postings','SELECT'),'anon cannot read AP postings');
select ok(not has_table_privilege('authenticated','public.procurement_ap_postings','SELECT'),'authenticated cannot read AP postings');
select ok(has_table_privilege('service_role','public.procurement_ap_postings','SELECT'),'service role can read AP postings');
select ok(not has_table_privilege('anon','public.procurement_ap_finance_account_mappings','SELECT'),'anon cannot read AP mappings');
select ok(not has_table_privilege('authenticated','public.procurement_ap_finance_account_mappings','SELECT'),'authenticated cannot read AP mappings');

select ok(not has_function_privilege('anon','public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)','EXECUTE'),'anon cannot prepare AP');
select ok(not has_function_privilege('authenticated','public.procurement_finalize_supplier_ap_journal(uuid,uuid)','EXECUTE'),'authenticated cannot finalize AP');
select ok(has_function_privilege('service_role','public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)','EXECUTE'),'service role can prepare AP');
select ok(has_function_privilege('service_role','public.procurement_finalize_supplier_ap_journal(uuid,uuid)','EXECUTE'),'service role can finalize AP');

select * from finish();
rollback;
