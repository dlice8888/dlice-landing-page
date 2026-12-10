-- Head Office onboarding and IT job position.
-- Finance Controller and IT Support are scoped to the active DLC-HQ branch only.
-- Branch roles remain restricted to non-HQ active branches.
begin;

-- Add a least-privilege Head Office IT support job position.
-- IT support receives only audit/report visibility; no staff, finance, settings or owner permissions.
insert into public.job_positions
 (code,title,department,job_description,default_permissions,recommended_headcount_per_branch,is_head_office,is_active)
values
 ('it_support','IT Support','Information Technology',
  'Provides first-line operational system support, reviews technical audit trails and prepares operational reports. Does not manage users, roles, finance, payment settings, pricing, production recipes or tenant configuration.',
  '["audit","reports"]'::jsonb,1,true,true)
on conflict (code) do update set
 title=excluded.title,
 department=excluded.department,
 job_description=excluded.job_description,
 default_permissions=excluded.default_permissions,
 recommended_headcount_per_branch=excluded.recommended_headcount_per_branch,
 is_head_office=true,
 is_active=true;

-- Atomically provision an already-created and email-confirmed Auth staff identity.
-- Head Office job positions must be assigned to the active DLC-HQ branch.
-- Auth user creation remains in the Edge Function; all database-side authorization,
-- tenant membership, branch assignment, employee record, lifecycle event and audit
-- commit in one transaction. This function never edits Auth metadata.
begin;
create or replace function public.hr_onboard_employee_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_employee_user_id uuid,
 p_username text,p_display_name text,p_employee_number text,p_job_position_id uuid,
 p_hired_on date,p_idempotency_key text
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare
 v_tenant public.tenants%rowtype; v_branch public.branches%rowtype;
 v_position public.job_positions%rowtype; v_auth_email text; v_auth_username text; v_auth_idempotency_key text;
 v_profile public.admin_profiles%rowtype; v_membership public.tenant_memberships%rowtype;
 v_assignment public.branch_assignments%rowtype; v_employee public.hr_employee_records%rowtype;
 v_event public.hr_employee_lifecycle_events%rowtype; v_membership_role text; v_permissions jsonb;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='HR_ONBOARD_SERVICE_ROLE_REQUIRED'; end if;
 if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null or p_employee_user_id is null
  or p_actor_user_id=p_employee_user_id or p_job_position_id is null or p_hired_on is null or p_hired_on>current_date
  or p_username is null or p_username !~ '^[A-Za-z0-9._-]{3,32}$'
  or p_display_name is null or length(btrim(p_display_name)) not between 1 and 120
  or p_employee_number is null or length(btrim(p_employee_number)) not between 1 and 80
  or p_idempotency_key is null or length(p_idempotency_key) not between 8 and 120 then
  raise exception using errcode='22023',message='HR_ONBOARD_INPUT_INVALID'; end if;
 if not exists(select 1 from public.admin_profiles ap join auth.users au on au.id=ap.user_id
  where ap.user_id=p_actor_user_id and ap.role='owner' and ap.is_active=true
   and au.raw_app_meta_data->'platform_owner'='true'::jsonb) then
  raise exception using errcode='42501',message='HR_ONBOARD_PLATFORM_OWNER_REQUIRED'; end if;
 select * into v_tenant from public.tenants where id=p_tenant_id for share;
 if not found or v_tenant.status not in ('active','trial') then
  raise exception using errcode='55000',message='HR_ONBOARD_TENANT_NOT_ACTIVE'; end if;
 select * into v_branch from public.branches where id=p_branch_id and tenant_id=p_tenant_id and status='active' for share;
 if not found then raise exception using errcode='42501',message='HR_ONBOARD_BRANCH_SCOPE_INVALID'; end if;
 select * into v_position from public.job_positions where id=p_job_position_id and is_active=true for share;
 if not found or v_position.code='owner'
  or (v_position.is_head_office and v_branch.code<>'DLC-HQ')
  or (not v_position.is_head_office and v_branch.code='DLC-HQ') then
  raise exception using errcode='22023',message='HR_ONBOARD_POSITION_BRANCH_SCOPE_MISMATCH'; end if;
 select lower(email),raw_user_meta_data->>'username',raw_user_meta_data->>'hr_onboarding_idempotency_key'
 into v_auth_email,v_auth_username,v_auth_idempotency_key
 from auth.users where id=p_employee_user_id and email_confirmed_at is not null;
 if not found or v_auth_email is null then
  raise exception using errcode='42501',message='HR_ONBOARD_CONFIRMED_AUTH_USER_REQUIRED'; end if;
 if v_auth_username is distinct from p_username then
  raise exception using errcode='42501',message='HR_ONBOARD_AUTH_USERNAME_MISMATCH'; end if;
 if v_auth_idempotency_key is distinct from p_idempotency_key then
  raise exception using errcode='42501',message='HR_ONBOARD_AUTH_IDEMPOTENCY_MISMATCH'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_employee_user_id::text,0));
 select * into v_event from public.hr_employee_lifecycle_events
  where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key for update;
 if found then
  if v_event.employee_user_id<>p_employee_user_id or v_event.event_type<>'hire'
   or v_event.branch_id<>p_branch_id or v_event.effective_on<>p_hired_on
   or v_event.new_state->>'employee_number'<>btrim(p_employee_number)
   or v_event.new_state->>'job_position_id'<>p_job_position_id::text then
   raise exception using errcode='23505',message='HR_ONBOARD_IDEMPOTENCY_COLLISION'; end if;
  select * into v_employee from public.hr_employee_records
   where tenant_id=p_tenant_id and employee_user_id=p_employee_user_id;
  if not found then raise exception using errcode='55000',message='HR_ONBOARD_REPLAY_EMPLOYEE_MISSING'; end if;
  return jsonb_build_object('ok',true,'replayed',true,'employee_id',v_employee.id,'event_id',v_event.id);
 end if;
 if exists(select 1 from public.hr_employee_records where tenant_id=p_tenant_id and employee_user_id=p_employee_user_id) then
  raise exception using errcode='23505',message='HR_ONBOARD_EMPLOYEE_ALREADY_EXISTS'; end if;
 if exists(select 1 from public.tenant_memberships where user_id=p_employee_user_id and status='active'
  and role in ('tenant_owner','tenant_admin')) then
  raise exception using errcode='42501',message='HR_ONBOARD_TENANT_ADMIN_CANNOT_BE_BRANCH_EMPLOYEE'; end if;
 if exists(select 1 from public.tenant_memberships where tenant_id=p_tenant_id and user_id=p_employee_user_id) then
  raise exception using errcode='23505',message='HR_ONBOARD_MEMBERSHIP_ALREADY_EXISTS'; end if;
 if exists(select 1 from public.branch_assignments ba join public.branches b on b.id=ba.branch_id
  where b.tenant_id=p_tenant_id and ba.user_id=p_employee_user_id and ba.employment_status='active'
   and ba.starts_on<=p_hired_on and (ba.ends_on is null or ba.ends_on>=p_hired_on)) then
  raise exception using errcode='23505',message='HR_ONBOARD_ACTIVE_ASSIGNMENT_ALREADY_EXISTS'; end if;
 select * into v_profile from public.admin_profiles where user_id=p_employee_user_id for update;
 if found then
  if v_profile.role<>'sales_admin' or not v_profile.is_active then
   raise exception using errcode='23514',message='HR_ONBOARD_PROFILE_ROLE_CONFLICT'; end if;
  update public.admin_profiles set role='branch_worker',display_name=p_display_name,
   permissions=v_permissions,updated_at=now() where user_id=p_employee_user_id;
 else
  if exists(select 1 from public.admin_profiles where lower(username)=lower(p_username)) then
   raise exception using errcode='23505',message='HR_ONBOARD_USERNAME_ALREADY_EXISTS'; end if;
  insert into public.admin_profiles(user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  values(p_employee_user_id,lower(p_username),'branch_worker',btrim(p_display_name),true,v_permissions,now(),now());
 end if;
 v_membership_role:=case v_position.code when 'branch_manager' then 'branch_manager'
  when 'cashier' then 'cashier' when 'finance_controller' then 'finance' when 'inventory_controller' then 'inventory'
  when 'kitchen_lead' then 'production' when 'kitchen_staff' then 'production'
  else 'tenant_member' end;
 v_permissions:=coalesce(v_position.default_permissions,'[]'::jsonb);
 if jsonb_typeof(v_permissions)<>'array' or exists(select 1 from jsonb_array_elements(v_permissions) as p(value)
  where jsonb_typeof(p.value)<>'string' or p.value #>> '{}' not in
   ('orders','catalog','finance','reports','settings','staff','branches','inventory','procurement','pos','audit','hr','production')) then
  raise exception using errcode='23514',message='HR_ONBOARD_POSITION_PERMISSIONS_INVALID'; end if;
 insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status,created_at,updated_at)
 values(p_tenant_id,p_employee_user_id,v_membership_role,v_permissions,'active',now(),now()) returning * into v_membership;
 insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by,created_at,updated_at)
 values(p_branch_id,p_employee_user_id,p_job_position_id,'active',p_hired_on,null,p_actor_user_id,now(),now()) returning * into v_assignment;
 insert into public.hr_employee_records(tenant_id,employee_user_id,employee_number,display_name_snapshot,
  primary_branch_id,job_position_id,employment_status,hired_on,created_by,updated_by)
 values(p_tenant_id,p_employee_user_id,btrim(p_employee_number),btrim(p_display_name),
  p_branch_id,p_job_position_id,'active',p_hired_on,p_actor_user_id,p_actor_user_id) returning * into v_employee;
 insert into public.hr_employee_lifecycle_events(tenant_id,employee_user_id,branch_id,event_type,effective_on,
  idempotency_key,previous_state,new_state,reason,actor_user_id)
 values(p_tenant_id,p_employee_user_id,p_branch_id,'hire',p_hired_on,p_idempotency_key,'{}'::jsonb,
  jsonb_build_object('employee_number',btrim(p_employee_number),'job_position_id',p_job_position_id,
   'employment_status','active','membership_role',v_membership_role,'permissions',v_permissions),
  'Employee identity, tenant membership, branch assignment and HR record provisioned atomically',p_actor_user_id)
 returning * into v_event;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'hr.employee.onboarded','hr_employee_records',v_employee.id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'employee_user_id',p_employee_user_id,
   'membership_id',v_membership.id,'assignment_id',v_assignment.id,'event_id',v_event.id,
   'job_position_id',p_job_position_id,'membership_role',v_membership_role));
 return jsonb_build_object('ok',true,'replayed',false,'employee_id',v_employee.id,'event_id',v_event.id,
  'membership_id',v_membership.id,'assignment_id',v_assignment.id,'membership_role',v_membership_role,'permissions',v_permissions);
end;
$function$;
revoke all on function public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)
 from public,anon,authenticated;
grant execute on function public.hr_onboard_employee_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,date,text)
 to service_role;

create or replace function public.hr_find_employee_auth_identity(
 p_email text,p_username text,p_idempotency_key text
) returns uuid
language plpgsql security invoker set search_path=''
as $function$
declare v_user_id uuid;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception using errcode='42501',message='HR_ONBOARD_SERVICE_ROLE_REQUIRED'; end if;
 if p_email is null or p_username is null or p_idempotency_key is null then
  raise exception using errcode='22023',message='HR_ONBOARD_IDENTITY_LOOKUP_INVALID'; end if;
 select id into v_user_id from auth.users
 where lower(email)=lower(trim(p_email)) and email_confirmed_at is not null
  and raw_user_meta_data->>'username'=p_username
  and raw_user_meta_data->>'hr_onboarding_idempotency_key'=p_idempotency_key
 limit 1;
 return v_user_id;
end;
$function$;
revoke all on function public.hr_find_employee_auth_identity(text,text,text) from public,anon,authenticated;
grant execute on function public.hr_find_employee_auth_identity(text,text,text) to service_role;

commit;

commit;
