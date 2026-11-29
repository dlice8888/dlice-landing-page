-- D' Lice FnB OS: tenant account classification, fail-closed standard default.
-- Staging migration only. Existing tenants remain standard until an authorized HQ actor reclassifies them.
alter table public.tenants
  add column if not exists account_type text not null default 'standard';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.tenants'::regclass
      and conname = 'tenants_account_type_check'
  ) then
    alter table public.tenants
      add constraint tenants_account_type_check
      check (account_type in ('standard', 'reseller')) not valid;
  end if;
end $$;

alter table public.tenants validate constraint tenants_account_type_check;

create table if not exists public.tenant_account_type_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  previous_account_type text not null check (previous_account_type in ('standard','reseller')),
  next_account_type text not null check (next_account_type in ('standard','reseller')),
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  reason text not null check (length(btrim(reason)) between 8 and 500),
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
  created_at timestamptz not null default now(),
  unique (tenant_id, idempotency_key)
);

create index if not exists tenant_account_type_events_tenant_created_idx
  on public.tenant_account_type_events (tenant_id, created_at desc);

alter table public.tenant_account_type_events enable row level security;
drop policy if exists tenant_account_type_events_deny_direct_client_access
  on public.tenant_account_type_events;
create policy tenant_account_type_events_deny_direct_client_access
  on public.tenant_account_type_events for all to anon, authenticated
  using (false) with check (false);
revoke all on public.tenant_account_type_events from public, anon, authenticated;
grant all on public.tenant_account_type_events to service_role;

create or replace function public.prevent_tenant_account_type_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = '42501', message = 'TENANT_ACCOUNT_TYPE_EVENT_IMMUTABLE';
end;
$$;
revoke all on function public.prevent_tenant_account_type_event_mutation() from public, anon, authenticated, service_role;
drop trigger if exists tenant_account_type_events_immutable on public.tenant_account_type_events;
create trigger tenant_account_type_events_immutable
before update or delete on public.tenant_account_type_events
for each row execute function public.prevent_tenant_account_type_event_mutation();

create or replace function public.set_tenant_account_type_atomic(
  p_tenant_id uuid,
  p_account_type text,
  p_actor_user_id uuid,
  p_reason text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant public.tenants%rowtype;
  v_event public.tenant_account_type_events%rowtype;
  v_authorized boolean;
begin
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'SERVICE_ROLE_REQUIRED';
  end if;
  if p_tenant_id is null or p_actor_user_id is null
     or p_account_type is null or p_account_type not in ('standard','reseller')
     or p_reason is null or length(btrim(p_reason)) not between 8 and 500
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
    raise exception using errcode = '22023', message = 'TENANT_ACCOUNT_TYPE_INPUT_INVALID';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text || ':' || p_idempotency_key, 0));
  select * into v_event
  from public.tenant_account_type_events
  where tenant_id = p_tenant_id and idempotency_key = p_idempotency_key;
  if found then
    if v_event.next_account_type <> p_account_type
       or v_event.actor_user_id <> p_actor_user_id
       or v_event.reason <> btrim(p_reason) then
      raise exception using errcode = '23505', message = 'TENANT_ACCOUNT_TYPE_IDEMPOTENCY_MISMATCH';
    end if;
    return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', v_event.next_account_type,
      'event_id', v_event.id, 'idempotent_replay', true);
  end if;

  select * into v_tenant from public.tenants where id = p_tenant_id for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'TENANT_NOT_FOUND';
  end if;

  select exists (
    select 1 from public.tenant_memberships tm
    where tm.tenant_id = p_tenant_id and tm.user_id = p_actor_user_id
      and tm.status = 'active' and tm.role in ('tenant_owner','tenant_admin')
    union all
    select 1 from public.admin_profiles ap
    where ap.user_id = p_actor_user_id and ap.is_active = true and ap.role = 'owner'
  ) into v_authorized;
  if not v_authorized then
    raise exception using errcode = '42501', message = 'TENANT_ACCOUNT_TYPE_HQ_AUTHORITY_REQUIRED';
  end if;

  if v_tenant.account_type = p_account_type then
    return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', v_tenant.account_type,
      'event_id', null, 'unchanged', true, 'idempotent_replay', false);
  end if;

  update public.tenants
    set account_type = p_account_type, updated_at = now()
    where id = p_tenant_id;

  insert into public.tenant_account_type_events
    (tenant_id, previous_account_type, next_account_type, actor_user_id, reason, idempotency_key)
  values
    (p_tenant_id, v_tenant.account_type, p_account_type, p_actor_user_id, btrim(p_reason), btrim(p_idempotency_key))
  returning * into v_event;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (p_actor_user_id, 'tenant_account_type_changed', 'tenant', p_tenant_id::text,
    jsonb_build_object('previous_account_type', v_tenant.account_type,
      'next_account_type', p_account_type, 'reason', btrim(p_reason), 'event_id', v_event.id));

  return jsonb_build_object('tenant_id', p_tenant_id, 'account_type', p_account_type,
    'event_id', v_event.id, 'idempotent_replay', false);
end;
$$;

revoke all on function public.set_tenant_account_type_atomic(uuid,text,uuid,text,text)
  from public, anon, authenticated;
grant execute on function public.set_tenant_account_type_atomic(uuid,text,uuid,text,text)
  to service_role;
