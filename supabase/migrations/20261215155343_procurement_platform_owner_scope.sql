-- Platform Owner scope for Procurement requisitions.
-- The Edge Function independently validates active profile, app_metadata.platform_owner,
-- and DLICE_PLATFORM_OWNER_USER_IDS before invoking these service-role-only RPCs.
-- This DB guard repeats the active profile + server-controlled Auth metadata checks.
create or replace function public.procurement_assert_requisition_actor(
  p_actor_user_id uuid,
  p_tenant_id uuid,
  p_branch_id uuid,
  p_action text,
  p_requester_user_id uuid default null
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_is_platform_owner boolean := false;
  v_has_scope boolean := false;
begin
  if p_actor_user_id is null or p_tenant_id is null or p_branch_id is null then
    raise exception 'PROCUREMENT_REQUISITION_ACTOR_SCOPE_REQUIRED';
  end if;

  if not exists (
    select 1 from public.branches b
    where b.id = p_branch_id
      and b.tenant_id = p_tenant_id
      and b.status = 'active'
  ) then
    raise exception 'PROCUREMENT_REQUISITION_BRANCH_TENANT_MISMATCH';
  end if;

  -- Platform Owner bypass is accepted only when BOTH the active Owner profile
  -- and Supabase Auth app_metadata flag are present. The Edge Function additionally
  -- enforces the UUID allowlist before it calls this service-role-only RPC.
  select exists (
    select 1
    from public.admin_profiles ap
    join auth.users au on au.id = ap.user_id
    where ap.user_id = p_actor_user_id
      and ap.role = 'owner'
      and ap.is_active = true
      and coalesce(au.raw_app_meta_data ->> 'platform_owner', 'false') = 'true'
  ) into v_is_platform_owner;

  if not v_is_platform_owner
     and not public.pos_actor_can_access_branch(p_actor_user_id, p_tenant_id, p_branch_id) then
    raise exception 'PROCUREMENT_REQUISITION_BRANCH_ACCESS_DENIED';
  end if;

  select v_is_platform_owner or exists (
    select 1
    from public.tenant_memberships tm
    where tm.user_id = p_actor_user_id
      and tm.tenant_id = p_tenant_id
      and tm.status = 'active'
      and (
        tm.role in ('tenant_owner', 'tenant_admin')
        or tm.permissions @> '["procurement"]'::jsonb
        or tm.permissions @> '["*"]'::jsonb
      )
  ) into v_has_scope;

  if not v_has_scope then
    raise exception 'PROCUREMENT_REQUISITION_PERMISSION_DENIED';
  end if;

  if p_action in ('approve', 'reject', 'convert') and not v_is_platform_owner then
    raise exception 'PROCUREMENT_REQUISITION_OWNER_APPROVAL_REQUIRED';
  end if;

  if p_action in ('approve', 'reject') and p_requester_user_id = p_actor_user_id then
    raise exception 'PROCUREMENT_REQUISITION_APPROVAL_SOD_DENIED';
  end if;

  if p_action = 'cancel'
     and p_requester_user_id is distinct from p_actor_user_id
     and not v_is_platform_owner then
    raise exception 'PROCUREMENT_REQUISITION_CANCEL_SCOPE_DENIED';
  end if;
end;
$$;

revoke all on function public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)
  from public, anon, authenticated;
grant execute on function public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid)
  to service_role;
