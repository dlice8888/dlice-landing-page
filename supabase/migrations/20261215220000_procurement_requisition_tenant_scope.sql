-- Tenant-scoped procurement requisitions.
-- Backfill is deterministic from the owning branch; fail closed if any legacy row cannot resolve.
alter table public.purchase_requisitions add column if not exists tenant_id uuid;
update public.purchase_requisitions pr
set tenant_id = b.tenant_id
from public.branches b
where b.id = pr.branch_id and pr.tenant_id is null;

do $$
begin
  if exists (select 1 from public.purchase_requisitions where tenant_id is null) then
    raise exception 'PROCUREMENT_REQUISITION_TENANT_BACKFILL_INCOMPLETE';
  end if;
end;
$$;

alter table public.purchase_requisitions alter column tenant_id set not null;
create unique index if not exists purchase_requisitions_tenant_id_id_uidx
  on public.purchase_requisitions(tenant_id, id);
alter table public.purchase_requisitions
  drop constraint if exists purchase_requisitions_tenant_branch_fk;
alter table public.purchase_requisitions
  add constraint purchase_requisitions_tenant_branch_fk
  foreign key (tenant_id, branch_id)
  references public.branches(tenant_id, id) on delete restrict;

alter table public.purchase_requisition_items add column if not exists tenant_id uuid;
update public.purchase_requisition_items pri
set tenant_id = pr.tenant_id
from public.purchase_requisitions pr
where pr.id = pri.requisition_id and pri.tenant_id is null;

do $$
begin
  if exists (select 1 from public.purchase_requisition_items where tenant_id is null) then
    raise exception 'PROCUREMENT_REQUISITION_ITEM_TENANT_BACKFILL_INCOMPLETE';
  end if;
end;
$$;

alter table public.purchase_requisition_items alter column tenant_id set not null;
create index if not exists purchase_requisition_items_tenant_requisition_idx
  on public.purchase_requisition_items(tenant_id, requisition_id);
alter table public.purchase_requisition_items
  drop constraint if exists purchase_requisition_items_tenant_requisition_fk;
alter table public.purchase_requisition_items
  add constraint purchase_requisition_items_tenant_requisition_fk
  foreign key (tenant_id, requisition_id)
  references public.purchase_requisitions(tenant_id, id) on delete cascade;

alter table public.purchase_requisitions enable row level security;
alter table public.purchase_requisitions force row level security;
alter table public.purchase_requisition_items enable row level security;
alter table public.purchase_requisition_items force row level security;

drop policy if exists deny_direct_client_access_purchase_requisitions on public.purchase_requisitions;
create policy deny_direct_client_access_purchase_requisitions
  on public.purchase_requisitions for all to anon, authenticated
  using (false) with check (false);
drop policy if exists deny_direct_client_access_purchase_requisition_items on public.purchase_requisition_items;
create policy deny_direct_client_access_purchase_requisition_items
  on public.purchase_requisition_items for all to anon, authenticated
  using (false) with check (false);

revoke all on table public.purchase_requisitions, public.purchase_requisition_items from public, anon, authenticated, service_role;
grant select on table public.purchase_requisitions, public.purchase_requisition_items to service_role;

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
  v_is_owner boolean;
  v_has_scope boolean;
begin
  if p_actor_user_id is null or p_tenant_id is null or p_branch_id is null then
    raise exception 'PROCUREMENT_REQUISITION_ACTOR_SCOPE_REQUIRED';
  end if;

  if not exists (
    select 1 from public.branches b
    where b.id = p_branch_id and b.tenant_id = p_tenant_id and b.status = 'active'
  ) then
    raise exception 'PROCUREMENT_REQUISITION_BRANCH_TENANT_MISMATCH';
  end if;

  v_is_owner := exists (
    select 1 from public.admin_profiles ap
    where ap.user_id = p_actor_user_id and ap.role = 'owner' and ap.is_active = true
  );

  if not public.pos_actor_can_access_branch(p_actor_user_id, p_tenant_id, p_branch_id) then
    raise exception 'PROCUREMENT_REQUISITION_BRANCH_ACCESS_DENIED';
  end if;

  v_has_scope := exists (
    select 1 from public.tenant_memberships tm
    where tm.user_id = p_actor_user_id
      and tm.tenant_id = p_tenant_id
      and tm.status = 'active'
      and (
        tm.role in ('tenant_owner', 'tenant_admin')
        or tm.permissions @> '["procurement"]'::jsonb
        or tm.permissions @> '["*"]'::jsonb
        or v_is_owner
      )
  );
  if not v_has_scope then
    raise exception 'PROCUREMENT_REQUISITION_PERMISSION_DENIED';
  end if;

  if p_action in ('approve', 'reject', 'convert') and not v_is_owner then
    raise exception 'PROCUREMENT_REQUISITION_OWNER_APPROVAL_REQUIRED';
  end if;

  if p_action in ('approve', 'reject') and p_requester_user_id = p_actor_user_id then
    raise exception 'PROCUREMENT_REQUISITION_APPROVAL_SOD_DENIED';
  end if;

  if p_action = 'cancel' and p_requester_user_id is distinct from p_actor_user_id and not v_is_owner then
    raise exception 'PROCUREMENT_REQUISITION_CANCEL_SCOPE_DENIED';
  end if;
end;
$$;

create or replace function public.erp_create_purchase_requisition(
  p_branch_id uuid,
  p_items jsonb,
  p_requested_by uuid,
  p_purpose text,
  p_needed_by date default null,
  p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant_id uuid;
  req public.purchase_requisitions%rowtype;
  line jsonb;
  item_id uuid;
  item_name text;
  qty numeric(14,3);
  unit_cost bigint;
  line_total bigint;
  total bigint := 0;
  item_category text;
begin
  if p_branch_id is null or p_requested_by is null then
    raise exception 'invalid_requisition_actor_or_branch';
  end if;
  if p_purpose is null or length(trim(p_purpose)) < 3 or length(p_purpose) > 200 then
    raise exception 'invalid_requisition_purpose';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 100 then
    raise exception 'invalid_requisition_items';
  end if;

  select b.tenant_id into v_tenant_id
  from public.branches b
  where b.id = p_branch_id and b.status = 'active';
  if v_tenant_id is null then raise exception 'branch_not_active'; end if;

  perform public.procurement_assert_requisition_actor(p_requested_by, v_tenant_id, p_branch_id, 'create', null);

  insert into public.purchase_requisitions(tenant_id, branch_id, status, purpose, needed_by, notes, requested_by)
  values (v_tenant_id, p_branch_id, 'draft', trim(p_purpose), p_needed_by, left(nullif(trim(p_notes), ''), 500), p_requested_by)
  returning * into req;

  for line in select value from jsonb_array_elements(p_items) as t(value) loop
    item_id := nullif(line->>'inventory_item_id', '')::uuid;
    qty := nullif(line->>'quantity', '')::numeric;
    unit_cost := round(coalesce(nullif(line->>'estimated_unit_cost_idr', '')::numeric, 0))::bigint;
    if item_id is null or qty is null or qty <= 0 or qty > 100000 or unit_cost < 0 or unit_cost > 1000000000 then
      raise exception 'invalid_requisition_line';
    end if;

    select ii.name, ii.category into item_name, item_category
    from public.inventory_items ii
    join public.tenant_inventory_catalog tic
      on tic.inventory_item_id = ii.id
     and tic.tenant_id = v_tenant_id
     and tic.is_active = true
    where ii.id = item_id and ii.is_active = true;
    if item_name is null then raise exception 'inventory_item_not_found_or_tenant_mapping_inactive'; end if;

    line_total := round(qty * unit_cost)::bigint;
    total := total + line_total;
    insert into public.purchase_requisition_items(
      tenant_id, requisition_id, inventory_item_id, item_name_snapshot, quantity,
      estimated_unit_cost_idr, estimated_line_total_idr, notes
    ) values (
      v_tenant_id, req.id, item_id, item_name, qty, unit_cost, line_total,
      left(nullif(trim(line->>'notes'), ''), 250)
    );
  end loop;

  update public.purchase_requisitions
  set estimated_total_idr = total, updated_at = now()
  where id = req.id returning * into req;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (p_requested_by, 'erp_purchase_requisition_created', 'purchase_requisition', req.id::text,
    jsonb_build_object('tenant_id', v_tenant_id, 'branch_id', req.branch_id,
      'requisition_number', req.requisition_number, 'estimated_total_idr', req.estimated_total_idr,
      'line_count', jsonb_array_length(p_items)));

  return jsonb_build_object(
    'requisition', to_jsonb(req),
    'items', coalesce((select jsonb_agg(to_jsonb(i) order by i.created_at, i.id)
      from public.purchase_requisition_items i
      where i.tenant_id = v_tenant_id and i.requisition_id = req.id), '[]'::jsonb)
  );
end;
$$;

create or replace function public.erp_transition_purchase_requisition(
  p_requisition_id uuid,
  p_next_status text,
  p_actor_user_id uuid,
  p_supplier_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  req public.purchase_requisitions%rowtype;
  po public.purchase_orders%rowtype;
  line record;
  po_code text;
  total bigint := 0;
  previous_status text;
  expected_lines integer;
  inserted_lines integer := 0;
begin
  if p_requisition_id is null or p_actor_user_id is null then
    raise exception 'invalid_requisition_actor_or_id';
  end if;
  if p_next_status not in ('submitted','approved','rejected','converted','cancelled') then
    raise exception 'invalid_requisition_transition';
  end if;

  select * into req
  from public.purchase_requisitions
  where id = p_requisition_id
  for update;
  if not found then raise exception 'purchase_requisition_not_found'; end if;

  perform public.procurement_assert_requisition_actor(
    p_actor_user_id, req.tenant_id, req.branch_id,
    case p_next_status when 'approved' then 'approve'
      when 'rejected' then 'reject'
      when 'converted' then 'convert'
      when 'cancelled' then 'cancel'
      else 'submit' end,
    req.requested_by
  );

  if not (
    (req.status = 'draft' and p_next_status in ('submitted','cancelled')) or
    (req.status = 'submitted' and p_next_status in ('approved','rejected','cancelled')) or
    (req.status = 'approved' and p_next_status in ('converted','cancelled'))
  ) then
    raise exception 'purchase_requisition_transition_not_allowed';
  end if;

  if p_next_status = 'converted' then
    if p_supplier_id is not null and not exists (
      select 1 from public.suppliers where id = p_supplier_id and is_active = true
    ) then raise exception 'supplier_not_found_or_inactive'; end if;

    select count(*), coalesce(sum(pri.estimated_line_total_idr), 0)
      into expected_lines, total
    from public.purchase_requisition_items pri
    where pri.tenant_id = req.tenant_id and pri.requisition_id = req.id;
    if expected_lines < 1 then raise exception 'purchase_requisition_items_missing'; end if;

    po_code := 'PO-' || to_char(now() at time zone 'Asia/Jakarta', 'YYYYMMDD') || '-' ||
      upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
    insert into public.purchase_orders(
      po_number, branch_id, supplier_id, status, subtotal_idr, requested_by, approved_by, notes
    ) values (
      po_code, req.branch_id, p_supplier_id, 'draft', total, req.requested_by, p_actor_user_id,
      left('Dibuat dari ' || req.requisition_number || coalesce(' — ' || req.notes, ''), 500)
    ) returning * into po;

    for line in
      select pri.inventory_item_id, pri.item_name_snapshot, pri.quantity,
        pri.estimated_unit_cost_idr, ii.category
      from public.purchase_requisition_items pri
      join public.inventory_items ii on ii.id = pri.inventory_item_id and ii.is_active = true
      join public.tenant_inventory_catalog tic
        on tic.inventory_item_id = pri.inventory_item_id
       and tic.tenant_id = req.tenant_id and tic.is_active = true
      where pri.tenant_id = req.tenant_id and pri.requisition_id = req.id
      order by pri.created_at, pri.id
    loop
      insert into public.purchase_order_items(
        purchase_order_id, inventory_item_id, item_name_snapshot, quantity,
        unit_cost_idr, line_total_idr, category_snapshot
      ) values (
        po.id, line.inventory_item_id, line.item_name_snapshot, line.quantity,
        line.estimated_unit_cost_idr, round(line.quantity * line.estimated_unit_cost_idr)::bigint,
        coalesce(line.category, 'Uncategorized')
      );
      inserted_lines := inserted_lines + 1;
    end loop;

    if inserted_lines <> expected_lines then
      raise exception 'purchase_requisition_tenant_inventory_mapping_changed';
    end if;

    update public.purchase_requisitions
      set status = 'converted', converted_purchase_order_id = po.id, converted_at = now(), updated_at = now()
      where id = req.id and tenant_id = req.tenant_id returning * into req;

    insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
    values (p_actor_user_id, 'erp_purchase_requisition_converted_to_po', 'purchase_requisition', req.id::text,
      jsonb_build_object('tenant_id', req.tenant_id, 'branch_id', req.branch_id,
        'requisition_number', req.requisition_number, 'purchase_order_id', po.id,
        'po_number', po.po_number, 'estimated_total_idr', total));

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
    where id = req.id and tenant_id = req.tenant_id returning * into req;

  insert into public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  values (p_actor_user_id, 'erp_purchase_requisition_' || p_next_status, 'purchase_requisition', req.id::text,
    jsonb_build_object('tenant_id', req.tenant_id, 'branch_id', req.branch_id,
      'requisition_number', req.requisition_number, 'previous_status', previous_status));

  return jsonb_build_object('requisition', to_jsonb(req));
end;
$$;

revoke all on function public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid) from public, anon, authenticated;
grant execute on function public.procurement_assert_requisition_actor(uuid,uuid,uuid,text,uuid) to service_role;
revoke all on function public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text) from public, anon, authenticated;
grant execute on function public.erp_create_purchase_requisition(uuid,jsonb,uuid,text,date,text) to service_role;
revoke all on function public.erp_transition_purchase_requisition(uuid,text,uuid,uuid) from public, anon, authenticated;
grant execute on function public.erp_transition_purchase_requisition(uuid,text,uuid,uuid) to service_role;
