begin;
select plan(27);
select ok(to_regprocedure('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)') is not null,
 'atomic employee onboarding RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure),
 'employee onboarding RPC uses SECURITY INVOKER');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%hr_onboard_service_role_required%','service role is enforced');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%raw_app_meta_data->''platform_owner''=''true''::jsonb%','platform owner metadata is verified');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%p_actor_user_id=p_employee_user_id%','self-onboarding is rejected');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%email_confirmed_at is not null%','unconfirmed Auth identity is rejected');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%raw_user_meta_data->>''username''%','Auth username is matched to the requested profile');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%tenant_id=p_tenant_id and status=''active''%','branch is scoped to the requested active tenant');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%v_position.is_head_office%','head-office positions cannot be assigned to a branch');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%when ''branch_manager'' then ''branch_manager''%','branch manager maps to its tenant membership role');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%when ''cashier'' then ''cashier''%','cashier maps to its tenant membership role');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%when ''inventory_controller'' then ''inventory''%','inventory controller maps to inventory role');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%when ''kitchen_staff'' then ''production''%','kitchen staff maps to production role');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%insert into public.tenant_memberships%','tenant membership is provisioned');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%insert into public.branch_assignments%','branch assignment is provisioned');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%insert into public.hr_employee_records%','employee record is provisioned');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%insert into public.hr_employee_lifecycle_events%','hire lifecycle event is appended');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%insert into public.admin_audit_logs%','onboarding audit is appended');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%hr_onboard_idempotency_collision%','idempotency payload collision is rejected');
select unlike(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%update auth.users%','Auth metadata is never updated');
select ok(not has_function_privilege('anon','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'anon cannot execute onboarding RPC');
select ok(not has_function_privilege('authenticated','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'authenticated cannot execute onboarding RPC');
select ok(has_function_privilege('service_role','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'service role can execute onboarding RPC');
select like(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)),
 '%raw_user_meta_data->>''hr_onboarding_idempotency_key''%','Auth identity is bound to the onboarding idempotency key');
select ok(to_regprocedure('public.hr_find_employee_auth_identity(text,text,text)') is not null,
 'exact Auth identity lookup RPC exists');
select ok(not has_function_privilege('anon','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE')
 and not has_function_privilege('authenticated','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE'),
 'client roles cannot look up onboarding Auth identities');
select ok(has_function_privilege('service_role','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE'),
 'service role can resume an exact idempotent Auth identity');
select * from finish();
rollback;
