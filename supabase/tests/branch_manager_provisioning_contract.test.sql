begin;
select plan(18);

select ok(
  to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)') is not null,
  'Owner-only existing branch-manager provisioning RPC exists'
);
select ok((
  select p.prosecdef from pg_proc p
  where p.oid = to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')
), 'provisioning RPC is SECURITY DEFINER');
select ok((
  select coalesce(p.proconfig, '{}'::text[]) @> array['search_path=""']::text[]
  from pg_proc p
  where p.oid = to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')
), 'provisioning RPC pins an empty search_path');
select ok(
  not has_function_privilege('anon', to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)'), 'EXECUTE'),
  'anon cannot execute provisioning RPC'
);
select ok(
  not has_function_privilege('authenticated', to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)'), 'EXECUTE'),
  'authenticated cannot execute provisioning RPC'
);
select ok(
  has_function_privilege('service_role', to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)'), 'EXECUTE'),
  'service_role can execute provisioning RPC'
);

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%auth.jwt()%' and body ilike '%service_role_required%' and body ilike '%is distinct from ''service_role''%' from fn),
  'RPC independently verifies the service_role JWT claim');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%ap.role = ''owner''%' and body ilike '%ap.is_active is true%' and body ilike '%platform_owner%' and body ilike '%owner_user.deleted_at is null%' and body ilike '%owner_user.banned_until is null%' from fn),
  'actor must be an active platform Owner');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%from auth.users%' and body ilike '%for update%' and body ilike '%target_auth_identity_not_eligible%' and body ilike '%v_target.raw_app_meta_data%' from fn),
  'target must be an existing eligible Auth identity and cannot be a platform Owner');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%v_branch.status <> ''active''%' and body ilike '%v_tenant.status not in (''active'',''trial'')%' from fn),
  'target branch and tenant must be active');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%from public.branch_inventory bi%' and body ilike '%bi.on_hand > 0%' and body ilike '%branch_with_positive_inventory_required%' from fn),
  'provisioning requires a branch with positive inventory');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%code = ''branch_manager''%' and body ilike '%default_permissions ? ''finance''%' and body ilike '%valid_least_privilege_branch_manager_position_required%' from fn),
  'active Branch Manager position must not include Finance permission');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%exactly_one_active_branch_manager_position_required%' and body ilike '%count(*) from public.job_positions%' from fn),
  'exactly one active Branch Manager job position is allowed');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%v_profile_count%' and body ilike '%v_membership_count%' and body ilike '%v_assignment_count%' and body ilike '%v_membership.role = ''branch_manager''%' and body ilike '%v_assignment_count = 1%' from fn),
  'target profile, tenant membership and branch assignment are uniquely scoped');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%v_profile.role = ''branch_worker''%' and body ilike '%v_membership.permissions = v_position.default_permissions%' and body ilike '%v_assignment.job_position_id = v_position.id%' from fn),
  'provisioned profile and membership use the job-position permission snapshot');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%target_must_be_unprovisioned_for_atomic_branch_manager_setup%' and body ilike '%branch_manager_username_already_exists%' from fn),
  'conflicting pre-existing profile or assignment fails closed');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%insert into public.admin_audit_logs%' and body ilike '%''before''%' and body ilike '%''after''%' from fn),
  'provisioning records before/after state in the admin audit log');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body ilike '%''changed'',false%' and body ilike '%existing_target_operational_state_conflicts_with_provisioning%' from fn),
  'exact already-provisioned state is idempotent; conflicting state is rejected');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body not ilike '%auth.admin.createUser%' and body not ilike '%insert into auth.users%' and body not ilike '%insert into public.tenants%' from fn),
  'RPC does not create Auth users or tenants');
with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text)')) as body
)
select ok((select body not ilike '%update public.admin_profiles%' and body not ilike '%update public.tenant_memberships%' from fn),
  'RPC does not mutate global profile or membership permissions');

select * from finish();
rollback;
