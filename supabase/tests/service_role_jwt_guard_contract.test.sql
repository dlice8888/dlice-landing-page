BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(75);

SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure)) > 0, 'dlice_bootstrap_initial_owner checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure)) = 0, 'dlice_bootstrap_initial_owner has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_bootstrap_initial_owner denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_bootstrap_initial_owner denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_bootstrap_initial_owner grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_bootstrap_initial_owner(uuid,text)'::regprocedure), 'dlice_bootstrap_initial_owner is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure)) > 0, 'dlice_create_tenant_with_owner checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure)) = 0, 'dlice_create_tenant_with_owner has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_with_owner denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_with_owner denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_with_owner grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_create_tenant_with_owner(uuid,text,text,text)'::regprocedure), 'dlice_create_tenant_with_owner is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure)) > 0, 'dlice_manage_branch_checklist checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure)) = 0, 'dlice_manage_branch_checklist has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure, 'EXECUTE'), 'dlice_manage_branch_checklist denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure, 'EXECUTE'), 'dlice_manage_branch_checklist denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure, 'EXECUTE'), 'dlice_manage_branch_checklist grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_manage_branch_checklist(text,uuid,uuid,date,text,jsonb,uuid,text,text,text,integer)'::regprocedure), 'dlice_manage_branch_checklist is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure)) > 0, 'dlice_update_admin_permissions_audited checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure)) = 0, 'dlice_update_admin_permissions_audited has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_permissions_audited denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_permissions_audited denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_permissions_audited grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_update_admin_permissions_audited(uuid,uuid,jsonb)'::regprocedure), 'dlice_update_admin_permissions_audited is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure)) > 0, 'dlice_create_tenant_invite_atomic checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure)) = 0, 'dlice_create_tenant_invite_atomic has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_invite_atomic denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_invite_atomic denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure, 'EXECUTE'), 'dlice_create_tenant_invite_atomic grants service_role EXECUTE');
SELECT ok((SELECT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_create_tenant_invite_atomic(uuid,uuid,text,text,text,timestamptz)'::regprocedure), 'dlice_create_tenant_invite_atomic is SECURITY DEFINER with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure)) > 0, 'dlice_accept_tenant_invite_atomic checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure)) = 0, 'dlice_accept_tenant_invite_atomic has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure, 'EXECUTE'), 'dlice_accept_tenant_invite_atomic denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure, 'EXECUTE'), 'dlice_accept_tenant_invite_atomic denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure, 'EXECUTE'), 'dlice_accept_tenant_invite_atomic grants service_role EXECUTE');
SELECT ok((SELECT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_accept_tenant_invite_atomic(uuid,text,text)'::regprocedure), 'dlice_accept_tenant_invite_atomic is SECURITY DEFINER with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure)) > 0, 'dlice_create_admin_profile_audited checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure)) = 0, 'dlice_create_admin_profile_audited has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_create_admin_profile_audited denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_create_admin_profile_audited denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure, 'EXECUTE'), 'dlice_create_admin_profile_audited grants service_role EXECUTE');
SELECT ok((SELECT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure), 'dlice_create_admin_profile_audited is SECURITY DEFINER with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure)) > 0, 'dlice_update_admin_profile_role_audited checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure)) = 0, 'dlice_update_admin_profile_role_audited has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_profile_role_audited denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_profile_role_audited denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure, 'EXECUTE'), 'dlice_update_admin_profile_role_audited grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_update_admin_profile_role_audited(uuid,uuid,text)'::regprocedure), 'dlice_update_admin_profile_role_audited is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure)) > 0, 'dlice_set_admin_profile_active_audited checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure)) = 0, 'dlice_set_admin_profile_active_audited has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure, 'EXECUTE'), 'dlice_set_admin_profile_active_audited denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure, 'EXECUTE'), 'dlice_set_admin_profile_active_audited denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure, 'EXECUTE'), 'dlice_set_admin_profile_active_audited grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_set_admin_profile_active_audited(uuid,uuid,boolean)'::regprocedure), 'dlice_set_admin_profile_active_audited is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure)) > 0, 'dlice_begin_admin_password_reset_audit checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure)) = 0, 'dlice_begin_admin_password_reset_audit has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure, 'EXECUTE'), 'dlice_begin_admin_password_reset_audit denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure, 'EXECUTE'), 'dlice_begin_admin_password_reset_audit denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure, 'EXECUTE'), 'dlice_begin_admin_password_reset_audit grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_begin_admin_password_reset_audit(uuid,uuid)'::regprocedure), 'dlice_begin_admin_password_reset_audit is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure)) > 0, 'dlice_finish_admin_password_reset_audit checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure)) = 0, 'dlice_finish_admin_password_reset_audit has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure, 'EXECUTE'), 'dlice_finish_admin_password_reset_audit denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure, 'EXECUTE'), 'dlice_finish_admin_password_reset_audit denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure, 'EXECUTE'), 'dlice_finish_admin_password_reset_audit grants service_role EXECUTE');
SELECT ok((SELECT NOT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_finish_admin_password_reset_audit(uuid,uuid,boolean,text)'::regprocedure), 'dlice_finish_admin_password_reset_audit is invoker with pinned search_path');
SELECT ok(position('auth.jwt()' in pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)) > 0, 'dlice_save_branch_assignment_audited checks JWT role claim');
SELECT ok(position('auth.role()' in pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)) = 0, 'dlice_save_branch_assignment_audited has no deprecated auth.role helper');
SELECT ok(NOT has_function_privilege('anon', 'public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure, 'EXECUTE'), 'dlice_save_branch_assignment_audited denies anon EXECUTE');
SELECT ok(NOT has_function_privilege('authenticated', 'public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure, 'EXECUTE'), 'dlice_save_branch_assignment_audited denies authenticated EXECUTE');
SELECT ok(has_function_privilege('service_role', 'public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure, 'EXECUTE'), 'dlice_save_branch_assignment_audited grants service_role EXECUTE');
SELECT ok((SELECT prosecdef AND proconfig IS NOT NULL FROM pg_proc WHERE oid = 'public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure), 'dlice_save_branch_assignment_audited is SECURITY DEFINER with pinned search_path');

SELECT ok(
  position('raw_app_meta_data->''platform_owner'' = ''true''::jsonb' in
    pg_get_functiondef('public.dlice_create_admin_profile_audited(uuid,uuid,text,text,jsonb)'::regprocedure)) > 0,
  'admin profile creation requires JSON boolean Platform Owner metadata'
);
SELECT ok(
  position('raw_app_meta_data' in lower(
    pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)
  )) > 0
  AND position('platform_owner' in lower(
    pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)
  )) > 0
  AND position(chr(39) || 'true' || chr(39) || '::jsonb' in lower(
    pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)
  )) > 0,
  'branch assignment requires JSON boolean Platform Owner metadata'
);
SELECT ok(
  position('ap.is_active is true' in lower(
    pg_get_functiondef('public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)'::regprocedure)
  )) > 0,
  'branch assignment requires an active Platform Owner profile'
);

SELECT * FROM finish();
ROLLBACK;
