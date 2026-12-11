begin;
select plan(28);

select has_table('public','finance_chart_of_accounts','tenant-scoped COA table exists');
select has_function('public','finance_create_chart_of_account',array['uuid','text','text','text','boolean','uuid'],
  'tenant-owner COA creation RPC exists');
select ok((select relrowsecurity from pg_class where oid='public.finance_chart_of_accounts'::regclass),
  'COA RLS enabled');
select ok(not has_table_privilege('anon','public.finance_chart_of_accounts','SELECT'),
  'anon cannot read COA directly');
select ok(not has_table_privilege('authenticated','public.finance_chart_of_accounts','SELECT'),
  'authenticated cannot read COA directly');
select ok(has_table_privilege('service_role','public.finance_chart_of_accounts','SELECT'),
  'service role can read COA');
select ok(not has_function_privilege('authenticated',
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)','EXECUTE'),
  'authenticated cannot execute COA creation RPC directly');
select ok(not has_function_privilege('anon',
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)','EXECUTE'),
  'anon cannot create COA');
select ok(has_function_privilege('service_role',
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)','EXECUTE'),
  'service role can invoke the guarded Owner-only COA RPC');

select ok(exists(select 1 from pg_constraint
  where conrelid='public.finance_journal_entries'::regclass
    and conname='finance_journal_entries_tenant_debit_account_fk'),
  'journal debit account has composite tenant-scoped FK');
select ok(exists(select 1 from pg_constraint
  where conrelid='public.finance_journal_entries'::regclass
    and conname='finance_journal_entries_tenant_credit_account_fk'),
  'journal credit account has composite tenant-scoped FK');
select ok(exists(select 1 from pg_constraint
  where conrelid='public.finance_journal_entries'::regclass
    and conname='finance_journal_entries_ap_coa_required_check'),
  'procurement AP journal rows require tenant and both account references');
select ok(exists(select 1 from pg_constraint
  where conrelid='public.procurement_ap_finance_account_mappings'::regclass
    and conname='procurement_ap_mapping_tenant_expense_coa_fk'),
  'AP expense mapping is tenant-scoped by composite FK');
select ok(exists(select 1 from pg_constraint
  where conrelid='public.procurement_ap_finance_account_mappings'::regclass
    and conname='procurement_ap_mapping_tenant_payable_coa_fk'),
  'AP payable mapping is tenant-scoped by composite FK');
select ok(exists(select 1 from pg_constraint
  where conrelid='public.procurement_ap_finance_account_mappings'::regclass
    and conname='procurement_ap_mapping_approved_coa_required_check'),
  'approved AP mapping requires both authoritative COA references');

select ok(position('account_nature=''expense''' in pg_get_functiondef(
  'public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)'::regprocedure))>0,
  'AP debit mapping requires active postable expense nature');
select ok(position('account_nature=''liability''' in pg_get_functiondef(
  'public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)'::regprocedure))>0,
  'AP credit mapping requires active postable liability nature');
select ok(position('v_debit.id,v_credit.id' in pg_get_functiondef(
  'public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)'::regprocedure))>0,
  'AP journal persists authoritative COA IDs');
select ok(position('TENANT_OWNER_REQUIRED_FOR_CHART_OF_ACCOUNTS' in pg_get_functiondef(
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)'::regprocedure))>0,
  'COA creation enforces active tenant Owner membership');
select ok(position('auth.jwt()->>''role''' in pg_get_functiondef(
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)'::regprocedure))>0
  and position('p_actor_user_id' in pg_get_functiondef(
  'public.finance_create_chart_of_account(uuid,text,text,text,boolean,uuid)'::regprocedure))>0,
  'COA RPC is service-role-only and receives Auth UID from trusted Edge Function');

select ok(position('e.tenant_id=v_posting.tenant_id' in pg_get_functiondef(
  'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure))>0,
  'AP finalization reconciles the journal tenant with the posting tenant');
select ok(position('credit.account_nature=''liability''' in pg_get_functiondef(
  'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure))>0
  and position('debit.account_nature=''expense''' in pg_get_functiondef(
  'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure))>0,
  'AP finalization revalidates both account natures and active postable COA at posting time');
\nselect ok(position('v_mapping.inventory_expense_account is distinct from v_debit.account_code' in pg_get_functiondef(
  'public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)'::regprocedure))>0
  and position('v_mapping.accounts_payable_account is distinct from v_credit.account_code' in pg_get_functiondef(
  'public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid)'::regprocedure))>0,
  'AP preparation rejects stale account-code snapshots in the mapping');
select ok(position('m.inventory_expense_account_id=debit.id' in pg_get_functiondef(
  'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure))>0
  and position('m.accounts_payable_account_id=credit.id' in pg_get_functiondef(
  'public.procurement_finalize_supplier_ap_journal(uuid,uuid)'::regprocedure))>0,
  'AP finalization requires the current approved branch mapping to retain both COA IDs');
\nselect has_function('public','procurement_create_supplier_ap_account_mapping',array['uuid','uuid','uuid','uuid','uuid'],
  'service-role AP mapping creation RPC exists');
select has_function('public','procurement_approve_supplier_ap_account_mapping',array['uuid','uuid'],
  'service-role independent AP mapping approval RPC exists');
select ok(position('jp.code=''finance_controller''' in pg_get_functiondef(
  'public.procurement_create_supplier_ap_account_mapping(uuid,uuid,uuid,uuid,uuid)'::regprocedure))>0
  and position('hq.code=''DLC-HQ''' in pg_get_functiondef(
  'public.procurement_create_supplier_ap_account_mapping(uuid,uuid,uuid,uuid,uuid)'::regprocedure))>0,
  'AP mapping creation requires an active HQ Finance Controller assignment');
select ok(position('v_mapping.created_by=p_actor_user_id' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0
  and position('INDEPENDENT_SUPPLIER_AP_MAPPING_APPROVER_REQUIRED' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'AP mapping approval enforces maker-checker separation');
\nselect * from finish();
rollback;
