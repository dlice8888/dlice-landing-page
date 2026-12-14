-- Restore server-only ACLs for tables created after the original deny migration.
-- Existing RLS deny policies remain in place; this removes the unnecessary client
-- table privileges and makes future postgres-owned public tables default-deny.
begin;

alter default privileges for role postgres in schema public
  revoke all privileges on tables from anon, authenticated;

revoke all privileges on table
  public.backup_restore_runs,
  public.branch_settings,
  public.integration_connections,
  public.integration_outbox,
  public.inventory_waste_events,
  public.kitchen_ticket_items,
  public.kitchen_tickets,
  public.offline_sync_receipts,
  public.order_stock_consumptions,
  public.pos_idempotency_requests,
  public.product_modifiers,
  public.recipe_substitutions,
  public.shift_handover_records,
  public.tenant_invites,
  public.tenant_memberships,
  public.tenants,
  public.warehouses
from anon, authenticated;

-- The POS browser adapter must never read public.tenants directly. This narrowly
-- scoped RPC exposes only account_type to an authenticated tenant member or
-- platform Owner; all payment decisions remain enforced again by atomic DB RPCs.
create or replace function public.pos_resolve_tenant_account_type(p_tenant_id uuid)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_user_id uuid;
  v_account_type text;
  v_platform_owner boolean;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception using errcode = '42501', message = 'POS_ACCOUNT_TYPE_AUTH_REQUIRED';
  end if;

  v_platform_owner := coalesce(auth.jwt() -> 'app_metadata' ->> 'platform_owner', 'false') = 'true';
  if not v_platform_owner and not exists (
    select 1
    from public.tenant_memberships tm
    where tm.tenant_id = p_tenant_id
      and tm.user_id = v_user_id
      and tm.status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'POS_TENANT_MEMBERSHIP_REQUIRED';
  end if;

  select t.account_type
    into v_account_type
  from public.tenants t
  where t.id = p_tenant_id
    and t.status in ('active', 'trial');

  if not found or v_account_type not in ('standard', 'reseller') then
    raise exception using errcode = '42501', message = 'POS_ACCOUNT_TYPE_LOOKUP_FAILED';
  end if;

  return v_account_type;
end;
$$;

revoke all privileges on function public.pos_resolve_tenant_account_type(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.pos_resolve_tenant_account_type(uuid)
  to authenticated;

commit;
