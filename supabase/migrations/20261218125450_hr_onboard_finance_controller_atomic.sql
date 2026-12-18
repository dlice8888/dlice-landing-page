-- Dedicated, least-privilege onboarding for the single HQ Finance Controller job.
-- Branch employee onboarding intentionally rejects head-office positions; this
-- RPC is separately scoped to dlice-default / DLC-HQ / finance_controller.
-- Auth user creation and metadata preparation remain in the audited Edge Function.
begin;

create or replace function public.hr_onboard_finance_controller_atomic(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_actor_user_id uuid,
  p_employee_user_id uuid,
  p_username text,
  p_display_name text,
  p_employee_number text,
  p_job_position_id uuid,
  p_hired_on date,
  p_idempotency_key text
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_tenant public.tenants%rowtype;
  v_branch public.branches%rowtype;
  v_position public.job_positions%rowtype;
  v_auth_email text;
  v_auth_username text;
  v_auth_idempotency_key text;
  v_auth_app_metadata jsonb;
  v_profile public.admin_profiles%rowtype;
  v_membership public.tenant_memberships%rowtype;
  v_assignment public.branch_assignments%rowtype;
  v_employee public.hr_employee_records%rowtype;
  v_event public.hr_employee_lifecycle_events%rowtype;
  v_permissions jsonb;
begin
  if coalesce(auth.jwt()->>'role', '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_SERVICE_ROLE_REQUIRED';
  end if;

  if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null
    or p_employee_user_id is null or p_actor_user_id = p_employee_user_id
    or p_job_position_id is null or p_hired_on is null or p_hired_on > current_date
    or p_username is null or p_username !~ '^[A-Za-z0-9._-]{3,32}$'
    or p_display_name is null or length(btrim(p_display_name)) not between 1 and 120
    or p_employee_number is null or length(btrim(p_employee_number)) not between 1 and 80
    or p_idempotency_key is null or length(p_idempotency_key) not between 8 and 120 then
    raise exception using errcode = '22023', message = 'HR_FINANCE_ONBOARD_INPUT_INVALID';
  end if;

  if not exists (
    select 1
    from public.admin_profiles ap
    join auth.users au on au.id = ap.user_id
    where ap.user_id = p_actor_user_id
      and ap.role = 'owner'
      and ap.is_active = true
      and au.raw_app_meta_data->'platform_owner' = 'true'::jsonb
  ) then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_PLATFORM_OWNER_REQUIRED';
  end if;

  select * into v_tenant
  from public.tenants
  where id = p_tenant_id
    and slug = 'dlice-default'
    and account_type = 'standard'
    and status in ('active', 'trial')
  for share;
  if not found then
    raise exception using errcode = '55000', message = 'HR_FINANCE_ONBOARD_STANDARD_TENANT_REQUIRED';
  end if;

  select * into v_branch
  from public.branches
  where id = p_branch_id
    and tenant_id = p_tenant_id
    and code = 'DLC-HQ'
    and status = 'active'
  for share;
  if not found then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_HQ_BRANCH_REQUIRED';
  end if;

  select * into v_position
  from public.job_positions
  where id = p_job_position_id
    and code = 'finance_controller'
    and is_active = true
    and is_head_office = true
  for share;
  if not found then
    raise exception using errcode = '22023', message = 'HR_FINANCE_ONBOARD_FINANCE_CONTROLLER_POSITION_REQUIRED';
  end if;

  v_permissions := coalesce(v_position.default_permissions, '[]'::jsonb);
  if v_permissions <> '["finance","reports","audit"]'::jsonb then
    raise exception using errcode = '23514', message = 'HR_FINANCE_ONBOARD_PERMISSION_SCOPE_INVALID';
  end if;

  select lower(email),
    raw_user_meta_data->>'username',
    raw_user_meta_data->>'hr_onboarding_idempotency_key',
    raw_app_meta_data
  into v_auth_email, v_auth_username, v_auth_idempotency_key, v_auth_app_metadata
  from auth.users
  where id = p_employee_user_id
    and email_confirmed_at is not null;

  if not found or v_auth_email is null then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_CONFIRMED_AUTH_USER_REQUIRED';
  end if;
  if v_auth_email is distinct from lower(p_username) || '@accounts.dlice.internal'
    or v_auth_username is distinct from p_username then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_AUTH_USERNAME_MISMATCH';
  end if;
  if v_auth_idempotency_key is distinct from p_idempotency_key then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_AUTH_IDEMPOTENCY_MISMATCH';
  end if;
  if coalesce(v_auth_app_metadata->'platform_owner', 'false'::jsonb) = 'true'::jsonb then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_EMPLOYEE_CANNOT_BE_PLATFORM_OWNER';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text || ':' || p_employee_user_id::text, 0));

  select * into v_event
  from public.hr_employee_lifecycle_events
  where tenant_id = p_tenant_id
    and idempotency_key = p_idempotency_key
  for update;

  if found then
    if v_event.employee_user_id <> p_employee_user_id
      or v_event.event_type <> 'hire'
      or v_event.branch_id <> p_branch_id
      or v_event.effective_on <> p_hired_on
      or v_event.new_state->>'employee_number' <> btrim(p_employee_number)
      or v_event.new_state->>'job_position_id' <> p_job_position_id::text
      or v_event.new_state->>'membership_role' <> 'finance'
      or v_event.new_state->'permissions' <> v_permissions then
      raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_IDEMPOTENCY_COLLISION';
    end if;

    select * into v_employee
    from public.hr_employee_records
    where tenant_id = p_tenant_id
      and employee_user_id = p_employee_user_id;
    select * into v_profile from public.admin_profiles where user_id = p_employee_user_id;
    select * into v_membership
    from public.tenant_memberships
    where tenant_id = p_tenant_id and user_id = p_employee_user_id;
    select * into v_assignment
    from public.branch_assignments
    where branch_id = p_branch_id and user_id = p_employee_user_id
      and job_position_id = p_job_position_id and employment_status = 'active'
      and starts_on <= p_hired_on and (ends_on is null or ends_on >= p_hired_on);

    if v_employee.id is null
      or v_profile.user_id is null
      or v_membership.id is null
      or v_assignment.id is null
      or v_employee.employment_status <> 'active'
      or v_employee.employee_number <> btrim(p_employee_number)
      or v_employee.job_position_id <> p_job_position_id
      or v_employee.primary_branch_id <> p_branch_id
      or v_profile.role <> 'branch_worker'
      or v_profile.is_active is not true
      or v_profile.permissions <> v_permissions
      or v_membership.role <> 'finance'
      or v_membership.status <> 'active'
      or v_membership.permissions <> v_permissions then
      raise exception using errcode = '55000', message = 'HR_FINANCE_ONBOARD_REPLAY_STATE_MISMATCH';
    end if;

    return jsonb_build_object(
      'ok', true,
      'replayed', true,
      'employee_id', v_employee.id,
      'event_id', v_event.id,
      'membership_id', v_membership.id,
      'assignment_id', v_assignment.id,
      'membership_role', 'finance',
      'permissions', v_permissions
    );
  end if;

  if exists (
    select 1 from public.hr_employee_records
    where tenant_id = p_tenant_id and employee_user_id = p_employee_user_id
  ) then
    raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_EMPLOYEE_ALREADY_EXISTS';
  end if;
  if exists (
    select 1 from public.tenant_memberships
    where user_id = p_employee_user_id and status = 'active'
      and role in ('tenant_owner', 'tenant_admin')
  ) then
    raise exception using errcode = '42501', message = 'HR_FINANCE_ONBOARD_TENANT_ADMIN_CANNOT_BE_FINANCE_EMPLOYEE';
  end if;
  if exists (
    select 1 from public.tenant_memberships
    where tenant_id = p_tenant_id and user_id = p_employee_user_id
  ) then
    raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_MEMBERSHIP_ALREADY_EXISTS';
  end if;
  if exists (
    select 1
    from public.branch_assignments ba
    join public.branches b on b.id = ba.branch_id
    where b.tenant_id = p_tenant_id
      and ba.user_id = p_employee_user_id
      and ba.employment_status = 'active'
      and ba.starts_on <= p_hired_on
      and (ba.ends_on is null or ba.ends_on >= p_hired_on)
  ) then
    raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_ACTIVE_ASSIGNMENT_ALREADY_EXISTS';
  end if;

  if exists (
    select 1
    from public.branch_assignments ba
    join public.job_positions jp on jp.id = ba.job_position_id
    where ba.branch_id = p_branch_id
      and jp.code = 'finance_controller'
      and ba.employment_status = 'active'
      and ba.starts_on <= p_hired_on
      and (ba.ends_on is null or ba.ends_on >= p_hired_on)
      and ba.user_id <> p_employee_user_id
  ) then
    raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_HQ_FINANCE_CONTROLLER_ALREADY_ASSIGNED';
  end if;

  select * into v_profile
  from public.admin_profiles
  where user_id = p_employee_user_id
  for update;

  if found then
    if v_profile.role <> 'sales_admin' or not v_profile.is_active then
      raise exception using errcode = '23514', message = 'HR_FINANCE_ONBOARD_PROFILE_ROLE_CONFLICT';
    end if;
    update public.admin_profiles
    set username = lower(p_username),
      role = 'branch_worker',
      display_name = btrim(p_display_name),
      permissions = v_permissions,
      updated_at = now()
    where user_id = p_employee_user_id;
  else
    if exists (
      select 1 from public.admin_profiles
      where lower(username) = lower(p_username)
    ) then
      raise exception using errcode = '23505', message = 'HR_FINANCE_ONBOARD_USERNAME_ALREADY_EXISTS';
    end if;
    insert into public.admin_profiles(
      user_id, username, role, display_name, is_active, permissions, created_at, updated_at
    ) values (
      p_employee_user_id, lower(p_username), 'branch_worker', btrim(p_display_name),
      true, v_permissions, now(), now()
    );
  end if;

  insert into public.tenant_memberships(
    tenant_id, user_id, role, permissions, status, created_at, updated_at
  ) values (
    p_tenant_id, p_employee_user_id, 'finance', v_permissions, 'active', now(), now()
  ) returning * into v_membership;

  insert into public.branch_assignments(
    branch_id, user_id, job_position_id, employment_status, starts_on, ends_on,
    assigned_by, created_at, updated_at
  ) values (
    p_branch_id, p_employee_user_id, p_job_position_id, 'active', p_hired_on, null,
    p_actor_user_id, now(), now()
  ) returning * into v_assignment;

  insert into public.hr_employee_records(
    tenant_id, employee_user_id, employee_number, display_name_snapshot,
    primary_branch_id, job_position_id, employment_status, hired_on, created_by, updated_by
  ) values (
    p_tenant_id, p_employee_user_id, btrim(p_employee_number), btrim(p_display_name),
    p_branch_id, p_job_position_id, 'active', p_hired_on, p_actor_user_id, p_actor_user_id
  ) returning * into v_employee;

  insert into public.hr_employee_lifecycle_events(
    tenant_id, employee_user_id, branch_id, event_type, effective_on,
    idempotency_key, previous_state, new_state, reason, actor_user_id
  ) values (
    p_tenant_id, p_employee_user_id, p_branch_id, 'hire', p_hired_on,
    p_idempotency_key, '{}'::jsonb,
    jsonb_build_object(
      'employee_number', btrim(p_employee_number),
      'job_position_id', p_job_position_id,
      'employment_status', 'active',
      'membership_role', 'finance',
      'permissions', v_permissions
    ),
    'Finance Controller provisioned atomically in the single HQ branch',
    p_actor_user_id
  ) returning * into v_event;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (
    p_actor_user_id,
    'hr.employee.onboarded',
    'hr_employee_records',
    v_employee.id::text,
    jsonb_build_object(
      'tenant_id', p_tenant_id,
      'branch_id', p_branch_id,
      'employee_user_id', p_employee_user_id,
      'membership_id', v_membership.id,
      'assignment_id', v_assignment.id,
      'event_id', v_event.id,
      'job_position_id', p_job_position_id,
      'membership_role', 'finance',
      'permissions', v_permissions
    )
  );

  return jsonb_build_object(
    'ok', true,
    'replayed', false,
    'employee_id', v_employee.id,
    'event_id', v_event.id,
    'membership_id', v_membership.id,
    'assignment_id', v_assignment.id,
    'membership_role', 'finance',
    'permissions', v_permissions
  );
end;
$function$;

revoke all on function public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)
  from public, anon, authenticated;
grant execute on function public.hr_onboard_finance_controller_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)
  to service_role;

commit;
