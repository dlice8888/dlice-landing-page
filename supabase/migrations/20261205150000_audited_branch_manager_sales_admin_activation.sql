begin;

create or replace function public.dlice_activate_branch_manager_sales_admin_audited(
  p_actor_user_id uuid,
  p_tenant_id uuid,
  p_branch_id uuid,
  p_target_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_role text;
  v_actor_active boolean;
  v_actor_platform_owner jsonb;
  v_target_confirmed_at timestamptz;
  v_target_platform_owner jsonb;
  v_branch_code text;
  v_branch_status text;
  v_tenant_status text;
  v_active_membership_count integer;
  v_matching_membership_count integer;
  v_active_assignment_count integer;
  v_matching_assignment_count integer;
  v_previous_role text;
  v_previous_active boolean;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;
  if p_actor_user_id is null or p_tenant_id is null
     or p_branch_id is null or p_target_user_id is null then
    raise exception 'profile_activation_required_ids' using errcode = '22023';
  end if;

  select ap.role, ap.is_active, au.raw_app_meta_data -> 'platform_owner'
  into v_actor_role, v_actor_active, v_actor_platform_owner
  from public.admin_profiles ap
  join auth.users au on au.id = ap.user_id
  where ap.user_id = p_actor_user_id
  for share of ap;
  if not found or v_actor_role <> 'owner' or v_actor_active is not true
     or v_actor_platform_owner is distinct from 'true'::jsonb then
    raise exception 'platform_owner_required' using errcode = '42501';
  end if;

  select au.confirmed_at, au.raw_app_meta_data -> 'platform_owner'
  into v_target_confirmed_at, v_target_platform_owner
  from auth.users au
  where au.id = p_target_user_id
  for share;
  if not found or v_target_confirmed_at is null then
    raise exception 'confirmed_target_auth_identity_required' using errcode = '42501';
  end if;
  if v_target_platform_owner = 'true'::jsonb then
    raise exception 'platform_owner_profile_is_not_editable' using errcode = '55000';
  end if;

  select b.code, b.status, t.status
  into v_branch_code, v_branch_status, v_tenant_status
  from public.branches b
  join public.tenants t on t.id = b.tenant_id
  where b.id = p_branch_id and b.tenant_id = p_tenant_id
  for share of b, t;
  if not found or v_branch_code <> 'QA-TENANT-B' or v_branch_status <> 'active'
     or v_tenant_status not in ('active', 'trial') then
    raise exception 'active_tenant_branch_required' using errcode = '55000';
  end if;

  perform 1
  from public.tenant_memberships tm
  where tm.user_id = p_target_user_id and tm.status = 'active'
  order by tm.tenant_id
  for update;

  select count(*)::integer,
         count(*) filter (
           where tm.tenant_id = p_tenant_id and tm.role = 'branch_manager'
         )::integer
  into v_active_membership_count, v_matching_membership_count
  from public.tenant_memberships tm
  where tm.user_id = p_target_user_id and tm.status = 'active';
  if v_active_membership_count <> 1 or v_matching_membership_count <> 1 then
    raise exception 'exclusive_active_branch_manager_membership_required' using errcode = '42501';
  end if;

  perform 1
  from public.branch_assignments ba
  where ba.user_id = p_target_user_id
    and ba.employment_status = 'active'
    and ba.starts_on <= current_date
    and (ba.ends_on is null or ba.ends_on >= current_date)
  order by ba.id
  for update;

  select count(*)::integer,
         count(*) filter (
           where ba.branch_id = p_branch_id
             and b.tenant_id = p_tenant_id
             and jp.code = 'branch_manager'
             and jp.is_active is true
         )::integer
  into v_active_assignment_count, v_matching_assignment_count
  from public.branch_assignments ba
  join public.branches b on b.id = ba.branch_id
  join public.job_positions jp on jp.id = ba.job_position_id
  where ba.user_id = p_target_user_id
    and ba.employment_status = 'active'
    and ba.starts_on <= current_date
    and (ba.ends_on is null or ba.ends_on >= current_date);
  if v_active_assignment_count <> 1 or v_matching_assignment_count <> 1 then
    raise exception 'exclusive_branch_manager_assignment_required' using errcode = '42501';
  end if;

  select ap.role, ap.is_active
  into v_previous_role, v_previous_active
  from public.admin_profiles ap
  where ap.user_id = p_target_user_id
  for update;
  if not found then
    raise exception 'existing_target_profile_required' using errcode = 'P0002';
  end if;
  if v_previous_role = 'owner' then
    raise exception 'owner_profile_is_not_editable' using errcode = '55000';
  end if;
  if v_previous_role = 'sales_admin' and v_previous_active is true then
    return jsonb_build_object(
      'ok', true, 'changed', false, 'role', 'sales_admin',
      'is_active', true, 'tenant_id', p_tenant_id, 'branch_id', p_branch_id
    );
  end if;

  update public.admin_profiles
  set role = 'sales_admin', is_active = true, updated_at = now()
  where user_id = p_target_user_id;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (
    p_actor_user_id, 'activate_branch_manager_sales_admin', 'admin_profile',
    p_target_user_id::text,
    jsonb_build_object(
      'tenant_id', p_tenant_id,
      'branch_id', p_branch_id,
      'target_user_id', p_target_user_id,
      'previous_role', v_previous_role,
      'previous_is_active', v_previous_active,
      'next_role', 'sales_admin',
      'next_is_active', true
    )
  );

  return jsonb_build_object(
    'ok', true, 'changed', true, 'role', 'sales_admin',
    'is_active', true, 'tenant_id', p_tenant_id, 'branch_id', p_branch_id
  );
end;
$function$;

revoke all on function public.dlice_activate_branch_manager_sales_admin_audited(uuid, uuid, uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.dlice_activate_branch_manager_sales_admin_audited(uuid, uuid, uuid, uuid)
  to service_role;

comment on function public.dlice_activate_branch_manager_sales_admin_audited(uuid, uuid, uuid, uuid)
  is 'Owner-audited activation of an existing confirmed single-tenant branch manager profile; leaves global permissions unchanged.';

commit;
