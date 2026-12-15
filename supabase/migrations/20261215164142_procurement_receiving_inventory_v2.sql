-- Atomic procurement receiving to Inventory v2; no legacy stock writes or balance backfill.
begin;
alter table public.warehouse_bins add column if not exists is_default boolean not null default false;
create unique index if not exists warehouse_bins_one_default_per_warehouse_idx on public.warehouse_bins(warehouse_id) where is_default=true;
alter table public.purchase_receipt_items
 add column if not exists warehouse_id uuid,
 add column if not exists bin_id uuid,
 add column if not exists inventory_ledger_id uuid;
do $$
begin
 if not exists(select 1 from pg_constraint where conname='purchase_receipt_items_warehouse_fk' and conrelid='public.purchase_receipt_items'::regclass) then
  alter table public.purchase_receipt_items add constraint purchase_receipt_items_warehouse_fk foreign key(warehouse_id) references public.warehouses(id) on delete restrict;
 end if;
 if not exists(select 1 from pg_constraint where conname='purchase_receipt_items_warehouse_bin_fk' and conrelid='public.purchase_receipt_items'::regclass) then
  alter table public.purchase_receipt_items add constraint purchase_receipt_items_warehouse_bin_fk foreign key(warehouse_id,bin_id) references public.warehouse_bins(warehouse_id,id) on delete restrict;
 end if;
 if not exists(select 1 from pg_constraint where conname='purchase_receipt_items_inventory_ledger_fk' and conrelid='public.purchase_receipt_items'::regclass) then
  alter table public.purchase_receipt_items add constraint purchase_receipt_items_inventory_ledger_fk foreign key(inventory_ledger_id) references public.inventory_stock_ledger(id) on delete restrict;
 end if;
end $$;
create unique index if not exists purchase_receipt_items_inventory_ledger_uidx on public.purchase_receipt_items(inventory_ledger_id) where inventory_ledger_id is not null;

create or replace function public.erp_receive_purchase_order(
 p_purchase_order_id uuid,p_receipt_number text,p_items jsonb,p_actor_user_id uuid,
 p_supplier_delivery_reference text default null,p_notes text default null
) returns jsonb language plpgsql security invoker set search_path=''
as $function$
declare
 po public.purchase_orders%rowtype; existing_receipt public.purchase_receipts%rowtype;
 it jsonb; poi public.purchase_order_items%rowtype; qty numeric(14,3); already_received numeric(14,3);
 receipt_id uuid; receipt_item_id uuid; v_tenant_id uuid; v_warehouse_id uuid; v_bin_id uuid; v_item_unit text;
 v_ledger_result jsonb; ledger_ids jsonb:='[]'::jsonb; line_count integer:=0; unique_line_count integer:=0;
 default_count integer:=0; all_complete boolean:=true; existing_line_count integer:=0;
begin
 if p_purchase_order_id is null or p_actor_user_id is null then raise exception using errcode='22023',message='P2P_RECEIPT_ACTOR_OR_PO_REQUIRED'; end if;
 if p_receipt_number is null or length(btrim(p_receipt_number))<5 or length(p_receipt_number)>60 then raise exception using errcode='22023',message='INVALID_RECEIPT_NUMBER'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>100 then raise exception using errcode='22023',message='INVALID_RECEIPT_ITEMS'; end if;
 select * into po from public.purchase_orders where id=p_purchase_order_id for update;
 if not found then raise exception using errcode='P0002',message='PURCHASE_ORDER_NOT_FOUND'; end if;
 select b.tenant_id into v_tenant_id from public.branches b where b.id=po.branch_id and b.status='active';
 if v_tenant_id is null then raise exception using errcode='42501',message='P2P_RECEIPT_BRANCH_NOT_ACTIVE'; end if;
 perform public.procurement_assert_requisition_actor(p_actor_user_id,v_tenant_id,po.branch_id,'receive',null);

 select * into existing_receipt from public.purchase_receipts where receipt_number=btrim(p_receipt_number) for update;
 if found then
  if existing_receipt.purchase_order_id is distinct from po.id or existing_receipt.branch_id is distinct from po.branch_id
   or existing_receipt.received_by is distinct from p_actor_user_id or existing_receipt.status<>'posted'
   or existing_receipt.supplier_delivery_reference is distinct from left(p_supplier_delivery_reference,120)
   or existing_receipt.notes is distinct from left(p_notes,500) then
   raise exception using errcode='23505',message='P2P_RECEIPT_IDEMPOTENCY_MISMATCH';
  end if;
  select count(*) into existing_line_count from public.purchase_receipt_items where receipt_id=existing_receipt.id;
  if existing_line_count<>jsonb_array_length(p_items) then raise exception using errcode='23505',message='P2P_RECEIPT_IDEMPOTENCY_MISMATCH'; end if;
  select count(distinct value->>'purchase_order_item_id') into unique_line_count from jsonb_array_elements(p_items);
  if unique_line_count<>jsonb_array_length(p_items) then raise exception using errcode='22023',message='DUPLICATE_PURCHASE_ORDER_ITEM'; end if;
  for it in select value from jsonb_array_elements(p_items) as t(value) loop
   if coalesce(it->>'purchase_order_item_id','')='' then raise exception using errcode='22023',message='INVALID_PURCHASE_ORDER_ITEM'; end if;
   qty:=nullif(it->>'quantity_received','')::numeric;
   if qty is null or qty<=0 or qty>1000000 then raise exception using errcode='22023',message='INVALID_RECEIVED_QUANTITY'; end if;
   if not exists(select 1 from public.purchase_receipt_items pri join public.purchase_order_items poi on poi.id=pri.purchase_order_item_id
     where pri.receipt_id=existing_receipt.id and poi.purchase_order_id=po.id and poi.id=(it->>'purchase_order_item_id')::uuid and pri.quantity_received=qty) then
    raise exception using errcode='23505',message='P2P_RECEIPT_IDEMPOTENCY_MISMATCH';
   end if;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('id',pri.inventory_ledger_id)),'[]'::jsonb) into ledger_ids
   from public.purchase_receipt_items pri where pri.receipt_id=existing_receipt.id;
  return jsonb_build_object('ok',true,'receipt_id',existing_receipt.id,'receipt_number',existing_receipt.receipt_number,
   'purchase_order_status',po.status,'lines_received',existing_line_count,'inventory_ledger_entries',ledger_ids,'replayed',true);
 end if;
 if po.status not in ('ordered','partially_received') then raise exception using errcode='55000',message='PURCHASE_ORDER_NOT_RECEIVABLE'; end if;
 select count(distinct value->>'purchase_order_item_id') into unique_line_count from jsonb_array_elements(p_items);
 if unique_line_count<>jsonb_array_length(p_items) then raise exception using errcode='22023',message='DUPLICATE_PURCHASE_ORDER_ITEM'; end if;
 insert into public.purchase_receipts(receipt_number,purchase_order_id,branch_id,received_by,status,supplier_delivery_reference,notes)
 values(btrim(p_receipt_number),po.id,po.branch_id,p_actor_user_id,'posted',left(p_supplier_delivery_reference,120),left(p_notes,500)) returning id into receipt_id;

 for it in select value from jsonb_array_elements(p_items) as t(value) loop
  if coalesce(it->>'purchase_order_item_id','')='' then raise exception using errcode='22023',message='INVALID_PURCHASE_ORDER_ITEM'; end if;
  qty:=nullif(it->>'quantity_received','')::numeric;
  if qty is null or qty<=0 or qty>1000000 then raise exception using errcode='22023',message='INVALID_RECEIVED_QUANTITY'; end if;
  select * into poi from public.purchase_order_items where id=(it->>'purchase_order_item_id')::uuid and purchase_order_id=po.id for update;
  if not found then raise exception using errcode='23503',message='PURCHASE_ORDER_ITEM_MISMATCH'; end if;
  select coalesce(sum(pri.quantity_received),0) into already_received from public.purchase_receipt_items pri
   join public.purchase_receipts pr on pr.id=pri.receipt_id where pri.purchase_order_item_id=poi.id and pr.status='posted';
  if already_received+qty>poi.quantity then raise exception using errcode='23514',message='OVER_RECEIPT'; end if;
  v_warehouse_id:=nullif(it->>'warehouse_id','')::uuid; v_bin_id:=nullif(it->>'bin_id','')::uuid;
  if v_warehouse_id is null then
   select count(*) into default_count from public.warehouses w where w.tenant_id=v_tenant_id and w.branch_id=po.branch_id and w.is_active and w.is_default;
   if default_count<>1 then raise exception using errcode='23514',message='P2P_DEFAULT_WAREHOUSE_NOT_CONFIGURED'; end if;
   select w.id into v_warehouse_id from public.warehouses w where w.tenant_id=v_tenant_id and w.branch_id=po.branch_id and w.is_active and w.is_default;
  end if;
  if v_bin_id is null then
   select count(*) into default_count from public.warehouse_bins b where b.tenant_id=v_tenant_id and b.branch_id=po.branch_id and b.warehouse_id=v_warehouse_id and b.is_active and b.is_default and b.bin_type='receiving';
   if default_count<>1 then raise exception using errcode='23514',message='P2P_DEFAULT_RECEIVING_BIN_NOT_CONFIGURED'; end if;
   select b.id into v_bin_id from public.warehouse_bins b where b.tenant_id=v_tenant_id and b.branch_id=po.branch_id and b.warehouse_id=v_warehouse_id and b.is_active and b.is_default and b.bin_type='receiving';
  end if;
  if not exists(select 1 from public.warehouses w where w.id=v_warehouse_id and w.tenant_id=v_tenant_id and w.branch_id=po.branch_id and w.is_active)
   or not exists(select 1 from public.warehouse_bins b where b.id=v_bin_id and b.warehouse_id=v_warehouse_id and b.tenant_id=v_tenant_id and b.branch_id=po.branch_id and b.is_active and b.bin_type='receiving') then
   raise exception using errcode='42501',message='P2P_RECEIVING_WAREHOUSE_BIN_SCOPE_DENIED';
  end if;
  select ii.unit into v_item_unit from public.inventory_items ii join public.tenant_inventory_catalog tic
   on tic.inventory_item_id=ii.id and tic.tenant_id=v_tenant_id and tic.is_active where ii.id=poi.inventory_item_id and ii.is_active;
  if v_item_unit is null then raise exception using errcode='42501',message='P2P_RECEIVING_ITEM_NOT_MAPPED'; end if;
  insert into public.purchase_receipt_items(receipt_id,purchase_order_item_id,inventory_item_id,quantity_received,unit_cost_idr,warehouse_id,bin_id)
   values(receipt_id,poi.id,poi.inventory_item_id,qty,poi.unit_cost_idr,v_warehouse_id,v_bin_id) returning id into receipt_item_id;
  v_ledger_result:=public.inventory_post_stock_ledger(v_tenant_id,po.branch_id,v_warehouse_id,v_bin_id,poi.inventory_item_id,
   'available','receipt',qty,v_item_unit,'purchase_receipt_item',receipt_item_id,'p2p-receipt-line:'||receipt_item_id::text,p_actor_user_id);
  update public.purchase_receipt_items set inventory_ledger_id=(v_ledger_result->>'id')::uuid where id=receipt_item_id;
  ledger_ids:=ledger_ids||jsonb_build_array(jsonb_build_object('id',v_ledger_result->>'id')); line_count:=line_count+1;
 end loop;
 if line_count=0 then raise exception using errcode='22023',message='EMPTY_RECEIPT'; end if;
 select not exists(select 1 from public.purchase_order_items x left join
  (select pri.purchase_order_item_id,sum(pri.quantity_received) received from public.purchase_receipt_items pri
   join public.purchase_receipts pr on pr.id=pri.receipt_id where pr.status='posted' group by pri.purchase_order_item_id) r
  on r.purchase_order_item_id=x.id where x.purchase_order_id=po.id and coalesce(r.received,0)<x.quantity) into all_complete;
 update public.purchase_orders set status=case when all_complete then 'received' else 'partially_received' end,updated_at=now() where id=po.id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'erp_purchase_receipt_posted','purchase_receipt',receipt_id::text,
   jsonb_build_object('tenant_id',v_tenant_id,'branch_id',po.branch_id,'receipt_number',p_receipt_number,'purchase_order_id',po.id,
    'lines',line_count,'fully_received',all_complete,'inventory_ledger_entry_count',line_count));
 return jsonb_build_object('ok',true,'receipt_id',receipt_id,'receipt_number',p_receipt_number,
  'purchase_order_status',case when all_complete then 'received' else 'partially_received' end,'lines_received',line_count,
  'inventory_ledger_entries',ledger_ids,'replayed',false);
end;
$function$;
revoke all on function public.erp_receive_purchase_order(uuid,text,jsonb,uuid,text,text) from public,anon,authenticated;
grant execute on function public.erp_receive_purchase_order(uuid,text,jsonb,uuid,text,text) to service_role;


-- Tenant-scoped HQ Finance Controller may approve/reject branch POs.
-- Submit/issue/cancel still require an assigned branch; requester self-approval remains denied.
CREATE OR REPLACE FUNCTION public.procurement_transition_purchase_order_atomic(p_tenant_id uuid, p_branch_id uuid, p_purchase_order_id uuid, p_actor_user_id uuid, p_action text, p_decision text, p_reason text, p_expected_version integer, p_idempotency_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
     )
     and not (
       p_action in ('approve','reject')
       and v_membership.role='finance'
       and coalesce(v_membership.permissions,'[]'::jsonb) ? 'finance'
       and exists (
         select 1
         from public.branch_assignments ba
         join public.branches hq on hq.id=ba.branch_id
         join public.job_positions jp on jp.id=ba.job_position_id
         where ba.user_id=p_actor_user_id
           and hq.tenant_id=p_tenant_id
           and hq.code='DLC-HQ'
           and hq.status='active'
           and jp.code='finance_controller'
           and jp.is_head_office=true
           and jp.is_active=true
           and ba.employment_status='active'
           and ba.starts_on<=current_date
           and (ba.ends_on is null or ba.ends_on>=current_date)
       )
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
$function$;

revoke all on function public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text) from public,anon,authenticated;
grant execute on function public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text) to service_role;
commit;
