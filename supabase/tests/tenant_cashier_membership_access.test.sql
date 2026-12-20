-- Owner-audited membership downgrade for an already provisioned/accepted cashier identity.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

insert into public.tenants(id,slug,legal_name,status,plan_code,settings)
values ('b5000000-0000-4000-8000-000000000001','cashier-access-test','Cashier Access Test','active','starter','{}');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,email_confirmed_at,created_at,updated_at)
values
 ('b5000000-0000-4000-8000-000000000010','authenticated','authenticated','cashier-access-owner@invalid.example','{"platform_owner":true}','{}',now(),now(),now()),
 ('b5000000-0000-4000-8000-000000000011','authenticated','authenticated','cashier-access-target@invalid.example','{}','{}',now(),now(),now());
insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values
 ('b5000000-0000-4000-8000-000000000010','owner','Cashier Access Owner',true,'["*"]'),
 ('b5000000-0000-4000-8000-000000000011','sales_admin','Cashier Access Target',true,'["orders","finance","staff"]');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values ('b5000000-0000-4000-8000-000000000001','b5000000-0000-4000-8000-000000000011',
 'branch_manager','["orders","finance","staff","pos"]','active');
insert into public.branches(id,tenant_id,code,name,status)
values
 ('b5000000-0000-4000-8000-000000000101','b5000000-0000-4000-8000-000000000001','CASHIER-QA-A','Cashier QA A','active'),
 ('b5000000-0000-4000-8000-000000000102','b5000000-0000-4000-8000-000000000001','CASHIER-QA-B','Cashier QA B','active');

do $$
begin
 if not exists(select 1 from public.job_positions where code='cashier' and is_active=true and default_permissions='["pos"]'::jsonb) then
  insert into public.job_positions(code,title,department,job_description,default_permissions,recommended_headcount_per_branch,is_head_office,is_active)
  values('cashier','Cashier / POS','Sales','Point of sale cashier','["pos"]',2,false,true);
 end if;
end;
$$;

insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by,created_at,updated_at)
select 'b5000000-0000-4000-8000-000000000101','b5000000-0000-4000-8000-000000000011',id,'active',current_date,'b5000000-0000-4000-8000-000000000010',now(),now()
from public.job_positions where code='cashier' limit 1;
insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by,created_at,updated_at)
select 'b5000000-0000-4000-8000-000000000102','b5000000-0000-4000-8000-000000000011',id,'active',current_date,'b5000000-0000-4000-8000-000000000010',now(),now()
from public.job_positions where code='cashier' limit 1;

select set_config('request.jwt.claims','{"role":"service_role"}',true);

select throws_ok(
 $$select public.dlice_set_tenant_cashier_access_atomic(
  'b5000000-0000-4000-8000-000000000010',
  'b5000000-0000-4000-8000-000000000101',
  'b5000000-0000-4000-8000-000000000011'
 )$$,
 '23514','cashier_assignment_not_exclusive_or_invalid',
 'rejects cashier conversion while another active branch assignment remains'
);

update public.branch_assignments
set employment_status='inactive',ends_on=current_date,updated_at=now()
where branch_id='b5000000-0000-4000-8000-000000000102'
  and user_id='b5000000-0000-4000-8000-000000000011';

create temporary table cashier_access_result as
select public.dlice_set_tenant_cashier_access_atomic(
 'b5000000-0000-4000-8000-000000000010',
 'b5000000-0000-4000-8000-000000000101',
 'b5000000-0000-4000-8000-000000000011'
) as result;

select ok((select result->>'changed'='true' from cashier_access_result),
 'Owner transition changes membership and profile to cashier/POS');
select is((select role from public.tenant_memberships where user_id='b5000000-0000-4000-8000-000000000011' and tenant_id='b5000000-0000-4000-8000-000000000001'),
 'cashier','tenant membership role becomes cashier');
select is((select permissions from public.tenant_memberships where user_id='b5000000-0000-4000-8000-000000000011' and tenant_id='b5000000-0000-4000-8000-000000000001'),
 '["pos"]'::jsonb,'tenant membership permissions are restricted to POS');
select is((select role from public.admin_profiles where user_id='b5000000-0000-4000-8000-000000000011'),
 'branch_worker','global profile role becomes Branch Worker');
select is((select permissions from public.admin_profiles where user_id='b5000000-0000-4000-8000-000000000011'),
 '["pos"]'::jsonb,'global profile permissions are restricted to POS');
select is((select count(*)::integer from public.branch_assignments where user_id='b5000000-0000-4000-8000-000000000011' and employment_status='active' and starts_on<=current_date and (ends_on is null or ends_on>=current_date)),
 1,'target has exactly one active branch assignment');
select ok(exists(select 1 from public.admin_audit_logs where actor_user_id='b5000000-0000-4000-8000-000000000010' and action='tenant_membership_cashier_access_updated'),
 'membership access transition writes an audit event');
select is((public.dlice_set_tenant_cashier_access_atomic(
 'b5000000-0000-4000-8000-000000000010',
 'b5000000-0000-4000-8000-000000000101',
 'b5000000-0000-4000-8000-000000000011'
)->>'changed'),'false','replay is idempotent and does not repeat the access transition');
select is((select count(*)::integer from public.admin_audit_logs
 where actor_user_id='b5000000-0000-4000-8000-000000000010'
   and action='tenant_membership_cashier_access_verified'
   and metadata->>'target_user_id'='b5000000-0000-4000-8000-000000000011'
   and metadata->>'tenant_id'='b5000000-0000-4000-8000-000000000001'
   and metadata->>'branch_id'='b5000000-0000-4000-8000-000000000101'),1,
 'idempotent Owner re-attestation writes a distinct verification audit event');
select ok(exists(select 1 from public.admin_audit_logs
 where actor_user_id='b5000000-0000-4000-8000-000000000010'
   and action='tenant_membership_cashier_access_verified'
   and metadata->>'verification_only'='true'
   and metadata->>'role'='cashier'
   and metadata->'permissions'='["pos"]'::jsonb),
 'verification event records the already-correct state without claiming a permission change');
select throws_ok(
 $$select public.dlice_set_tenant_cashier_access_atomic(
  'b5000000-0000-4000-8000-000000000011',
  'b5000000-0000-4000-8000-000000000101',
  'b5000000-0000-4000-8000-000000000011'
 )$$,
 '42501','platform_owner_required',
 'non-Owner actor cannot change tenant membership access'
);

select * from finish();
rollback;
