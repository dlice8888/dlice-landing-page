-- Keep this RPC SECURITY INVOKER. The trusted Edge Function verifies
-- Platform Owner claims and the target Auth confirmation through the Auth Admin API.
-- This avoids granting service_role SELECT on auth.users or introducing a
-- SECURITY DEFINER function in the exposed public schema.
-- Owner-audited transition and idempotent re-attestation for an existing Cashier/POS member.
-- A no-op verification writes a distinct audit event without claiming permissions changed.
-- This does not create Auth users or edit Auth metadata; the target must already be confirmed and actively joined.
create or replace function public.dlice_set_tenant_cashier_access_atomic(
 p_actor_user_id uuid,
 p_branch_id uuid,
 p_target_user_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path=''
as $cashier_access$
declare
 v_tenant_id uuid;
 v_branch_status text;
 v_tenant_status text;
 v_actor_role text;
 v_actor_active boolean;
 v_profile_role text;
 v_profile_permissions jsonb;
 v_profile_active boolean;
 v_membership_id uuid;
 v_membership_role text;
 v_membership_permissions jsonb;
 v_membership_status text;
 v_assignment_count integer;
 v_assignment_branch_id uuid;
 v_job_position_id uuid;
 v_job_code text;
 v_job_permissions jsonb;
 v_job_active boolean;
 v_changed boolean := false;
begin
 if coalesce(auth.jwt()->>'role','') <> 'service_role' then
  raise exception 'service_role_required' using errcode='42501';
 end if;
 if p_actor_user_id is null or p_branch_id is null or p_target_user_id is null then
  raise exception 'cashier_access_required_ids' using errcode='22023';
 end if;

 select ap.role,ap.is_active
 into v_actor_role,v_actor_active
 from public.admin_profiles ap
 where ap.user_id=p_actor_user_id
 for update;
 if not found or v_actor_role<>'owner' or v_actor_active is not true then
  raise exception 'platform_owner_required' using errcode='42501';
 end if;

 select b.tenant_id,b.status,t.status
 into v_tenant_id,v_branch_status,v_tenant_status
 from public.branches b
 join public.tenants t on t.id=b.tenant_id
 where b.id=p_branch_id
 for share of b,t;
 if not found or v_branch_status not in ('active','planned')
    or v_tenant_status not in ('active','trial') then
  raise exception 'cashier_branch_tenant_not_assignable' using errcode='55000';
 end if;

 select role,permissions,is_active
 into v_profile_role,v_profile_permissions,v_profile_active
 from public.admin_profiles
 where user_id=p_target_user_id
 for update;
 if not found or v_profile_active is not true or v_profile_role='owner' then
  raise exception 'cashier_staff_profile_not_assignable' using errcode='P0002';
 end if;

 select id,role,permissions,status
 into v_membership_id,v_membership_role,v_membership_permissions,v_membership_status
 from public.tenant_memberships
 where tenant_id=v_tenant_id and user_id=p_target_user_id
 for update;
 if not found or v_membership_status<>'active' then
  raise exception 'active_tenant_membership_required' using errcode='42501';
 end if;

 if exists (
  select 1 from public.tenant_memberships
  where user_id=p_target_user_id and status='active'
    and role in ('tenant_owner','tenant_admin')
 ) then
  raise exception 'tenant_admin_cannot_be_cashier' using errcode='23514';
 end if;

 select count(*)::integer into v_assignment_count
 from public.branch_assignments ba
 where ba.user_id=p_target_user_id
   and ba.employment_status='active'
   and ba.starts_on<=current_date
   and (ba.ends_on is null or ba.ends_on>=current_date);

 select ba.branch_id,ba.job_position_id,jp.code,jp.default_permissions,jp.is_active
 into v_assignment_branch_id,v_job_position_id,v_job_code,v_job_permissions,v_job_active
 from public.branch_assignments ba
 join public.branches b on b.id=ba.branch_id
 join public.job_positions jp on jp.id=ba.job_position_id
 where ba.user_id=p_target_user_id
   and ba.employment_status='active'
   and ba.starts_on<=current_date
   and (ba.ends_on is null or ba.ends_on>=current_date)
 order by ba.updated_at desc,ba.created_at desc
 limit 1;

 if v_assignment_count<>1 or v_assignment_branch_id is distinct from p_branch_id
    or v_job_code<>'cashier' or v_job_permissions is distinct from '["pos"]'::jsonb
    or v_job_active is not true then
  raise exception 'cashier_assignment_not_exclusive_or_invalid' using errcode='23514';
 end if;

 if v_membership_role='cashier'
    and v_membership_permissions='["pos"]'::jsonb
    and v_profile_role='branch_worker'
    and coalesce(v_profile_permissions,'[]'::jsonb)='["pos"]'::jsonb then
  -- Explicit Owner re-attestation is auditable even when the desired state already exists.
  -- This is a verification event, not a fabricated permission transition.
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(
   p_actor_user_id,'tenant_membership_cashier_access_verified','tenant_membership',v_membership_id::text,
   jsonb_build_object(
    'tenant_id',v_tenant_id,'branch_id',p_branch_id,'target_user_id',p_target_user_id,
    'role','cashier','permissions','["pos"]'::jsonb,'profile_role','branch_worker',
    'verification_only',true,'job_position_id',v_job_position_id
   )
  );
  return jsonb_build_object(
   'ok',true,'changed',false,'verified',true,'tenant_id',v_tenant_id,'branch_id',p_branch_id,
   'user_id',p_target_user_id,'role','cashier','permissions','["pos"]'::jsonb,
   'profile_role','branch_worker'
  );
 end if;

 if v_membership_role is distinct from 'cashier'
    or v_membership_permissions is distinct from '["pos"]'::jsonb then
  update public.tenant_memberships
  set role='cashier',permissions='["pos"]'::jsonb,updated_at=now()
  where id=v_membership_id;
  v_changed := true;
 end if;

 if v_profile_role is distinct from 'branch_worker' then
  perform public.dlice_update_admin_profile_role_audited(
   p_actor_user_id,p_target_user_id,'branch_worker'
  );
  v_changed := true;
 end if;
 if coalesce(v_profile_permissions,'[]'::jsonb) is distinct from '["pos"]'::jsonb then
  perform public.dlice_update_admin_permissions_audited(
   p_actor_user_id,p_target_user_id,'["pos"]'::jsonb
  );
  v_changed := true;
 end if;

 if v_changed then
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(
   p_actor_user_id,'tenant_membership_cashier_access_updated','tenant_membership',v_membership_id::text,
   jsonb_build_object(
    'tenant_id',v_tenant_id,'branch_id',p_branch_id,'target_user_id',p_target_user_id,
    'previous_role',v_membership_role,'previous_permissions',coalesce(v_membership_permissions,'[]'::jsonb),
    'next_role','cashier','next_permissions','["pos"]'::jsonb,
    'job_position_id',v_job_position_id
   )
  );
 end if;

 return jsonb_build_object(
  'ok',true,'changed',v_changed,'tenant_id',v_tenant_id,'branch_id',p_branch_id,
  'user_id',p_target_user_id,'role','cashier','permissions','["pos"]'::jsonb,
  'profile_role','branch_worker','job_position_id',v_job_position_id
 );
end;
$cashier_access$;

revoke all on function public.dlice_set_tenant_cashier_access_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.dlice_set_tenant_cashier_access_atomic(uuid,uuid,uuid) to service_role;

revoke all on function public.dlice_set_tenant_cashier_access_atomic(uuid,uuid,uuid)
  from public, anon, authenticated;
grant execute on function public.dlice_set_tenant_cashier_access_atomic(uuid,uuid,uuid)
  to service_role;
comment on function public.dlice_set_tenant_cashier_access_atomic(uuid,uuid,uuid)
  is 'Owner-only Cashier/POS access attestation invoked by the trusted Edge Function after Auth Admin confirmation; SECURITY INVOKER, pinned empty search_path, service_role-only EXECUTE.';
