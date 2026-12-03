-- Audited, tenant-scoped membership permissions and revocation.
-- This migration is source-only until disposable replay and review pass.
create or replace function public.dlice_set_tenant_member_permissions_audited(
  p_actor_user_id uuid,
  p_tenant_id uuid,
  p_target_user_id uuid,
  p_permissions jsonb
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_tenant_status text;
  v_target_role text;
  v_previous_permissions jsonb;
  v_next_permissions jsonb;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;

  if p_actor_user_id is null or p_tenant_id is null or p_target_user_id is null
     or not exists (
       select 1
       from public.admin_profiles ap
       join auth.users u on u.id = ap.user_id
       where ap.user_id = p_actor_user_id
         and ap.role = 'owner'
         and ap.is_active is true
         and u.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
     ) then
    raise exception 'platform_owner_required' using errcode = '42501';
  end if;

  if p_permissions is null or jsonb_typeof(p_permissions) is distinct from 'array' then
    raise exception 'invalid_permissions' using errcode = '22023';
  end if;
  if jsonb_array_length(p_permissions) > 13
     or exists (
       select 1
       from jsonb_array_elements(p_permissions) as item(value)
       where jsonb_typeof(item.value) is distinct from 'string'
          or item.value #>> '{}' not in (
            'orders','catalog','finance','reports','settings','staff',
            'branches','inventory','procurement','pos','audit','hr','production'
          )
     ) then
    raise exception 'invalid_permissions' using errcode = '22023';
  end if;

  select status into v_tenant_status
  from public.tenants
  where id = p_tenant_id
  for share;
  if not found or v_tenant_status not in ('active','trial') then
    raise exception 'tenant_not_active' using errcode = '55000';
  end if;

  select role, permissions
  into v_target_role, v_previous_permissions
  from public.tenant_memberships
  where tenant_id = p_tenant_id
    and user_id = p_target_user_id
    and status = 'active'
  for update;
  if not found then
    raise exception 'active_tenant_membership_required' using errcode = '42501';
  end if;
  if v_target_role = 'tenant_owner' then
    raise exception 'tenant_owner_permissions_are_not_editable' using errcode = '55000';
  end if;
  if not exists (
    select 1 from public.admin_profiles
    where user_id = p_target_user_id and is_active is true
  ) then
    raise exception 'active_target_profile_required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(permission order by permission), '[]'::jsonb)
  into v_next_permissions
  from (
    select distinct value as permission
    from jsonb_array_elements_text(p_permissions) as permissions(value)
  ) normalized;

  if coalesce(v_previous_permissions, '[]'::jsonb) = v_next_permissions then
    return jsonb_build_object(
      'ok', true, 'changed', false, 'tenant_id', p_tenant_id,
      'target_user_id', p_target_user_id, 'permissions', v_next_permissions
    );
  end if;

  update public.tenant_memberships
  set permissions = v_next_permissions, updated_at = now()
  where tenant_id = p_tenant_id and user_id = p_target_user_id and status = 'active';

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (
    p_actor_user_id, 'tenant_member_permissions_updated', 'tenant_membership',
    p_tenant_id::text || ':' || p_target_user_id::text,
    jsonb_build_object(
      'tenant_id', p_tenant_id,
      'target_user_id', p_target_user_id,
      'target_role', v_target_role,
      'previous_permissions', coalesce(v_previous_permissions, '[]'::jsonb),
      'new_permissions', v_next_permissions
    )
  );

  return jsonb_build_object(
    'ok', true, 'changed', true, 'tenant_id', p_tenant_id,
    'target_user_id', p_target_user_id, 'permissions', v_next_permissions
  );
end;
$function$;

create or replace function public.dlice_revoke_tenant_membership_audited(
  p_actor_user_id uuid,
  p_tenant_id uuid,
  p_target_user_id uuid,
  p_reason text
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_tenant_status text;
  v_target_role text;
  v_previous_status text;
  v_previous_permissions jsonb;
  v_other_admin_count integer := 0;
  v_assignments_retired integer := 0;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;

  if p_actor_user_id is null or p_tenant_id is null or p_target_user_id is null
     or not exists (
       select 1
       from public.admin_profiles ap
       join auth.users u on u.id = ap.user_id
       where ap.user_id = p_actor_user_id
         and ap.role = 'owner'
         and ap.is_active is true
         and u.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
     ) then
    raise exception 'platform_owner_required' using errcode = '42501';
  end if;
  if p_reason is null or length(trim(p_reason)) not between 8 and 500 then
    raise exception 'membership_revocation_reason_required' using errcode = '22023';
  end if;

  select status into v_tenant_status
  from public.tenants
  where id = p_tenant_id
  for share;
  if not found then
    raise exception 'tenant_not_found' using errcode = 'P0002';
  end if;

  -- Serialize admin revocations per tenant so concurrent requests cannot
  -- each observe the other as the final remaining tenant administrator.
  perform pg_advisory_xact_lock(
    hashtextextended('tenant-membership-admin-revocation:' || p_tenant_id::text, 0)
  );

  select role, status, permissions
  into v_target_role, v_previous_status, v_previous_permissions
  from public.tenant_memberships
  where tenant_id = p_tenant_id and user_id = p_target_user_id
  for update;
  if not found then
    raise exception 'tenant_membership_not_found' using errcode = 'P0002';
  end if;

  if v_previous_status = 'revoked' then
    return jsonb_build_object(
      'ok', true, 'changed', false, 'tenant_id', p_tenant_id,
      'target_user_id', p_target_user_id, 'status', 'revoked',
      'assignments_retired', 0
    );
  end if;
  if v_previous_status <> 'active' then
    raise exception 'active_tenant_membership_required' using errcode = '55000';
  end if;

  if v_target_role in ('tenant_owner','tenant_admin') then
    select count(*)::integer into v_other_admin_count
    from public.tenant_memberships
    where tenant_id = p_tenant_id
      and user_id <> p_target_user_id
      and status = 'active'
      and role in ('tenant_owner','tenant_admin');
    if v_other_admin_count = 0 then
      raise exception 'cannot_revoke_last_tenant_admin' using errcode = '23514';
    end if;
  end if;

  update public.branch_assignments ba
  set employment_status = 'inactive',
      ends_on = case when ba.starts_on > current_date then ba.starts_on else current_date end,
      updated_at = now()
  from public.branches b
  where b.id = ba.branch_id
    and b.tenant_id = p_tenant_id
    and ba.user_id = p_target_user_id
    and ba.employment_status in ('active','on_leave');
  get diagnostics v_assignments_retired = row_count;

  update public.tenant_memberships
  set status = 'revoked', permissions = '[]'::jsonb, updated_at = now()
  where tenant_id = p_tenant_id and user_id = p_target_user_id;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (
    p_actor_user_id, 'tenant_membership_revoked', 'tenant_membership',
    p_tenant_id::text || ':' || p_target_user_id::text,
    jsonb_build_object(
      'tenant_id', p_tenant_id,
      'target_user_id', p_target_user_id,
      'target_role', v_target_role,
      'previous_status', v_previous_status,
      'previous_permissions', coalesce(v_previous_permissions, '[]'::jsonb),
      'reason', trim(p_reason),
      'branch_assignments_retired', v_assignments_retired
    )
  );

  return jsonb_build_object(
    'ok', true, 'changed', true, 'tenant_id', p_tenant_id,
    'target_user_id', p_target_user_id, 'status', 'revoked',
    'permissions', '[]'::jsonb, 'assignments_retired', v_assignments_retired
  );
end;
$function$;

-- Harden the existing SECURITY DEFINER assignment RPC: only an active Owner
-- with a JSON boolean platform_owner claim may make branch assignment changes.
create or replace function public.dlice_save_branch_assignment_audited(
  p_actor_user_id uuid,
  p_branch_id uuid,
  p_user_id uuid,
  p_job_position_id uuid,
  p_employment_status text,
  p_starts_on date,
  p_ends_on date default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_tenant_id uuid;
  v_branch_status text;
  v_tenant_status text;
  v_actor_role text;
  v_target_role text;
  v_membership_status text;
  v_position_active boolean;
  v_existing public.branch_assignments%rowtype;
  v_assignment public.branch_assignments%rowtype;
  v_changed boolean := false;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;
  if p_actor_user_id is null or p_branch_id is null or p_user_id is null
     or p_job_position_id is null or p_employment_status is null
     or p_employment_status not in ('active','on_leave','inactive')
     or (p_ends_on is not null and p_ends_on < p_starts_on)
     or not exists (select 1 from auth.users where id = p_actor_user_id)
     or not exists (select 1 from auth.users where id = p_user_id) then
    raise exception 'invalid_branch_assignment_details' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.admin_profiles ap
    join auth.users u on u.id = ap.user_id
    where ap.user_id = p_actor_user_id
      and ap.role = 'owner'
      and ap.is_active is true
      and u.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
  ) then
    raise exception 'platform_owner_required' using errcode = '42501';
  end if;

  select tenant_id, status into v_tenant_id, v_branch_status
  from public.branches where id = p_branch_id for share;
  if not found or v_branch_status not in ('planned','active') then
    raise exception 'branch_not_assignable' using errcode = 'P0002';
  end if;
  select status into v_tenant_status
  from public.tenants where id = v_tenant_id for share;
  if not found or v_tenant_status not in ('active','trial') then
    raise exception 'tenant_not_active_for_assignments' using errcode = '55000';
  end if;

  select role into v_target_role
  from public.admin_profiles where user_id = p_user_id for share;
  if not found or v_target_role = 'owner' then
    raise exception 'staff_profile_not_assignable' using errcode = 'P0002';
  end if;

  select is_active into v_position_active
  from public.job_positions where id = p_job_position_id for share;
  if not found or v_position_active is not true then
    raise exception 'job_position_not_active' using errcode = '22023';
  end if;

  select status into v_membership_status
  from public.tenant_memberships
  where tenant_id = v_tenant_id and user_id = p_user_id for share;
  if p_employment_status in ('active','on_leave')
     and (not found or v_membership_status <> 'active') then
    raise exception 'active_tenant_membership_required' using errcode = '42501';
  end if;

  select * into v_existing
  from public.branch_assignments
  where branch_id = p_branch_id and user_id = p_user_id
    and job_position_id = p_job_position_id
  for update;

  if p_employment_status = 'inactive' and not found and v_membership_status is null then
    raise exception 'tenant_membership_required' using errcode = '42501';
  end if;

  if found then
    if v_existing.employment_status = p_employment_status
       and v_existing.starts_on = p_starts_on
       and v_existing.ends_on is not distinct from p_ends_on then
      return jsonb_build_object('ok',true,'changed',false,'assignment',to_jsonb(v_existing));
    end if;
    update public.branch_assignments
    set employment_status = p_employment_status, starts_on = p_starts_on,
        ends_on = p_ends_on, assigned_by = p_actor_user_id, updated_at = now()
    where id = v_existing.id returning * into v_assignment;
  else
    insert into public.branch_assignments
      (branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by,created_at,updated_at)
    values
      (p_branch_id,p_user_id,p_job_position_id,p_employment_status,p_starts_on,p_ends_on,p_actor_user_id,now(),now())
    returning * into v_assignment;
  end if;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values (
    p_actor_user_id,'erp_assign_job_position','branch_assignment',v_assignment.id::text,
    jsonb_build_object(
      'tenant_id',v_tenant_id,'branch_id',p_branch_id,'user_id',p_user_id,
      'job_position_id',p_job_position_id,
      'previous',case when v_existing.id is null then null else jsonb_build_object(
        'employment_status',v_existing.employment_status,
        'starts_on',v_existing.starts_on,'ends_on',v_existing.ends_on
      ) end,
      'next',jsonb_build_object(
        'employment_status',p_employment_status,'starts_on',p_starts_on,'ends_on',p_ends_on
      )
    )
  );
  v_changed := true;
  return jsonb_build_object('ok',true,'changed',v_changed,'assignment',to_jsonb(v_assignment));
end;
$function$;

revoke all on function public.dlice_set_tenant_member_permissions_audited(uuid,uuid,uuid,jsonb) from public, anon, authenticated;
grant execute on function public.dlice_set_tenant_member_permissions_audited(uuid,uuid,uuid,jsonb) to service_role;
revoke all on function public.dlice_revoke_tenant_membership_audited(uuid,uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.dlice_revoke_tenant_membership_audited(uuid,uuid,uuid,text) to service_role;
revoke all on function public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) from public, anon, authenticated;
grant execute on function public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date) to service_role;
