-- Tenant-scoped permission grant/revoke and strict Owner identity regression tests.
begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

insert into public.tenants(id,slug,legal_name,status,plan_code,settings)
values ('c6000000-0000-4000-8000-000000000001','tenant-permission-test','Tenant Permission Test','active','starter','{}');

insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,email_confirmed_at,created_at,updated_at)
values
 ('c6000000-0000-4000-8000-000000000010','authenticated','authenticated','perm-owner@invalid.example','{"platform_owner":true}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000011','authenticated','authenticated','perm-target@invalid.example','{}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000012','authenticated','authenticated','perm-last-admin@invalid.example','{}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000013','authenticated','authenticated','perm-inactive-owner@invalid.example','{"platform_owner":true}','{}',now(),now(),now()),
 ('c6000000-0000-4000-8000-000000000014','authenticated','authenticated','perm-string-owner@invalid.example','{"platform_owner":"true"}','{}',now(),now(),now());

insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values
 ('c6000000-0000-4000-8000-000000000010','owner','Permission Test Owner',true,'["*"]'),
 ('c6000000-0000-4000-8000-000000000011','sales_admin','Permission Test Target',true,'[]'),
 ('c6000000-0000-4000-8000-000000000012','sales_admin','Last Tenant Admin',true,'[]'),
 ('c6000000-0000-4000-8000-000000000013','owner','Inactive Owner',false,'["*"]'),
 ('c6000000-0000-4000-8000-000000000014','owner','String Metadata Owner',true,'["*"]');

insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values
 ('c6000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000011','branch_manager','[]','active'),
 ('c6000000-0000-4000-8000-000000000001','c6000000-0000-4000-8000-000000000012','tenant_admin','["finance"]','active');

insert into public.branches(id,tenant_id,code,name,status)
values ('c6000000-0000-4000-8000-000000000101','c6000000-0000-4000-8000-000000000001','PERM-QA','Permission QA','active');

insert into public.job_positions(code,title,department,job_description,default_permissions,recommended_headcount_per_branch,is_head_office,is_active)
values ('permission-test-cashier','Permission Test Cashier','Sales','Test-only cashier position','["pos"]',1,false,true);

insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by,created_at,updated_at)
select 'c6000000-0000-4000-8000-000000000101','c6000000-0000-4000-8000-000000000011',id,'active',current_date,'c6000000-0000-4000-8000-000000000010',now(),now()
from public.job_positions where code='permission-test-cashier';

select set_config('request.jwt.claims','{"role":"service_role"}',true);

select is(
 (public.dlice_set_tenant_member_permissions_audited(
  'c6000000-0000-4000-8000-000000000010',
  'c6000000-0000-4000-8000-000000000001',
  'c6000000-0000-4000-8000-000000000011',
  '["finance","finance"]'::jsonb
 )->>'changed'),
 'true',
 'Owner grants deduplicated tenant-scoped Finance permission'
);
select is(
 (select permissions from public.tenant_memberships
  where tenant_id='c6000000-0000-4000-8000-000000000001'
    and user_id='c6000000-0000-4000-8000-000000000011'),
 '["finance"]'::jsonb,
 'Grant updates only the selected tenant membership'
);
select ok(exists(
 select 1 from public.admin_audit_logs
 where actor_user_id='c6000000-0000-4000-8000-000000000010'
   and action='tenant_member_permissions_updated'
   and entity_id='c6000000-0000-4000-8000-000000000001:c6000000-0000-4000-8000-000000000011'
), 'Permission grant writes an audit event');
select is(
 (public.dlice_set_tenant_member_permissions_audited(
  'c6000000-0000-4000-8000-000000000010',
  'c6000000-0000-4000-8000-000000000001',
  'c6000000-0000-4000-8000-000000000011',
  '["finance"]'::jsonb
 )->>'changed'),
 'false',
 'Permission grant replay is idempotent'
);
select throws_ok(
 'select public.dlice_set_tenant_member_permissions_audited(''c6000000-0000-4000-8000-000000000010''::uuid,''c6000000-0000-4000-8000-000000000001''::uuid,''c6000000-0000-4000-8000-000000000011''::uuid,''["*"]''::jsonb)',
 '22023','invalid_permissions',
 'Wildcard permission grants are rejected'
);
select throws_ok(
 'select public.dlice_set_tenant_member_permissions_audited(''c6000000-0000-4000-8000-000000000010''::uuid,''c6000000-0000-4000-8000-000000000001''::uuid,''c6000000-0000-4000-8000-000000000011''::uuid,''{"finance":true}''::jsonb)',
 '22023','invalid_permissions',
 'Non-array permission payloads are rejected'
);
select throws_ok(
 'select public.dlice_set_tenant_member_permissions_audited(''c6000000-0000-4000-8000-000000000011''::uuid,''c6000000-0000-4000-8000-000000000001''::uuid,''c6000000-0000-4000-8000-000000000011''::uuid,''["pos"]''::jsonb)',
 '42501','platform_owner_required',
 'Non-Owner cannot grant tenant permissions'
);

select is(
 (public.dlice_revoke_tenant_membership_audited(
  'c6000000-0000-4000-8000-000000000010',
  'c6000000-0000-4000-8000-000000000001',
  'c6000000-0000-4000-8000-000000000011',
  'QA fixture membership cleanup'
 )->>'changed'),
 'true',
 'Owner revokes membership and retires branch assignment atomically'
);
select is(
 (select status from public.tenant_memberships
  where tenant_id='c6000000-0000-4000-8000-000000000001'
    and user_id='c6000000-0000-4000-8000-000000000011'),
 'revoked',
 'Revocation changes only the selected tenant membership status'
);
select is(
 (select permissions from public.tenant_memberships
  where tenant_id='c6000000-0000-4000-8000-000000000001'
    and user_id='c6000000-0000-4000-8000-000000000011'),
 '[]'::jsonb,
 'Revocation clears tenant-scoped permissions'
);
select is(
 (select count(*)::integer from public.branch_assignments
  where user_id='c6000000-0000-4000-8000-000000000011'
    and branch_id='c6000000-0000-4000-8000-000000000101'
    and employment_status in ('active','on_leave')),
 0,
 'Revocation retires assignments only in the revoked tenant'
);
select ok(exists(
 select 1 from public.admin_audit_logs
 where actor_user_id='c6000000-0000-4000-8000-000000000010'
   and action='tenant_membership_revoked'
   and entity_id='c6000000-0000-4000-8000-000000000001:c6000000-0000-4000-8000-000000000011'
), 'Membership revocation writes an audit event');
select is(
 (public.dlice_revoke_tenant_membership_audited(
  'c6000000-0000-4000-8000-000000000010',
  'c6000000-0000-4000-8000-000000000001',
  'c6000000-0000-4000-8000-000000000011',
  'QA fixture membership cleanup'
 )->>'changed'),
 'false',
 'Membership revocation replay is idempotent'
);
select throws_ok(
 'select public.dlice_revoke_tenant_membership_audited(''c6000000-0000-4000-8000-000000000010''::uuid,''c6000000-0000-4000-8000-000000000001''::uuid,''c6000000-0000-4000-8000-000000000012''::uuid,''Attempt to revoke sole admin'')',
 '23514','cannot_revoke_last_tenant_admin',
 'Last active tenant Owner/Admin cannot be revoked'
);

select throws_ok(
 'select public.dlice_save_branch_assignment_audited(''c6000000-0000-4000-8000-000000000013''::uuid,''c6000000-0000-4000-8000-000000000101''::uuid,''c6000000-0000-4000-8000-000000000011''::uuid,(select id from public.job_positions where code=''permission-test-cashier''),''active'',current_date,null)',
 '42501','platform_owner_required',
 'Inactive platform Owner cannot create branch assignments'
);
select throws_ok(
 'select public.dlice_save_branch_assignment_audited(''c6000000-0000-4000-8000-000000000014''::uuid,''c6000000-0000-4000-8000-000000000101''::uuid,''c6000000-0000-4000-8000-000000000011''::uuid,(select id from public.job_positions where code=''permission-test-cashier''),''active'',current_date,null)',
 '42501','platform_owner_required',
 'String platform_owner claim is not accepted as JSON boolean true'
);

select is(
 has_function_privilege('authenticated','public.dlice_set_tenant_member_permissions_audited(uuid,uuid,uuid,jsonb)','EXECUTE'),
 false,
 'Authenticated role cannot execute membership permission grant'
);
select is(
 has_function_privilege('service_role','public.dlice_revoke_tenant_membership_audited(uuid,uuid,uuid,text)','EXECUTE'),
 true,
 'Service role can execute audited membership revocation'
);

select * from finish();
rollback;
