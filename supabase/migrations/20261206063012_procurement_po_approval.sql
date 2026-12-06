begin;

alter table public.purchase_orders
  add column if not exists version integer not null default 1,
  add column if not exists submitted_at timestamptz,
  add column if not exists issued_at timestamptz,
  add column if not exists cancelled_at timestamptz;

alter table public.purchase_orders
  drop constraint if exists purchase_orders_status_check;
alter table public.purchase_orders
  add constraint purchase_orders_status_check
  check (status in ('draft','submitted','approved','rejected','ordered','partially_received','received','cancelled'));

alter table public.purchase_order_items
  add column if not exists category_snapshot text;
update public.purchase_order_items i
set category_snapshot = lower(coalesce(nullif(btrim(v.category),''),'uncategorized'))
from public.inventory_items v
where v.id = i.inventory_item_id
  and i.category_snapshot is null;
alter table public.purchase_order_items
  alter column category_snapshot set not null;

create or replace function public.set_purchase_order_item_category_snapshot()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  select lower(coalesce(nullif(btrim(i.category),''),'uncategorized'))
    into new.category_snapshot
  from public.inventory_items i
  where i.id = new.inventory_item_id;
  if new.category_snapshot is null then
    raise exception using errcode='23503', message='PURCHASE_ORDER_INVENTORY_ITEM_REQUIRED';
  end if;
  return new;
end;
$$;
drop trigger if exists purchase_order_item_category_snapshot on public.purchase_order_items;
create trigger purchase_order_item_category_snapshot
before insert or update of inventory_item_id,category_snapshot on public.purchase_order_items
for each row execute function public.set_purchase_order_item_category_snapshot();
revoke all on function public.set_purchase_order_item_category_snapshot() from public,anon,authenticated;

create table if not exists public.procurement_purchase_order_approval_policies (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid,
  category_id text not null check (category_id='*' or (category_id=lower(btrim(category_id)) and category_id<>'')),
  min_amount_idr bigint not null default 0 check (min_amount_idr>=0),
  max_amount_idr bigint check (max_amount_idr is null or max_amount_idr>=min_amount_idr),
  priority integer not null default 0,
  required_role text not null check (length(btrim(required_role)) between 1 and 80),
  required_approvals integer not null check (required_approvals between 1 and 2),
  status text not null default 'draft' check (status in ('draft','approved','revoked')),
  effective_from timestamptz not null default now(),
  effective_to timestamptz,
  policy_version integer not null default 1 check (policy_version>0),
  create_idempotency_key text,
  created_by uuid references auth.users(id) on delete restrict,
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  check (effective_to is null or effective_to>=effective_from),
  check (status<>'approved' or (approved_by is not null and approved_at is not null))
);
alter table public.procurement_purchase_order_approval_policies
  add constraint procurement_po_policy_create_idempotency_unique
  unique (tenant_id,create_idempotency_key);
create index if not exists procurement_po_approval_policy_lookup_idx
  on public.procurement_purchase_order_approval_policies
    (tenant_id,status,branch_id,category_id,priority desc,effective_from desc);
alter table public.procurement_purchase_order_approval_policies enable row level security;
alter table public.procurement_purchase_order_approval_policies force row level security;
revoke all on public.procurement_purchase_order_approval_policies from public,anon,authenticated;
grant select,insert,update,delete on public.procurement_purchase_order_approval_policies to service_role;

create table if not exists public.procurement_purchase_order_transitions (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  purchase_order_id uuid not null references public.purchase_orders(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('submit','approve','reject','issue','cancel')),
  decision text,
  reason text not null default '',
  idempotency_key text not null check (length(idempotency_key) between 8 and 160),
  expected_version integer not null check (expected_version>=0),
  version_before integer not null,
  version_after integer not null,
  status_after text not null,
  approval_count integer not null default 0 check (approval_count between 0 and 2),
  policy_snapshot_version text,
  policy_snapshot jsonb not null default '[]'::jsonb check (jsonb_typeof(policy_snapshot)='array'),
  audit_event_id uuid not null references public.admin_audit_logs(id) on delete restrict,
  response jsonb not null check (jsonb_typeof(response)='object'),
  created_at timestamptz not null default now(),
  foreign key (tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  unique (tenant_id,idempotency_key)
);
create index if not exists procurement_po_transition_history_idx
  on public.procurement_purchase_order_transitions(tenant_id,purchase_order_id,created_at,id);
alter table public.procurement_purchase_order_transitions enable row level security;
alter table public.procurement_purchase_order_transitions force row level security;
revoke all on public.procurement_purchase_order_transitions from public,anon,authenticated;
grant select,insert on public.procurement_purchase_order_transitions to service_role;

create or replace function public.procurement_create_purchase_order_approval_policy(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_category_id text,
  p_min_amount_idr bigint,
  p_max_amount_idr bigint,
  p_priority integer,
  p_required_role text,
  p_required_approvals integer,
  p_actor_user_id uuid,
  p_idempotency_key text default null
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_policy public.procurement_purchase_order_approval_policies%rowtype;
  v_idempotency_key text;
begin
  if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null
     or p_category_id is null or length(btrim(p_category_id))=0
     or p_category_id<>'*' and p_category_id<>lower(btrim(p_category_id))
     or p_min_amount_idr is null or p_min_amount_idr<0
     or p_priority is null or p_required_role is null or length(btrim(p_required_role))=0
     or p_required_approvals is null or p_required_approvals not between 1 and 2
     or (p_max_amount_idr is not null and p_max_amount_idr<p_min_amount_idr) then
    raise exception using errcode='22023', message='PROCUREMENT_PO_POLICY_INVALID_INPUT';
  end if;
  if not exists (
    select 1 from public.branches b where b.id=p_branch_id and b.tenant_id=p_tenant_id and b.status='active'
  ) then
    raise exception using errcode='42501', message='PROCUREMENT_PO_TENANT_SCOPE_DENIED';
  end if;
  if not exists (
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role='tenant_owner'
  ) then
    raise exception using errcode='42501', message='PROCUREMENT_PO_TENANT_OWNER_REQUIRED';
  end if;

  v_idempotency_key := case when p_idempotency_key is null
    then gen_random_uuid()::text else btrim(p_idempotency_key) end;
  if length(v_idempotency_key) not between 8 and 160 then
    raise exception using errcode='22023', message='PROCUREMENT_PO_POLICY_IDEMPOTENCY_INVALID';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||v_idempotency_key,0));
  select * into v_policy
  from public.procurement_purchase_order_approval_policies p
  where p.tenant_id=p_tenant_id and p.create_idempotency_key=v_idempotency_key;
  if found then
    if v_policy.created_by is distinct from p_actor_user_id
       or v_policy.branch_id is distinct from p_branch_id
       or v_policy.category_id is distinct from p_category_id
       or v_policy.min_amount_idr is distinct from p_min_amount_idr
       or v_policy.max_amount_idr is distinct from p_max_amount_idr
       or v_policy.priority is distinct from p_priority
       or v_policy.required_role is distinct from btrim(p_required_role)
       or v_policy.required_approvals is distinct from p_required_approvals then
      raise exception using errcode='23505', message='PROCUREMENT_PO_POLICY_IDEMPOTENCY_KEY_REUSED';
    end if;
    return jsonb_build_object('policy_id',v_policy.id,'status',v_policy.status,
      'tenant_id',v_policy.tenant_id,'branch_id',v_policy.branch_id,
      'policy_version',v_policy.policy_version,'created',false);
  end if;

  insert into public.procurement_purchase_order_approval_policies(
    tenant_id,branch_id,category_id,min_amount_idr,max_amount_idr,priority,
    required_role,required_approvals,status,policy_version,create_idempotency_key,created_by
  ) values (
    p_tenant_id,p_branch_id,p_category_id,p_min_amount_idr,p_max_amount_idr,p_priority,
    btrim(p_required_role),p_required_approvals,'draft',1,v_idempotency_key,p_actor_user_id
  ) returning * into v_policy;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.purchase_order_policy.created',
    'purchase_order_approval_policy',v_policy.id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'category_id',v_policy.category_id,'min_amount_idr',v_policy.min_amount_idr,
      'max_amount_idr',v_policy.max_amount_idr,'required_role',v_policy.required_role,
      'required_approvals',v_policy.required_approvals));
  return jsonb_build_object('policy_id',v_policy.id,'status',v_policy.status,
    'tenant_id',v_policy.tenant_id,'branch_id',v_policy.branch_id,
    'policy_version',v_policy.policy_version,'created',true);
end;
$$;
revoke all on function public.procurement_create_purchase_order_approval_policy(uuid,uuid,text,bigint,bigint,integer,text,integer,uuid,text)
  from public,anon,authenticated;
grant execute on function public.procurement_create_purchase_order_approval_policy(uuid,uuid,text,bigint,bigint,integer,text,integer,uuid,text)
  to service_role;

create or replace function public.procurement_approve_purchase_order_approval_policy(
  p_policy_id uuid,
  p_actor_user_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_policy public.procurement_purchase_order_approval_policies%rowtype;
begin
  if p_policy_id is null or p_actor_user_id is null then
    raise exception using errcode='22023', message='PROCUREMENT_PO_POLICY_INVALID_INPUT';
  end if;
  select * into v_policy
  from public.procurement_purchase_order_approval_policies p
  where p.id=p_policy_id
  for update;
  if not found then
    raise exception using errcode='P0002', message='PROCUREMENT_PO_POLICY_NOT_FOUND';
  end if;
  if not exists (
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_policy.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role='tenant_owner'
  ) then
    raise exception using errcode='42501', message='PROCUREMENT_PO_TENANT_OWNER_REQUIRED';
  end if;
  if v_policy.created_by=p_actor_user_id then
    raise exception using errcode='42501', message='PROCUREMENT_PO_POLICY_APPROVER_INDEPENDENT_REQUIRED';
  end if;
  if v_policy.status<>'draft' then
    raise exception using errcode='23514', message='PROCUREMENT_PO_POLICY_NOT_DRAFT';
  end if;
  if exists (
    select 1 from public.procurement_purchase_order_approval_policies p
    where p.tenant_id=v_policy.tenant_id and p.status='approved'
      and p.id<>v_policy.id and p.branch_id is not distinct from v_policy.branch_id
      and p.category_id=v_policy.category_id and p.priority=v_policy.priority
      and p.effective_from=v_policy.effective_from
      and p.min_amount_idr<=coalesce(v_policy.max_amount_idr,9223372036854775807)
      and coalesce(p.max_amount_idr,9223372036854775807)>=v_policy.min_amount_idr
  ) then
    raise exception using errcode='23514', message='PROCUREMENT_PO_APPROVAL_POLICY_AMBIGUOUS';
  end if;

  update public.procurement_purchase_order_approval_policies
  set status='approved',approved_by=p_actor_user_id,approved_at=now(),updated_at=now()
  where id=v_policy.id
  returning * into v_policy;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.purchase_order_policy.approved',
    'purchase_order_approval_policy',v_policy.id::text,
    jsonb_build_object('tenant_id',v_policy.tenant_id,'branch_id',v_policy.branch_id,
      'policy_version',v_policy.policy_version,'created_by',v_policy.created_by));
  return jsonb_build_object('policy_id',v_policy.id,'status',v_policy.status,
    'approved_by',v_policy.approved_by,'policy_version',v_policy.policy_version);
end;
$$;
revoke all on function public.procurement_approve_purchase_order_approval_policy(uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.procurement_approve_purchase_order_approval_policy(uuid,uuid)
  to service_role;

create or replace function public.procurement_transition_purchase_order_atomic(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_purchase_order_id uuid,
  p_actor_user_id uuid,
  p_action text,
  p_decision text,
  p_reason text,
  p_expected_version integer,
  p_idempotency_key text
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_po public.purchase_orders%rowtype;
  v_membership public.tenant_memberships%rowtype;
  v_tenant_id uuid;
  v_existing public.procurement_purchase_order_transitions%rowtype;
  v_policy public.procurement_purchase_order_approval_policies%rowtype;
  v_line record;
  v_policy_snapshot jsonb := '[]'::jsonb;
  v_policy_version text;
  v_required_roles text[] := array[]::text[];
  v_required_approvals integer := 0;
  v_approval_count integer := 0;
  v_candidate_count integer;
  v_line_total bigint;
  v_line_count integer := 0;
  v_status text;
  v_reason text := btrim(coalesce(p_reason,''));
  v_transition_id uuid := gen_random_uuid();
  v_audit_event_id uuid;
  v_response jsonb;
  v_existing_approval boolean;
begin
  if p_tenant_id is null or p_branch_id is null or p_purchase_order_id is null
     or p_actor_user_id is null or p_expected_version is null or p_expected_version<0
     or p_action is null or p_action not in ('submit','approve','reject','issue','cancel')
     or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 160 then
    raise exception using errcode='22023', message='PROCUREMENT_PO_INVALID_INPUT';
  end if;
  if (p_action='approve' and p_decision is distinct from 'approve')
     or (p_action='reject' and p_decision is distinct from 'reject')
     or (p_action not in ('approve','reject') and p_decision is not null) then
    raise exception using errcode='22023', message='PROCUREMENT_PO_INVALID_DECISION';
  end if;
  if p_action in ('approve','reject','cancel') and length(v_reason)<8 then
    raise exception using errcode='22023', message='PROCUREMENT_PO_REASON_REQUIRED';
  end if;

  select b.tenant_id into v_tenant_id
  from public.branches b
  where b.id=p_branch_id and b.status='active';
  if not found or v_tenant_id<>p_tenant_id then
    raise exception using errcode='42501', message='PROCUREMENT_PO_TENANT_SCOPE_DENIED';
  end if;

  select * into v_po
  from public.purchase_orders po
  where po.id=p_purchase_order_id and po.branch_id=p_branch_id
  for update;
  if not found then
    raise exception using errcode='P0002', message='PURCHASE_ORDER_NOT_FOUND';
  end if;
  if v_po.requested_by is null then
    raise exception using errcode='23514', message='PURCHASE_ORDER_REQUESTER_REQUIRED';
  end if;

  select * into v_membership
  from public.tenant_memberships tm
  where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id and tm.status='active';
  if not found then
    raise exception using errcode='42501', message='PROCUREMENT_PO_ACTIVE_TENANT_MEMBERSHIP_REQUIRED';
  end if;
  if v_membership.role not in ('tenant_owner','tenant_admin')
     and not exists (
       select 1 from public.branch_assignments ba
       where ba.branch_id=p_branch_id and ba.user_id=p_actor_user_id
         and ba.employment_status='active' and ba.starts_on<=current_date
         and (ba.ends_on is null or ba.ends_on>=current_date)
     ) then
    raise exception using errcode='42501', message='PROCUREMENT_PO_BRANCH_ASSIGNMENT_REQUIRED';
  end if;

  select * into v_existing
  from public.procurement_purchase_order_transitions t
  where t.tenant_id=p_tenant_id and t.idempotency_key=btrim(p_idempotency_key);
  if found then
    if v_existing.purchase_order_id<>p_purchase_order_id
       or v_existing.actor_user_id<>p_actor_user_id
       or v_existing.action<>p_action
       or v_existing.decision is distinct from p_decision
       or v_existing.reason<>v_reason
       or v_existing.expected_version<>p_expected_version then
      raise exception using errcode='23505', message='PROCUREMENT_PO_IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_existing.response;
  end if;

  if v_po.version<>p_expected_version then
    raise exception using errcode='40001', message='PROCUREMENT_PO_VERSION_STALE';
  end if;

  if p_action in ('submit','issue','cancel') then
    if v_membership.role not in ('tenant_owner','tenant_admin')
       and not (coalesce(v_membership.permissions,'[]'::jsonb) ? 'procurement')
       and not (coalesce(v_membership.permissions,'[]'::jsonb) ? '*') then
      raise exception using errcode='42501', message='PROCUREMENT_PO_PERMISSION_REQUIRED';
    end if;
  end if;

  if p_action in ('submit','approve','reject') then
    select count(*),coalesce(sum(i.line_total_idr),0)::bigint
      into v_line_count,v_line_total
    from public.purchase_order_items i
    where i.purchase_order_id=v_po.id;
    if v_line_count=0 or v_line_total<>v_po.subtotal_idr then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TOTAL_MISMATCH';
    end if;

    for v_line in
      select i.category_snapshot, sum(i.line_total_idr)::bigint as amount_idr
      from public.purchase_order_items i
      where i.purchase_order_id=v_po.id
      group by i.category_snapshot
      order by i.category_snapshot
    loop
      select p.* into v_policy
      from public.procurement_purchase_order_approval_policies p
      where p.tenant_id=p_tenant_id and p.status='approved'
        and (p.branch_id is null or p.branch_id=p_branch_id)
        and (p.category_id='*' or p.category_id=v_line.category_snapshot)
        and p.min_amount_idr<=v_line.amount_idr
        and (p.max_amount_idr is null or p.max_amount_idr>=v_line.amount_idr)
        and p.effective_from<=now() and (p.effective_to is null or p.effective_to>=now())
      order by p.priority desc,(p.branch_id is not null) desc,
        (p.category_id<>'*') desc,p.effective_from desc,p.id
      limit 1;
      if not found then
        raise exception using errcode='23514', message='PROCUREMENT_PO_APPROVAL_POLICY_MISSING';
      end if;
      select count(*) into v_candidate_count
      from public.procurement_purchase_order_approval_policies p
      where p.tenant_id=p_tenant_id and p.status='approved'
        and (p.branch_id is null or p.branch_id=p_branch_id)
        and (p.category_id='*' or p.category_id=v_line.category_snapshot)
        and p.min_amount_idr<=v_line.amount_idr
        and (p.max_amount_idr is null or p.max_amount_idr>=v_line.amount_idr)
        and p.effective_from<=now() and (p.effective_to is null or p.effective_to>=now())
        and p.priority=v_policy.priority
        and (p.branch_id is not null)=(v_policy.branch_id is not null)
        and (p.category_id<>'*')=(v_policy.category_id<>'*')
        and p.effective_from=v_policy.effective_from;
      if v_candidate_count>1 then
        raise exception using errcode='23514', message='PROCUREMENT_PO_APPROVAL_POLICY_AMBIGUOUS';
      end if;
      v_required_roles := array_append(v_required_roles,v_policy.required_role);
      v_required_approvals := greatest(v_required_approvals,v_policy.required_approvals);
      v_policy_snapshot := v_policy_snapshot || jsonb_build_array(jsonb_build_object(
        'category_id',v_line.category_snapshot,
        'category_amount_idr',v_line.amount_idr,
        'policy_id',v_policy.id,
        'policy_version',v_policy.policy_version,
        'required_role',v_policy.required_role,
        'required_approvals',v_policy.required_approvals
      ));
    end loop;
    v_policy_version := md5(v_policy_snapshot::text);
  end if;

  if p_action in ('approve','reject') then
    if p_actor_user_id=v_po.requested_by then
      raise exception using errcode='42501', message='PROCUREMENT_PO_SELF_APPROVAL_DENIED';
    end if;
    if exists (
      select 1 from unnest(v_required_roles) as required(role)
      where v_membership.role<>required.role
        and not (coalesce(v_membership.permissions,'[]'::jsonb) ? required.role)
        and not (coalesce(v_membership.permissions,'[]'::jsonb) ? '*')
    ) then
      raise exception using errcode='42501', message='PROCUREMENT_PO_APPROVER_ROLE_REQUIRED';
    end if;
  end if;

  v_status := v_po.status;
  if p_action='submit' then
    if v_po.status<>'draft' then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TRANSITION_NOT_ALLOWED';
    end if;
    v_status := 'submitted';
  elsif p_action='approve' then
    if v_po.status<>'submitted' then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TRANSITION_NOT_ALLOWED';
    end if;
    select exists (
      select 1 from public.procurement_purchase_order_transitions t
      where t.tenant_id=p_tenant_id and t.purchase_order_id=v_po.id
        and t.action='approve' and t.actor_user_id=p_actor_user_id
    ) into v_existing_approval;
    if v_existing_approval then
      raise exception using errcode='23514', message='PROCUREMENT_PO_APPROVER_ALREADY_RECORDED';
    end if;
    select count(distinct t.actor_user_id)::integer into v_approval_count
    from public.procurement_purchase_order_transitions t
    where t.tenant_id=p_tenant_id and t.purchase_order_id=v_po.id and t.action='approve';
    v_approval_count := v_approval_count+1;
    if v_approval_count>=v_required_approvals then
      v_status := 'approved';
    end if;
  elsif p_action='reject' then
    if v_po.status<>'submitted' then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TRANSITION_NOT_ALLOWED';
    end if;
    v_status := 'rejected';
  elsif p_action='issue' then
    if v_po.status<>'approved' then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TRANSITION_NOT_ALLOWED';
    end if;
    v_status := 'ordered';
  elsif p_action='cancel' then
    if v_po.status not in ('draft','submitted','approved') then
      raise exception using errcode='23514', message='PROCUREMENT_PO_TRANSITION_NOT_ALLOWED';
    end if;
    v_status := 'cancelled';
  end if;

  update public.purchase_orders
  set status=v_status,
      version=v_po.version+1,
      submitted_at=case when p_action='submit' then now() else submitted_at end,
      approved_by=case when p_action='approve' and v_status='approved' then p_actor_user_id else approved_by end,
      issued_at=case when p_action='issue' then now() else issued_at end,
      cancelled_at=case when p_action='cancel' then now() else cancelled_at end,
      updated_at=now()
  where id=v_po.id;

  if p_action='submit' then
    insert into public.procurement_approval_events(tenant_id,entity_type,entity_id,event_type,actor_user_id,reason)
    values(p_tenant_id,'purchase_order',v_po.id,'submitted',p_actor_user_id,nullif(v_reason,''));
  elsif p_action='approve' and v_status='approved' then
    insert into public.procurement_approval_events(tenant_id,entity_type,entity_id,event_type,actor_user_id,reason)
    values(p_tenant_id,'purchase_order',v_po.id,'approved',p_actor_user_id,v_reason);
  elsif p_action='reject' then
    insert into public.procurement_approval_events(tenant_id,entity_type,entity_id,event_type,actor_user_id,reason)
    values(p_tenant_id,'purchase_order',v_po.id,'rejected',p_actor_user_id,v_reason);
  end if;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.purchase_order.'||p_action,'purchase_order',v_po.id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'previous_status',v_po.status,'status',v_status,'version_before',v_po.version,
      'version_after',v_po.version+1,'approval_count',v_approval_count,
      'policy_snapshot_version',v_policy_version,'idempotency_key',btrim(p_idempotency_key)))
  returning id into v_audit_event_id;

  v_response := jsonb_build_object(
    'tenant_id',p_tenant_id,
    'branch_id',p_branch_id,
    'purchase_order_id',v_po.id,
    'status',v_status,
    'version',v_po.version+1,
    'transition_id',v_transition_id,
    'audit_event_id',v_audit_event_id,
    'approval_count',v_approval_count,
    'required_approvals',v_required_approvals,
    'policy_snapshot_version',v_policy_version,
    'po_number',v_po.po_number,
    'issued_at',case when p_action='issue' then now() else v_po.issued_at end
  );

  insert into public.procurement_purchase_order_transitions(
    id,tenant_id,branch_id,purchase_order_id,actor_user_id,action,decision,reason,
    idempotency_key,expected_version,version_before,version_after,status_after,
    approval_count,policy_snapshot_version,policy_snapshot,audit_event_id,response
  ) values (
    v_transition_id,p_tenant_id,p_branch_id,v_po.id,p_actor_user_id,p_action,p_decision,
    v_reason,btrim(p_idempotency_key),p_expected_version,v_po.version,v_po.version+1,
    v_status,v_approval_count,v_policy_version,v_policy_snapshot,v_audit_event_id,v_response
  );
  return v_response;
end;
$$;

revoke all on function public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text)
  from public,anon,authenticated;
grant execute on function public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text)
  to service_role;

create or replace function public.erp_transition_purchase_requisition(
  p_requisition_id uuid,
  p_next_status text,
  p_actor_user_id uuid,
  p_supplier_id uuid default null
) returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  req public.purchase_requisitions%rowtype;
  po public.purchase_orders%rowtype;
  line record;
  po_code text;
  total bigint := 0;
  previous_status text;
begin
  if p_requisition_id is null or p_actor_user_id is null then raise exception 'invalid_requisition_actor_or_id'; end if;
  if p_next_status not in ('submitted','approved','rejected','converted','cancelled') then raise exception 'invalid_requisition_transition'; end if;
  select * into req from public.purchase_requisitions where id = p_requisition_id for update;
  if not found then raise exception 'purchase_requisition_not_found'; end if;

  if not (
    (req.status = 'draft' and p_next_status in ('submitted','cancelled')) or
    (req.status = 'submitted' and p_next_status in ('approved','rejected','cancelled')) or
    (req.status = 'approved' and p_next_status in ('converted','cancelled'))
  ) then raise exception 'purchase_requisition_transition_not_allowed'; end if;

  if p_next_status = 'converted' then
    if p_supplier_id is not null and not exists (
      select 1 from public.suppliers where id = p_supplier_id and is_active = true
    ) then raise exception 'supplier_not_found_or_inactive'; end if;
    select coalesce(sum(estimated_line_total_idr), 0) into total
      from public.purchase_requisition_items where requisition_id = req.id;
    po_code := 'PO-' || to_char(now() at time zone 'Asia/Jakarta', 'YYYYMMDD') || '-' ||
      upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
    insert into public.purchase_orders(
      po_number, branch_id, supplier_id, status, subtotal_idr, requested_by, approved_by, notes
    ) values (
      po_code, req.branch_id, p_supplier_id, 'draft', total, req.requested_by, p_actor_user_id,
      left('Dibuat dari ' || req.requisition_number || coalesce(' — ' || req.notes, ''), 500)
    ) returning * into po;

    for line in
      select inventory_item_id, item_name_snapshot, quantity, estimated_unit_cost_idr
      from public.purchase_requisition_items where requisition_id = req.id order by created_at, id
    loop
      insert into public.purchase_order_items(
        purchase_order_id, inventory_item_id, item_name_snapshot, quantity, unit_cost_idr
      ) values (
        po.id, line.inventory_item_id, line.item_name_snapshot, line.quantity, line.estimated_unit_cost_idr
      );
    end loop;

    update public.purchase_requisitions
      set status = 'converted', converted_purchase_order_id = po.id, converted_at = now(), updated_at = now()
      where id = req.id returning * into req;

    insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
    values (p_actor_user_id, 'erp_purchase_requisition_converted_to_po', 'purchase_requisition', req.id::text,
      jsonb_build_object('branch_id', req.branch_id, 'requisition_number', req.requisition_number,
        'purchase_order_id', po.id, 'po_number', po.po_number, 'estimated_total_idr', total));
    return jsonb_build_object('requisition', to_jsonb(req), 'purchase_order', to_jsonb(po));
  end if;

  previous_status := req.status;
  update public.purchase_requisitions
    set status = p_next_status,
        submitted_at = case when p_next_status = 'submitted' then now() else submitted_at end,
        approved_by = case when p_next_status = 'approved' then p_actor_user_id else approved_by end,
        approved_at = case when p_next_status = 'approved' then now() else approved_at end,
        rejected_by = case when p_next_status = 'rejected' then p_actor_user_id else rejected_by end,
        rejected_at = case when p_next_status = 'rejected' then now() else rejected_at end,
        updated_at = now()
    where id = req.id returning * into req;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (p_actor_user_id, 'erp_purchase_requisition_' || p_next_status, 'purchase_requisition', req.id::text,
    jsonb_build_object('branch_id', req.branch_id, 'requisition_number', req.requisition_number,
      'previous_status', previous_status));

  return jsonb_build_object('requisition', to_jsonb(req));
end;
$$;

revoke all on function public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.erp_transition_purchase_requisition(uuid,text,uuid,uuid)
  to service_role;

commit;