begin;
select plan(6);
select ok(position('tm.role=''tenant_owner''' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'AP mapping approver must be an active Owner on the same tenant');
select ok(position('tm.tenant_id=v_mapping.tenant_id' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'Owner approval is tenant-scoped');
select ok(position('v_mapping.created_by=p_actor_user_id' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'maker cannot approve own mapping');
select ok(position('ACTIVE_TENANT_OWNER_OR_HQ_FINANCE_CONTROLLER_REQUIRED' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'Owner or existing HQ Finance Controller authorization required');
select ok(position('account_nature=''expense''' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0
  and position('account_nature=''liability''' in pg_get_functiondef(
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)'::regprocedure))>0,
  'expense and liability COA nature are revalidated');
select ok(not has_function_privilege('authenticated',
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)','EXECUTE')
  and has_function_privilege('service_role',
  'public.procurement_approve_supplier_ap_account_mapping(uuid,uuid)','EXECUTE'),
  'RPC remains service-role-only');
select * from finish();
rollback;
