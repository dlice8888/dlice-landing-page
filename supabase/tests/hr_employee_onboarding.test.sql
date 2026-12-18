begin;
select plan(55);
select ok(to_regprocedure('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)') is not null,
 'atomic employee onboarding RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure),
 'employee onboarding RPC uses SECURITY INVOKER');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%hr_onboard_service_role_required%', 'service role is enforced');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%raw_app_meta_data->''platform_owner''=''true''::jsonb%', 'platform owner metadata is verified');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%p_actor_user_id=p_employee_user_id%', 'self-onboarding is rejected');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%email_confirmed_at is not null%', 'unconfirmed Auth identity is rejected');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%raw_user_meta_data->>''username''%', 'Auth username is matched to the requested profile');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%tenant_id=p_tenant_id and status=''active''%', 'branch is scoped to the requested active tenant');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%v_position.is_head_office%', 'head-office positions cannot be assigned to a branch');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%when ''branch_manager'' then ''branch_manager''%', 'branch manager maps to its tenant membership role');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%when ''cashier'' then ''cashier''%', 'cashier maps to its tenant membership role');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%when ''inventory_controller'' then ''inventory''%', 'inventory controller maps to inventory role');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%when ''kitchen_staff'' then ''production''%', 'kitchen staff maps to production role');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.tenant_memberships%', 'tenant membership is provisioned');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.branch_assignments%', 'branch assignment is provisioned');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.hr_employee_records%', 'employee record is provisioned');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.hr_employee_lifecycle_events%', 'hire lifecycle event is appended');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.admin_audit_logs%', 'onboarding audit is appended');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%hr_onboard_idempotency_collision%', 'idempotency payload collision is rejected');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) not like '%update auth.users%', 'Auth metadata is never updated');
select ok(not has_function_privilege('anon','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'anon cannot execute onboarding RPC');
select ok(not has_function_privilege('authenticated','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'authenticated cannot execute onboarding RPC');
select ok(has_function_privilege('service_role','public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'service role can execute onboarding RPC');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%raw_user_meta_data->>''hr_onboarding_idempotency_key''%', 'Auth identity is bound to the onboarding idempotency key');
select ok(to_regprocedure('public.hr_find_employee_auth_identity(text,text,text)') is not null,
 'exact Auth identity lookup RPC exists');
select ok(not has_function_privilege('anon','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE')
 and not has_function_privilege('authenticated','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE'),
 'client roles cannot look up onboarding Auth identities');
select ok(has_function_privilege('service_role','public.hr_find_employee_auth_identity(text,text,text)','EXECUTE'),
 'service role can resume an exact idempotent Auth identity');
select ok(not has_table_privilege('service_role','auth.users','SELECT'),
 'service_role has no table-wide Auth user SELECT grant');
select ok(has_column_privilege('service_role','auth.users','id','SELECT'),
 'service_role can read Auth user id');
select ok(has_column_privilege('service_role','auth.users','email','SELECT'),
 'service_role can read Auth email');
select ok(has_column_privilege('service_role','auth.users','email_confirmed_at','SELECT'),
 'service_role can read Auth email confirmation state');
select ok(has_column_privilege('service_role','auth.users','raw_app_meta_data','SELECT'),
 'service_role can read Auth app metadata for platform-owner checks');
select ok(has_column_privilege('service_role','auth.users','raw_user_meta_data','SELECT'),
 'service_role can read Auth user metadata for onboarding idempotency');
select ok(not has_column_privilege('anon','auth.users','id','SELECT'),
 'anon cannot read Auth user ids');
select ok(not has_column_privilege('authenticated','auth.users','id','SELECT'),
 'authenticated cannot read Auth user ids');
select ok(not has_column_privilege('service_role','auth.users','encrypted_password','SELECT')
 and not has_column_privilege('service_role','auth.users','phone','SELECT')
 and not has_column_privilege('service_role','auth.users','phone_confirmed_at','SELECT')
 and not has_column_privilege('service_role','auth.users','last_sign_in_at','SELECT'),
 'service_role cannot read unrelated sensitive Auth user columns');
select ok(to_regprocedure('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)') is not null,
 'dedicated HQ Finance Controller onboarding RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure),
 'HQ Finance Controller onboarding RPC uses SECURITY INVOKER');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%hr_finance_onboard_service_role_required%',
 'HQ onboarding requires service_role');
select ok(regexp_replace(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)), '\s+', '', 'g') like '%raw_app_meta_data->''platform_owner''=''true''::jsonb%',
 'HQ onboarding verifies Platform Owner metadata');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%slug = ''dlice-default''%',
 'HQ onboarding is restricted to the canonical standard tenant');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%code = ''dlc-hq''%',
 'HQ onboarding is restricted to DLC-HQ branch');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%code = ''finance_controller''%' and lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%is_head_office = true%',
 'HQ onboarding accepts only the active head-office Finance Controller position');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%v_permissions <> ''["finance","reports","audit"]''::jsonb%',
 'Finance Controller permissions are exactly finance, reports and audit');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%hr_finance_onboard_hq_finance_controller_already_assigned%',
 'duplicate active HQ Finance Controller assignment is rejected');
select ok(regexp_replace(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)), '\s+', '', 'g') like '%values(p_tenant_id,p_employee_user_id,''finance'',v_permissions,''active''%',
 'Finance Controller receives finance membership with job-position permissions');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.hr_employee_lifecycle_events%' and lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%insert into public.admin_audit_logs%',
 'HQ onboarding appends lifecycle and audit records');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) like '%hr_finance_onboard_idempotency_collision%',
 'HQ onboarding rejects idempotency payload collisions');
select ok(not has_function_privilege('anon','public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'anon cannot execute HQ Finance Controller onboarding');
select ok(not has_function_privilege('authenticated','public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'authenticated cannot execute HQ Finance Controller onboarding');
select ok(has_function_privilege('service_role','public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)','EXECUTE'),
 'service_role can execute HQ Finance Controller onboarding');
select ok(lower(pg_get_functiondef('public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) not like '%update auth.users%',
 'HQ onboarding RPC never updates Auth metadata');
select ok(position('whereuser_id=p_employee_user_id)thenraiseexceptionusingerrcode=''23505'',message=''hr_onboard_membership_already_exists''' in regexp_replace(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)), '\s+', '', 'g')) > 0,
 'branch HR onboarding rejects any existing tenant membership, not only target-tenant membership');
select ok(regexp_replace(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)), '\s+', '', 'g') like '%frompublic.branch_assignmentsbawhereba.user_id=p_employee_user_idandba.employment_status=''active''%',
 'branch HR onboarding rejects effective active assignments across all tenants');
select ok(lower(pg_get_functiondef('public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)'::regprocedure)) not like '%join public.branches b on b.id=ba.branch_id where b.tenant_id=p_tenant_id and ba.user_id=p_employee_user_id%',
 'branch HR onboarding no longer scopes the assignment conflict check to the target tenant');
set local role service_role;
do $auth_column_access$
begin
  perform id, email, email_confirmed_at, raw_app_meta_data, raw_user_meta_data
  from auth.users
  limit 0;
end
$auth_column_access$;
do $auth_sensitive_column_deny$
begin
  begin
    perform encrypted_password from auth.users limit 0;
    raise exception 'service_role unexpectedly read encrypted_password';
  exception when insufficient_privilege then
    null;
  end;
end
$auth_sensitive_column_deny$;
reset role;
select * from finish();
rollback;
