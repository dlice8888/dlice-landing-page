begin;
select plan(16);

select ok(
  to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)') is not null,
  'audited branch-manager profile activation RPC exists'
);

select ok((
  select p.prosecdef
  from pg_proc p
  where p.oid = to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')
), 'activation RPC is SECURITY DEFINER');

select ok((
  select coalesce(p.proconfig, '{}'::text[]) @> array['search_path=""']::text[]
  from pg_proc p
  where p.oid = to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')
), 'activation RPC pins an empty search_path');

select ok(
  not has_function_privilege('anon', to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)'), 'EXECUTE'),
  'anon cannot execute activation RPC'
);

select ok(
  not has_function_privilege('authenticated', to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)'), 'EXECUTE'),
  'authenticated cannot execute activation RPC'
);

select ok(
  has_function_privilege('service_role', to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)'), 'EXECUTE'),
  'service_role can execute activation RPC'
);

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%auth.jwt()%' and body ilike '%is distinct from ''service_role''%' and body ilike '%service_role_required%' from fn),
  'RPC independently verifies the service_role JWT claim');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%v_actor_role <> ''owner''%' and body ilike '%v_actor_active is not true%' and body ilike '%v_actor_platform_owner is distinct from ''true''::jsonb%' from fn),
  'actor must be active Owner with boolean platform_owner app metadata');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%confirmed_at%' and body ilike '%v_target_platform_owner = ''true''::jsonb%' from fn),
  'target must be an existing confirmed non-owner identity');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%v_branch_code <> ''QA-TENANT-B''%' and body ilike '%v_branch_status <> ''active''%' and body ilike '%v_tenant_status not in (''active'', ''trial'')%' from fn),
  'activation is restricted to the active QA Tenant B branch and tenant');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%v_active_membership_count <> 1%' and body ilike '%v_matching_membership_count <> 1%' and body ilike '%tm.role = ''branch_manager''%' from fn),
  'target must have exactly one active branch-manager tenant membership');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%v_active_assignment_count <> 1%' and body ilike '%v_matching_assignment_count <> 1%' and body ilike '%jp.code = ''branch_manager''%' from fn),
  'target must have exactly one active assignment to the matching branch');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%existing_target_profile_required%' and body ilike '%v_previous_role = ''owner''%' from fn),
  'activation requires an existing non-owner admin profile');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%set role = ''sales_admin'', is_active = true%' from fn),
  'activation changes only role and active state');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body ilike '%insert into public.admin_audit_logs%' and body ilike '%previous_role%' and body ilike '%previous_is_active%' and body ilike '%next_role%' and body ilike '%next_is_active%' from fn),
  'activation records before/after state in the admin audit log');

with fn as (
  select pg_get_functiondef(to_regprocedure('public.dlice_activate_branch_manager_sales_admin_audited(uuid,uuid,uuid,uuid)')) as body
)
select ok((select body not ilike '%set permissions%' and body not ilike '%permissions =%' from fn),
  'activation does not mutate global profile permissions');

select * from finish();
rollback;
