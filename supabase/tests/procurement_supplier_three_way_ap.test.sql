begin;
select plan(21);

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

select ok(
  position('approved_by <> created_by' in pg_get_constraintdef(
    (select oid from pg_constraint where conrelid='public.procurement_ap_finance_account_mappings'::regclass and conname='procurement_ap_finance_account_mappings_check')
  )) > 0,
  'AP account mapping approval must be independent from its creator'
);

select ok(
  position('v_invoice_qty+v_prior_invoiced_qty>least(v_po_item.quantity,v_total_received_qty)' in pg_get_functiondef(
    'public.procurement_match_supplier_invoice(uuid,jsonb,bigint,uuid)'::regprocedure
  )) > 0,
  'three-way match enforces cumulative invoiced quantity across all posted receipts per PO item'
);

select ok(
  position('for update of ri' in pg_get_functiondef(
    'public.procurement_match_supplier_invoice(uuid,jsonb,bigint,uuid)'::regprocedure
  )) > 0,
  'receipt item is locked while cumulative invoice quantity is checked'
);

select ok(
  position('v_posting.posted_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure
  )) > 0
  and position('SUPPLIER_AP_POSTING_ALREADY_FINALIZED' in pg_get_functiondef(
    'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure
  )) > 0,
  'AP finalization retry returns the original result only to the original poster'
);

select ok(
  position('v_invoice.approved_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure
  )) > 0
  and position('SUPPLIER_AP_BRANCH_FINANCE_ASSIGNMENT_REQUIRED' in pg_get_functiondef(
    'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure
  )) > 0,
  'AP poster must be independent from invoice approver and hold an active Finance assignment'
);

select * from finish();
rollback;
