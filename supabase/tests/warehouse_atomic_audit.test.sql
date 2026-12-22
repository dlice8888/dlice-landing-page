begin;
select plan(12);
select ok(to_regprocedure('public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)') is not null,
  'atomic warehouse create RPC exists');
select ok(not has_function_privilege('anon','public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)','EXECUTE'),
  'anon cannot execute warehouse create RPC');
select ok(not has_function_privilege('authenticated','public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)','EXECUTE'),
  'authenticated cannot execute warehouse create RPC directly');
select ok(has_function_privilege('service_role','public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)','EXECUTE'),
  'service_role can execute warehouse create RPC');
select ok(not (select prosecdef from pg_proc where oid='public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)'::regprocedure),
  'warehouse create RPC remains invoker-security');

insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
 ('c7000000-0000-4000-8000-000000000001','authenticated','authenticated','warehouse-owner@invalid.example','',now(),'{}','{}',now(),now()),
 ('c7000000-0000-4000-8000-000000000002','authenticated','authenticated','warehouse-member@invalid.example','',now(),'{}','{}',now(),now());
insert into public.admin_profiles(user_id,role,display_name)
values
 ('c7000000-0000-4000-8000-000000000001','sales_admin','Warehouse Owner Test'),
 ('c7000000-0000-4000-8000-000000000002','sales_admin','Warehouse Member Test');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values
 ('00000000-0000-4000-8000-000000000002','c7000000-0000-4000-8000-000000000001','tenant_owner','["inventory"]','active'),
 ('00000000-0000-4000-8000-000000000002','c7000000-0000-4000-8000-000000000002','branch_manager','["inventory"]','active');

select set_config('request.jwt.claim.role','service_role',true);
select set_config('request.jwt.claims','{"role":"service_role"}',true);

select is(
  public.erp_create_warehouse_with_audit(
    'c7000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000102',
    'WHTEST-001','Warehouse Audit Test','branch',false
  )->>'audit_recorded',
  'true',
  'creates warehouse and audit event atomically'
);
select ok(exists(
  select 1 from public.warehouses
  where tenant_id='00000000-0000-4000-8000-000000000002'
    and branch_id='00000000-0000-4000-8000-000000000102'
    and code='WHTEST-001'
), 'warehouse tenant is derived from its active branch');
select ok(exists(
  select 1 from public.admin_audit_logs
  where actor_user_id='c7000000-0000-4000-8000-000000000001'
    and action='erp_warehouse_created'
    and entity_type='warehouse'
), 'warehouse creation writes an audit event');

select throws_ok(
  $$select public.erp_create_warehouse_with_audit(
    'c7000000-0000-4000-8000-000000000002',
    '00000000-0000-4000-8000-000000000102',
    'WHTEST-002','Unauthorized Warehouse','branch',false
  )$$,
  '42501','tenant_owner_or_admin_required',
  'branch manager without tenant Owner/Admin role cannot create warehouse'
);
select throws_ok(
  $$select public.erp_create_warehouse_with_audit(
    'c7000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000199',
    'WHTEST-003','Missing Branch Warehouse','branch',false
  )$$,
  '23503','active_branch_not_found',
  'warehouse create rejects missing or inactive branch'
);

create function public.test_fail_warehouse_audit()
returns trigger language plpgsql as $$
begin
  if new.action='erp_warehouse_created' and current_setting('test.fail_warehouse_audit',true)='yes' then
    raise exception 'forced warehouse audit failure';
  end if;
  return new;
end;
$$;
create trigger test_fail_warehouse_audit before insert on public.admin_audit_logs
for each row execute function public.test_fail_warehouse_audit();
select set_config('test.fail_warehouse_audit','yes',true);
select throws_ok(
  $$select public.erp_create_warehouse_with_audit(
    'c7000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000102',
    'WHTEST-ROLLBACK','Rollback Warehouse','branch',false
  )$$,
  'P0001','forced warehouse audit failure',
  'audit failure rolls back warehouse creation'
);
select is((select count(*)::integer from public.warehouses where code='WHTEST-ROLLBACK'),0,
  'no warehouse remains when its audit event fails');
drop trigger test_fail_warehouse_audit on public.admin_audit_logs;
drop function public.test_fail_warehouse_audit();

select * from finish();
rollback;
