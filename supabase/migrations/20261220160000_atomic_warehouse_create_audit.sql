-- Make warehouse creation and its audit event one atomic, tenant-scoped operation.
create or replace function public.erp_create_warehouse_with_audit(
  p_actor_user_id uuid,
  p_branch_id uuid,
  p_code text,
  p_name text,
  p_warehouse_type text,
  p_is_default boolean
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_tenant_id uuid;
  v_warehouse public.warehouses%rowtype;
begin
  if (auth.jwt() ->> 'role') is distinct from 'service_role' then
    raise exception 'service_role_required' using errcode = '42501';
  end if;

  if p_actor_user_id is null
     or not exists (select 1 from auth.users u where u.id = p_actor_user_id) then
    raise exception 'valid_actor_required' using errcode = '22023';
  end if;

  if p_code is null or p_code !~ '^[A-Z0-9_-]{2,40}$'
     or p_name is null or length(trim(p_name)) < 2 or length(trim(p_name)) > 120
     or p_warehouse_type is null
     or p_warehouse_type not in ('central','branch','cold_storage','transit') then
    raise exception 'invalid_warehouse_input' using errcode = '22023';
  end if;

  select b.tenant_id
    into v_tenant_id
  from public.branches b
  where b.id = p_branch_id
    and b.status = 'active'
  for share;

  if v_tenant_id is null then
    raise exception 'active_branch_not_found' using errcode = '23503';
  end if;

  if not exists (
    select 1
    from public.tenant_memberships tm
    where tm.tenant_id = v_tenant_id
      and tm.user_id = p_actor_user_id
      and tm.status = 'active'
      and tm.role in ('tenant_owner','tenant_admin')
  ) then
    raise exception 'tenant_owner_or_admin_required' using errcode = '42501';
  end if;

  insert into public.warehouses (
    tenant_id, branch_id, code, name, warehouse_type, is_default
  ) values (
    v_tenant_id, p_branch_id, p_code, trim(p_name), p_warehouse_type, coalesce(p_is_default,false)
  )
  returning * into v_warehouse;

  insert into public.admin_audit_logs (
    actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_actor_user_id,
    'erp_warehouse_created',
    'warehouse',
    v_warehouse.id::text,
    jsonb_build_object(
      'tenant_id', v_tenant_id,
      'branch_id', p_branch_id,
      'code', v_warehouse.code,
      'warehouse_type', v_warehouse.warehouse_type,
      'is_default', v_warehouse.is_default
    )
  );

  return jsonb_build_object(
    'warehouse', to_jsonb(v_warehouse),
    'audit_recorded', true
  );
end;
$function$;

revoke all on function public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)
  from public, anon, authenticated;
grant execute on function public.erp_create_warehouse_with_audit(uuid,uuid,text,text,text,boolean)
  to service_role;
