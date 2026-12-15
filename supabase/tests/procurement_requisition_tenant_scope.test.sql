begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

select ok((select is_nullable='NO' from information_schema.columns
  where table_schema='public' and table_name='purchase_requisitions' and column_name='tenant_id'),
  'purchase requisitions require tenant_id');
select ok((select is_nullable='NO' from information_schema.columns
  where table_schema='public' and table_name='purchase_requisition_items' and column_name='tenant_id'),
  'requisition items require tenant_id');
select ok(exists(select 1 from pg_constraint where conname='purchase_requisitions_tenant_branch_fk'),
  'requisition tenant and branch are constrained together');
select ok(exists(select 1 from pg_constraint where conname='purchase_requisition_items_tenant_requisition_fk'),
  'requisition items cannot reference another tenant requisition');

select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.purchase_requisitions'::regclass),
  'requisitions enforce RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.purchase_requisition_items'::regclass),
  'requisition items enforce RLS');
select ok(not has_table_privilege('anon','public.purchase_requisitions','SELECT')
  and not has_table_privilege('authenticated','public.purchase_requisitions','SELECT'),
  'clients cannot read requisitions directly');
select ok(not has_table_privilege('service_role','public.purchase_requisitions','INSERT')
  and not has_table_privilege('service_role','public.purchase_requisitions','UPDATE')
  and not has_table_privilege('service_role','public.purchase_requisitions','DELETE'),
  'service role cannot bypass requisition RPCs');
select ok(not has_table_privilege('service_role','public.purchase_requisition_items','INSERT')
  and not has_table_privilege('service_role','public.purchase_requisition_items','UPDATE')
  and not has_table_privilege('service_role','public.purchase_requisition_items','DELETE'),
  'service role cannot bypass requisition item RPCs');

select ok(has_function_privilege('service_role','public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)','EXECUTE')
  and not has_function_privilege('authenticated','public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)','EXECUTE'),
  'actor scope assertion is server-only');
select ok(has_function_privilege('service_role','public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text)','EXECUTE')
  and not has_function_privilege('authenticated','public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text)','EXECUTE'),
  'requisition creation RPC is server-only');
select ok(has_function_privilege('service_role','public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)','EXECUTE')
  and not has_function_privilege('authenticated','public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)','EXECUTE'),
  'requisition transition RPC is server-only');

select ok((select prosecdef from pg_proc where oid='public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text)'::regprocedure),
  'requisition creation runs through controlled definer RPC');
select ok((select prosecdef from pg_proc where oid='public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)'::regprocedure),
  'requisition transition runs through controlled definer RPC');
select ok((select proconfig @> array['search_path=""'] from pg_proc where oid='public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text)'::regprocedure),
  'requisition creation uses empty search_path');
select ok((select proconfig @> array['search_path=""'] from pg_proc where oid='public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)'::regprocedure),
  'requisition transition uses empty search_path');

select ok((select prosrc like '%pos_actor_can_access_branch%' and prosrc like '%PROCUREMENT_REQUISITION_PERMISSION_DENIED%'
  from pg_proc where oid='public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)'::regprocedure),
  'database actor guard verifies branch and tenant permission');
select ok((select prosrc like '%PROCUREMENT_REQUISITION_APPROVAL_SOD_DENIED%' and prosrc like '%PROCUREMENT_REQUISITION_OWNER_APPROVAL_REQUIRED%'
  from pg_proc where oid='public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)'::regprocedure),
  'database actor guard enforces owner approval and segregation of duties');
select ok((select prosrc like '%tenant_inventory_catalog%' and prosrc like '%category_snapshot%'
  from pg_proc where oid='public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)'::regprocedure),
  'PO conversion revalidates tenant item mapping and persists category snapshot');
select ok((select prosrc like '%auth.users%' and prosrc like '%raw_app_meta_data%' and prosrc like '%platform_owner%'
  from pg_proc where oid='public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)'::regprocedure),
  'Platform Owner bypass requires Supabase Auth app_metadata');
select ok((select prosrc like '%admin_profiles%' and prosrc like '%role = ''owner''%' and prosrc like '%is_active = true%'
  from pg_proc where oid='public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)'::regprocedure),
  'Platform Owner bypass requires active Owner profile');
select ok((select prosrc like '%not v_is_platform_owner%' and prosrc like '%pos_actor_can_access_branch%'
  from pg_proc where oid='public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)'::regprocedure),
  'only verified Platform Owner bypasses tenant branch membership scope');

select * from finish();
rollback;
