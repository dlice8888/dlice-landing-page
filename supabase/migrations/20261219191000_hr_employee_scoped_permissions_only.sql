BEGIN;

-- A job position determines the scoped tenant membership permission set.
-- admin_profiles.permissions is a global legacy field and must remain empty
-- for branch employees; otherwise a single branch assignment can accidentally
-- become a cross-tenant/global permission grant.
CREATE OR REPLACE FUNCTION public.hr_onboard_employee_atomic(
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
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_tenant public.tenants%ROWTYPE;
  v_branch public.branches%ROWTYPE;
  v_position public.job_positions%ROWTYPE;
  v_auth_email text;
  v_auth_username text;
  v_auth_idempotency_key text;
  v_profile public.admin_profiles%ROWTYPE;
  v_membership public.tenant_memberships%ROWTYPE;
  v_assignment public.branch_assignments%ROWTYPE;
  v_employee public.hr_employee_records%ROWTYPE;
  v_event public.hr_employee_lifecycle_events%ROWTYPE;
  v_membership_role text;
  v_permissions jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_tenant_id IS NULL OR p_branch_id IS NULL OR p_actor_user_id IS NULL OR p_employee_user_id IS NULL
    OR p_actor_user_id=p_employee_user_id OR p_job_position_id IS NULL OR p_hired_on IS NULL OR p_hired_on>current_date
    OR p_username IS NULL OR p_username !~ '^[A-Za-z0-9._-]{3,32}$'
    OR p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 120
    OR p_employee_number IS NULL OR length(btrim(p_employee_number)) NOT BETWEEN 1 AND 80
    OR p_idempotency_key IS NULL OR length(p_idempotency_key) NOT BETWEEN 8 AND 120 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='HR_ONBOARD_INPUT_INVALID';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.admin_profiles ap
    JOIN auth.users au ON au.id=ap.user_id
    WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active=true
      AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_PLATFORM_OWNER_REQUIRED';
  END IF;

  SELECT * INTO v_tenant FROM public.tenants WHERE id=p_tenant_id FOR SHARE;
  IF NOT FOUND OR v_tenant.status NOT IN ('active','trial') THEN
    RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='HR_ONBOARD_TENANT_NOT_ACTIVE';
  END IF;
  SELECT * INTO v_branch FROM public.branches
  WHERE id=p_branch_id AND tenant_id=p_tenant_id AND status='active' FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_BRANCH_SCOPE_INVALID';
  END IF;
  SELECT * INTO v_position FROM public.job_positions WHERE id=p_job_position_id AND is_active=true FOR SHARE;
  IF NOT FOUND OR v_position.code='owner'
    OR (v_position.is_head_office AND v_branch.code<>'DLC-HQ')
    OR (NOT v_position.is_head_office AND v_branch.code='DLC-HQ') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='HR_ONBOARD_POSITION_BRANCH_SCOPE_MISMATCH';
  END IF;

  v_permissions := coalesce(v_position.default_permissions,'[]'::jsonb);
  IF jsonb_typeof(v_permissions)<>'array' OR EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_permissions) AS p(value)
    WHERE jsonb_typeof(p.value)<>'string' OR p.value #>> '{}' NOT IN
      ('orders','catalog','finance','reports','settings','staff','branches','inventory','procurement','pos','audit','hr','production')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='HR_ONBOARD_POSITION_PERMISSIONS_INVALID';
  END IF;

  SELECT lower(email),raw_user_meta_data->>'username',raw_user_meta_data->>'hr_onboarding_idempotency_key'
  INTO v_auth_email,v_auth_username,v_auth_idempotency_key
  FROM auth.users WHERE id=p_employee_user_id AND email_confirmed_at IS NOT NULL;
  IF NOT FOUND OR v_auth_email IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_CONFIRMED_AUTH_USER_REQUIRED';
  END IF;
  IF v_auth_username IS DISTINCT FROM p_username THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_AUTH_USERNAME_MISMATCH';
  END IF;
  IF v_auth_idempotency_key IS DISTINCT FROM p_idempotency_key THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_AUTH_IDEMPOTENCY_MISMATCH';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_employee_user_id::text,0));
  SELECT * INTO v_event FROM public.hr_employee_lifecycle_events
  WHERE tenant_id=p_tenant_id AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_event.employee_user_id<>p_employee_user_id OR v_event.event_type<>'hire'
      OR v_event.branch_id<>p_branch_id OR v_event.effective_on<>p_hired_on
      OR v_event.new_state->>'employee_number'<>btrim(p_employee_number)
      OR v_event.new_state->>'job_position_id'<>p_job_position_id::text THEN
      RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='HR_ONBOARD_IDEMPOTENCY_COLLISION';
    END IF;
    SELECT * INTO v_employee FROM public.hr_employee_records
    WHERE tenant_id=p_tenant_id AND employee_user_id=p_employee_user_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='HR_ONBOARD_REPLAY_EMPLOYEE_MISSING';
    END IF;
    RETURN jsonb_build_object('ok',true,'replayed',true,'employee_id',v_employee.id,'event_id',v_event.id);
  END IF;

  IF EXISTS (SELECT 1 FROM public.hr_employee_records
    WHERE tenant_id=p_tenant_id AND employee_user_id=p_employee_user_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='HR_ONBOARD_EMPLOYEE_ALREADY_EXISTS';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tenant_memberships
    WHERE user_id=p_employee_user_id AND status='active' AND role IN ('tenant_owner','tenant_admin')) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='HR_ONBOARD_TENANT_ADMIN_CANNOT_BE_BRANCH_EMPLOYEE';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tenant_memberships
    WHERE tenant_id=p_tenant_id AND user_id=p_employee_user_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='HR_ONBOARD_MEMBERSHIP_ALREADY_EXISTS';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.branch_assignments ba
    JOIN public.branches b ON b.id=ba.branch_id
    WHERE b.tenant_id=p_tenant_id AND ba.user_id=p_employee_user_id
      AND ba.employment_status='active' AND ba.starts_on<=p_hired_on
      AND (ba.ends_on IS NULL OR ba.ends_on>=p_hired_on)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='HR_ONBOARD_ACTIVE_ASSIGNMENT_ALREADY_EXISTS';
  END IF;

  SELECT * INTO v_profile FROM public.admin_profiles WHERE user_id=p_employee_user_id FOR UPDATE;
  IF FOUND THEN
    IF v_profile.role<>'sales_admin' OR NOT v_profile.is_active THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='HR_ONBOARD_PROFILE_ROLE_CONFLICT';
    END IF;
    UPDATE public.admin_profiles
    SET role='branch_worker',display_name=p_display_name,
      permissions='[]'::jsonb,updated_at=now()
    WHERE user_id=p_employee_user_id;
  ELSE
    IF EXISTS (SELECT 1 FROM public.admin_profiles WHERE lower(username)=lower(p_username)) THEN
      RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='HR_ONBOARD_USERNAME_ALREADY_EXISTS';
    END IF;
    INSERT INTO public.admin_profiles(user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
    VALUES(p_employee_user_id,lower(p_username),'branch_worker',btrim(p_display_name),true,'[]'::jsonb,now(),now());
  END IF;

  v_membership_role := CASE v_position.code
    WHEN 'branch_manager' THEN 'branch_manager'
    WHEN 'cashier' THEN 'cashier'
    WHEN 'finance_controller' THEN 'finance'
    WHEN 'inventory_controller' THEN 'inventory'
    WHEN 'kitchen_lead' THEN 'production'
    WHEN 'kitchen_staff' THEN 'production'
    ELSE 'tenant_member'
  END;

  INSERT INTO public.tenant_memberships(tenant_id,user_id,role,permissions,status,created_at,updated_at)
  VALUES(p_tenant_id,p_employee_user_id,v_membership_role,v_permissions,'active',now(),now())
  RETURNING * INTO v_membership;

  INSERT INTO public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by,created_at,updated_at)
  VALUES(p_branch_id,p_employee_user_id,p_job_position_id,'active',p_hired_on,NULL,p_actor_user_id,now(),now())
  RETURNING * INTO v_assignment;

  INSERT INTO public.hr_employee_records(
    tenant_id,employee_user_id,employee_number,display_name_snapshot,
    primary_branch_id,job_position_id,employment_status,hired_on,created_by,updated_by
  ) VALUES (
    p_tenant_id,p_employee_user_id,btrim(p_employee_number),btrim(p_display_name),
    p_branch_id,p_job_position_id,'active',p_hired_on,p_actor_user_id,p_actor_user_id
  ) RETURNING * INTO v_employee;

  INSERT INTO public.hr_employee_lifecycle_events(
    tenant_id,employee_user_id,branch_id,event_type,effective_on,idempotency_key,
    previous_state,new_state,reason,actor_user_id
  ) VALUES (
    p_tenant_id,p_employee_user_id,p_branch_id,'hire',p_hired_on,p_idempotency_key,'{}'::jsonb,
    jsonb_build_object('employee_number',btrim(p_employee_number),'job_position_id',p_job_position_id,
      'employment_status','active','membership_role',v_membership_role,'permissions',v_permissions),
    'Employee identity, tenant membership, branch assignment and HR record provisioned atomically',p_actor_user_id
  ) RETURNING * INTO v_event;

  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES (
    p_actor_user_id,'hr.employee.onboarded','hr_employee_records',v_employee.id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'employee_user_id',p_employee_user_id,
      'membership_id',v_membership.id,'assignment_id',v_assignment.id,'event_id',v_event.id,
      'job_position_id',p_job_position_id,'membership_role',v_membership_role,
      'scoped_permissions',v_permissions,'global_profile_permissions',jsonb_build_array())
  );

  RETURN jsonb_build_object('ok',true,'replayed',false,'employee_id',v_employee.id,'event_id',v_event.id,
    'membership_id',v_membership.id,'assignment_id',v_assignment.id,'membership_role',v_membership_role,
    'permissions',v_permissions,'profile_permissions',jsonb_build_array());
END;
$function$;

COMMIT;
