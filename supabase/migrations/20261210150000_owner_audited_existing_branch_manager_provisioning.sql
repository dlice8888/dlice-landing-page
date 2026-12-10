-- Atomic, audited provisioning for an existing Auth identity as a Branch Manager.
-- Additive prerequisite migration; it does not create users or grant scope until the Owner invokes the audited Edge action.
-- The Owner is authenticated at the Edge boundary; the RPC independently verifies the Owner claim.
create or replace function public.dlice_provision_existing_branch_manager_audited(
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_branch_id uuid,
  p_username text,
  p_display_name text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_target auth.users%rowtype;
  v_branch public.branches%rowtype;
  v_tenant public.tenants%rowtype;
  v_position public.job_positions%rowtype;
  v_profile public.admin_profiles%rowtype;
  v_membership public.tenant_memberships%rowtype;
  v_assignment public.branch_assignments%rowtype;
  v_membership_count integer;
  v_assignment_count integer;
  v_profile_count integer;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;
  if p_actor_user_id is null or p_target_user_id is null or p_branch_id is null
     or p_actor_user_id = p_target_user_id
     or p_username is null or p_username !~ '^[a-z0-9._-]{3,32}$'
     or p_display_name is null or length(trim(p_display_name)) not between 1 and 120 then
    raise exception 'invalid_branch_manager_provisioning_input' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.admin_profiles ap
    join auth.users owner_user on owner_user.id = ap.user_id
    where ap.user_id = p_actor_user_id
      and ap.role = 'owner'
      and ap.is_active is true
      and owner_user.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
      and owner_user.deleted_at is null
      and owner_user.banned_until is null
  ) then
    raise exception 'platform_owner_required' using errcode = '42501';
  end if;

  select * into v_target
  from auth.users
  where id = p_target_user_id
  for update;
  if not found or v_target.deleted_at is not null or v_target.banned_until is not null
     or v_target.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb then
    raise exception 'target_auth_identity_not_eligible' using errcode = '22023';
  end if;

  select * into v_branch
  from public.branches
  where id = p_branch_id
  for share;
  if not found or v_branch.status <> 'active' then
    raise exception 'active_branch_required' using errcode = '23514';
  end if;

  select * into v_tenant
  from public.tenants
  where id = v_branch.tenant_id
  for share;
  if not found or v_tenant.status not in ('active','trial') then
    raise exception 'active_tenant_required' using errcode = '23514';
  end if;

  if not exists (
    select 1 from public.branch_inventory bi
    where bi.branch_id = p_branch_id and bi.on_hand > 0
  ) then
    raise exception 'branch_with_positive_inventory_required' using errcode = '23514';
  end if;

  select * into v_position
  from public.job_positions
  where code = 'branch_manager' and is_active is true
  for share;
  if not found or v_position.id is null
     or jsonb_typeof(v_position.default_permissions) is distinct from 'array'
     or v_position.default_permissions ? 'finance' then
    raise exception 'valid_least_privilege_branch_manager_position_required' using errcode = '23514';
  end if;
  if (select count(*) from public.job_positions where code = 'branch_manager' and is_active is true) <> 1 then
    raise exception 'exactly_one_active_branch_manager_position_required' using errcode = '23514';
  end if;

  select count(*) into v_profile_count from public.admin_profiles where user_id = p_target_user_id;
  select count(*) into v_membership_count from public.tenant_memberships where user_id = p_target_user_id;
  select count(*) into v_assignment_count from public.branch_assignments where user_id = p_target_user_id;

  if v_profile_count = 1 then
    select * into v_profile from public.admin_profiles where user_id = p_target_user_id for update;
    select * into v_membership from public.tenant_memberships
      where user_id = p_target_user_id and tenant_id = v_branch.tenant_id and status = 'active';
    select * into v_assignment from public.branch_assignments
      where user_id = p_target_user_id and branch_id = p_branch_id
        and job_position_id = v_position.id and employment_status = 'active'
        and starts_on <= current_date and (ends_on is null or ends_on >= current_date);
    if v_profile.role = 'branch_worker' and v_profile.is_active is true
       and lower(coalesce(v_profile.username,'')) = p_username
       and v_profile.display_name = p_display_name
       and v_profile.permissions = v_position.default_permissions
       and v_membership.id is not null and v_membership.role = 'branch_manager'
       and v_membership.permissions = v_position.default_permissions
       and v_membership_count = 1 and v_assignment.id is not null
       and v_assignment_count = 1 then
      return jsonb_build_object('ok',true,'changed',false,'user_id',p_target_user_id,
        'tenant_id',v_branch.tenant_id,'branch_id',p_branch_id,'job_position','branch_manager');
    end if;
    raise exception 'existing_target_operational_state_conflicts_with_provisioning' using errcode = '23505';
  end if;

  if v_profile_count <> 0 or v_membership_count <> 0 or v_assignment_count <> 0 then
    raise exception 'target_must_be_unprovisioned_for_atomic_branch_manager_setup' using errcode = '23505';
  end if;

  if exists (select 1 from public.admin_profiles where lower(username) = p_username) then
    raise exception 'branch_manager_username_already_exists' using errcode = '23505';
  end if;

  insert into public.admin_profiles
    (user_id,username,role,display_name,is_active,permissions,created_at,updated_at)
  values
    (p_target_user_id,p_username,'branch_worker',trim(p_display_name),true,
     v_position.default_permissions,now(),now());

  insert into public.tenant_memberships
    (tenant_id,user_id,role,permissions,status,created_at,updated_at)
  values
    (v_branch.tenant_id,p_target_user_id,'branch_manager',
     v_position.default_permissions,'active',now(),now())
  returning * into v_membership;

  insert into public.branch_assignments
    (branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by,created_at,updated_at)
  values
    (p_branch_id,p_target_user_id,v_position.id,'active',current_date,null,p_actor_user_id,now(),now())
  returning * into v_assignment;

  insert into public.admin_audit_logs
    (actor_user_id,action,entity_type,entity_id,metadata)
  values
    (p_actor_user_id,'provision_existing_branch_manager','branch_manager_provisioning',p_target_user_id::text,
     jsonb_build_object(
       'before',jsonb_build_object('admin_profile',null,'tenant_membership',null,'branch_assignment',null),
       'after',jsonb_build_object(
         'profile_role','branch_worker','profile_permissions',v_position.default_permissions,
         'tenant_id',v_branch.tenant_id,'membership_role','branch_manager',
         'membership_permissions',v_position.default_permissions,
         'branch_id',p_branch_id,'job_position_id',v_position.id,
         'assignment_id',v_assignment.id,'employment_status','active'
       )
     ));

  return jsonb_build_object('ok',true,'changed',true,'user_id',p_target_user_id,
    'tenant_id',v_branch.tenant_id,'branch_id',p_branch_id,'job_position','branch_manager',
    'membership_id',v_membership.id,'assignment_id',v_assignment.id);
end;
$function$;

revoke all on function public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text) from public, anon, authenticated;
grant execute on function public.dlice_provision_existing_branch_manager_audited(uuid,uuid,uuid,text,text) to service_role;
