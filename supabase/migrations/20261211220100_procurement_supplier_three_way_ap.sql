begin;

create table if not exists public.procurement_ap_finance_account_mappings(
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  inventory_expense_account text not null,
  accounts_payable_account text not null,
  status text not null default 'draft' check(status in ('draft','approved','suspended')),
  approved_by uuid null references auth.users(id) on delete restrict,
  approved_at timestamptz null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  unique(tenant_id,branch_id),
  check(status<>'approved' or (approved_by is not null and approved_at is not null and approved_by<>created_by))
);

create table if not exists public.procurement_ap_postings(
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  branch_id uuid not null,
  invoice_id uuid not null,
  fiscal_period_id uuid not null references public.fiscal_periods(id) on delete restrict,
  status text not null default 'draft' check(status in ('draft','posted','reversed')),
  idempotency_key text not null,
  amount_idr bigint not null check(amount_idr>0),
  finance_entry_ids uuid[] not null default '{}',
  prepared_by uuid not null references auth.users(id) on delete restrict,
  posted_by uuid null references auth.users(id) on delete restrict,
  posted_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(tenant_id,branch_id) references public.branches(tenant_id,id) on delete restrict,
  foreign key(tenant_id,invoice_id) references public.procurement_supplier_invoices(tenant_id,id) on delete restrict,
  unique(tenant_id,invoice_id),
  unique(tenant_id,idempotency_key),
  check(status<>'posted' or (posted_by is not null and posted_at is not null))
);

create or replace function public.procurement_match_supplier_invoice(
 p_invoice_id uuid,p_lines jsonb,p_tolerance_idr bigint,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_line jsonb;
  v_po_item public.purchase_order_items%rowtype;
  v_receipt_item public.purchase_receipt_items%rowtype;
  v_invoice_qty numeric;
  v_prior_invoiced_qty numeric:=0;
  v_total_received_qty numeric:=0;
  v_invoice_cost bigint;
  v_variance bigint;
  v_all_match boolean:=true;
  v_count integer:=0;
  v_total_invoiced numeric:=0;
  v_status text;
begin
  if p_invoice_id is null or p_actor_user_id is null or p_tolerance_idr<0
     or jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then
    raise exception using errcode='22023',message='INVALID_INVOICE_MATCH_INPUT';
  end if;
  select * into v_invoice from public.procurement_supplier_invoices where id=p_invoice_id for update;
  if not found then raise exception using errcode='P0002',message='SUPPLIER_INVOICE_NOT_FOUND'; end if;
  if v_invoice.status not in ('received','matching') then
    raise exception using errcode='23514',message='SUPPLIER_INVOICE_NOT_MATCHABLE';
  end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["procurement"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_INVOICE_PROCUREMENT_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    where ba.branch_id=v_invoice.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then raise exception using errcode='42501',message='SUPPLIER_INVOICE_BRANCH_ASSIGNMENT_REQUIRED'; end if;
  if not exists(
    select 1 from public.purchase_orders po join public.branches b on b.id=po.branch_id
    where po.id=v_invoice.purchase_order_id and po.branch_id=v_invoice.branch_id
      and po.supplier_id=v_invoice.supplier_id and b.tenant_id=v_invoice.tenant_id and b.status='active'
  ) then raise exception using errcode='42501',message='PURCHASE_ORDER_TENANT_OR_SUPPLIER_MISMATCH'; end if;
  if not exists(
    select 1 from public.supplier_tenant_links l
    where l.tenant_id=v_invoice.tenant_id and l.supplier_id=v_invoice.supplier_id and l.status='active'
  ) then raise exception using errcode='42501',message='SUPPLIER_NOT_LINKED_TO_TENANT'; end if;

  delete from public.procurement_invoice_match_lines
  where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id;

  for v_line in select value from jsonb_array_elements(p_lines) loop
    select * into v_po_item
    from public.purchase_order_items
    where id=(v_line->>'purchase_order_item_id')::uuid
      and purchase_order_id=v_invoice.purchase_order_id
    for update;
    if not found then raise exception using errcode='23514',message='PO_ITEM_MISMATCH'; end if;
    select ri.* into v_receipt_item
    from public.purchase_receipt_items ri
    join public.purchase_receipts r on r.id=ri.receipt_id
    where ri.id=(v_line->>'receipt_item_id')::uuid
      and ri.purchase_order_item_id=v_po_item.id
      and r.purchase_order_id=v_invoice.purchase_order_id
      and r.branch_id=v_invoice.branch_id
      and r.status='posted'
    for update of ri;
    if not found then
      raise exception using errcode='23514',message='ACCEPTED_RECEIPT_ITEM_REQUIRED';
    end if;
    select coalesce(sum(m.invoiced_quantity),0)
    into v_prior_invoiced_qty
    from public.procurement_invoice_match_lines m
    where m.tenant_id=v_invoice.tenant_id
      and m.purchase_order_item_id=v_po_item.id;
    select coalesce(sum(ri.quantity_received),0)
    into v_total_received_qty
    from public.purchase_receipt_items ri
    join public.purchase_receipts r on r.id=ri.receipt_id
    where ri.purchase_order_item_id=v_po_item.id
      and r.purchase_order_id=v_invoice.purchase_order_id
      and r.status='posted';
    v_invoice_qty:=(v_line->>'invoiced_quantity')::numeric;
    v_invoice_cost:=(v_line->>'invoiced_unit_cost_idr')::bigint;
    if v_invoice_qty<=0 or v_invoice_cost<0 then
      raise exception using errcode='22023',message='INVALID_INVOICE_LINE';
    end if;
    v_variance:=v_invoice_cost-v_po_item.unit_cost_idr;
    insert into public.procurement_invoice_match_lines(
      tenant_id,invoice_id,purchase_order_item_id,receipt_item_id,
      invoiced_quantity,invoiced_unit_cost_idr,received_quantity,ordered_quantity,
      unit_cost_variance_idr,match_status,reviewed_by,reviewed_at
    ) values(
      v_invoice.tenant_id,v_invoice.id,v_po_item.id,v_receipt_item.id,
      v_invoice_qty,v_invoice_cost,v_receipt_item.quantity_received,v_po_item.quantity,
      v_variance,
      case when v_invoice_qty+v_prior_invoiced_qty<=least(v_po_item.quantity,v_total_received_qty) and abs(v_variance)<=p_tolerance_idr
           then 'matched'
           when v_invoice_qty+v_prior_invoiced_qty>least(v_po_item.quantity,v_total_received_qty) then 'quantity_variance'
           else 'price_variance' end,
      p_actor_user_id,now()
    );
    if v_invoice_qty+v_prior_invoiced_qty>least(v_po_item.quantity,v_total_received_qty) or abs(v_variance)>p_tolerance_idr then
      v_all_match:=false;
    end if;
    v_total_invoiced:=v_total_invoiced+(v_invoice_qty*v_invoice_cost);
    v_count:=v_count+1;
  end loop;

  v_status:=case when v_all_match
    and abs(round(v_total_invoiced)-v_invoice.subtotal_idr)<=p_tolerance_idr
    then 'matched' else 'disputed' end;
  update public.procurement_supplier_invoices set status=v_status where id=v_invoice.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.supplier_invoice.'||v_status,
    'procurement_supplier_invoice',v_invoice.id::text,
    jsonb_build_object('tenant_id',v_invoice.tenant_id,'branch_id',v_invoice.branch_id,
      'purchase_order_id',v_invoice.purchase_order_id,'line_count',v_count,
      'invoiced_subtotal_idr',round(v_total_invoiced),'tolerance_idr',p_tolerance_idr));
  return jsonb_build_object('invoice_id',v_invoice.id,'status',v_status,'line_count',v_count,
    'invoiced_subtotal_idr',round(v_total_invoiced));
end $$;
revoke all on function public.procurement_match_supplier_invoice(uuid,jsonb,bigint,uuid) from public,anon,authenticated;
grant execute on function public.procurement_match_supplier_invoice(uuid,jsonb,bigint,uuid) to service_role;

create or replace function public.procurement_approve_supplier_invoice(
 p_invoice_id uuid,p_actor_user_id uuid,p_reason text
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v public.procurement_supplier_invoices%rowtype;
  v_line_count integer;
  v_bad_count integer;
begin
  if p_invoice_id is null or p_actor_user_id is null or length(btrim(coalesce(p_reason,'')))<3 then
    raise exception using errcode='22023',message='INVOICE_APPROVAL_REASON_REQUIRED';
  end if;
  select * into v from public.procurement_supplier_invoices where id=p_invoice_id for update;
  if not found then raise exception using errcode='P0002',message='SUPPLIER_INVOICE_NOT_FOUND'; end if;
  if v.status<>'matched' then raise exception using errcode='23514',message='ONLY_MATCHED_INVOICE_CAN_BE_APPROVED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["procurement"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_INVOICE_APPROVAL_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    where ba.branch_id=v.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then raise exception using errcode='42501',message='SUPPLIER_INVOICE_BRANCH_ASSIGNMENT_REQUIRED'; end if;
  if v.received_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_INVOICE_APPROVER_REQUIRED';
  end if;
  if exists(
    select 1 from public.procurement_invoice_match_lines
    where tenant_id=v.tenant_id and invoice_id=v.id and reviewed_by=p_actor_user_id
  ) then raise exception using errcode='42501',message='INDEPENDENT_INVOICE_APPROVER_REQUIRED'; end if;
  select count(*),count(*) filter(where match_status<>'matched')
  into v_line_count,v_bad_count
  from public.procurement_invoice_match_lines
  where tenant_id=v.tenant_id and invoice_id=v.id;
  if v_line_count=0 or v_bad_count>0 then
    raise exception using errcode='23514',message='THREE_WAY_MATCH_NOT_CLEAN';
  end if;
  update public.procurement_supplier_invoices set status='approved',approved_by=p_actor_user_id where id=v.id;
  insert into public.procurement_approval_events(
    tenant_id,entity_type,entity_id,event_type,actor_user_id,reason
  ) values(v.tenant_id,'supplier_invoice',v.id,'approved',p_actor_user_id,left(p_reason,500));
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.supplier_invoice.approved',
    'procurement_supplier_invoice',v.id::text,
    jsonb_build_object('tenant_id',v.tenant_id,'branch_id',v.branch_id,
      'purchase_order_id',v.purchase_order_id,'supplier_id',v.supplier_id,
      'line_count',v_line_count,'total_idr',v.total_idr,'received_by',v.received_by));
  return jsonb_build_object('invoice_id',v.id,'status','approved','approved_by',p_actor_user_id,
    'line_count',v_line_count,'total_idr',v.total_idr);
end $$;
revoke all on function public.procurement_approve_supplier_invoice(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.procurement_approve_supplier_invoice(uuid,uuid,text) to service_role;

do $$
declare t text;
begin
  foreach t in array array['procurement_ap_finance_account_mappings','procurement_ap_postings'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('drop policy if exists service_role_only on public.%I',t);
    execute format('create policy service_role_only on public.%I for all to service_role using(true) with check(true)',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    execute format('grant select,insert,update,delete on public.%I to service_role',t);
  end loop;
end $$;

create or replace function public.procurement_prepare_supplier_ap_journal(
 p_invoice_id uuid,p_fiscal_period_id uuid,p_idempotency_key text,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_period public.fiscal_periods%rowtype;
  v_mapping public.procurement_ap_finance_account_mappings%rowtype;
  v_posting public.procurement_ap_postings%rowtype;
  v_entry_id uuid;
  v_entry_ids uuid[];
begin
  if p_invoice_id is null or p_fiscal_period_id is null or p_actor_user_id is null
     or length(coalesce(p_idempotency_key,'')) not between 8 and 160 then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_AP_POSTING_INPUT';
  end if;
  select * into v_invoice from public.procurement_supplier_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status<>'approved' or v_invoice.approved_by is null
     or v_invoice.approved_by=v_invoice.received_by then
    raise exception using errcode='23514',message='INDEPENDENTLY_APPROVED_SUPPLIER_INVOICE_REQUIRED';
  end if;
  if not exists(
    select 1 from public.procurement_invoice_match_lines
    where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id and match_status='matched'
  ) or exists(
    select 1 from public.procurement_invoice_match_lines
    where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id and match_status<>'matched'
  ) then raise exception using errcode='23514',message='THREE_WAY_MATCH_NOT_CLEAN'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_invoice.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    where ba.branch_id=v_invoice.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_BRANCH_ASSIGNMENT_REQUIRED'; end if;
  select * into v_period from public.fiscal_periods where id=p_fiscal_period_id for update;
  if not found or v_period.status<>'open'
     or v_period.starts_on>v_invoice.invoice_date or v_period.ends_on<v_invoice.invoice_date then
    raise exception using errcode='23514',message='OPEN_FISCAL_PERIOD_REQUIRED';
  end if;
  select * into v_mapping
  from public.procurement_ap_finance_account_mappings
  where tenant_id=v_invoice.tenant_id and branch_id=v_invoice.branch_id
    and status='approved' and approved_by is not null;
  if not found then
    raise exception using errcode='P0002',message='APPROVED_SUPPLIER_AP_ACCOUNT_MAPPING_REQUIRED';
  end if;

  select * into v_posting
  from public.procurement_ap_postings
  where tenant_id=v_invoice.tenant_id and invoice_id=v_invoice.id
  for update;
  if found then
    if v_posting.idempotency_key is distinct from p_idempotency_key
       or v_posting.amount_idr<>v_invoice.total_idr then
      raise exception using errcode='23505',message='SUPPLIER_AP_POSTING_IDEMPOTENCY_CONFLICT';
    end if;
    return jsonb_build_object('posting_id',v_posting.id,'status',v_posting.status,
      'finance_entry_ids',v_posting.finance_entry_ids,'created',false);
  end if;

  insert into public.procurement_ap_postings(
    tenant_id,branch_id,invoice_id,fiscal_period_id,status,idempotency_key,
    amount_idr,prepared_by
  ) values(v_invoice.tenant_id,v_invoice.branch_id,v_invoice.id,p_fiscal_period_id,'draft',
    p_idempotency_key,v_invoice.total_idr,p_actor_user_id)
  returning * into v_posting;
  v_entry_ids:='{}';
  insert into public.finance_journal_entries(
    entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,
    debit_account,credit_account,amount_idr,description,status,created_by
  ) values(
    'AP-'||replace(v_invoice.id::text,'-',''),p_fiscal_period_id,v_invoice.branch_id,
    'procurement_supplier_invoice',v_invoice.id,v_invoice.invoice_date,
    v_mapping.inventory_expense_account,v_mapping.accounts_payable_account,
    v_invoice.total_idr,'Supplier invoice AP for '||v_invoice.supplier_invoice_number,
    'draft',p_actor_user_id
  ) returning id into v_entry_id;
  v_entry_ids:=array_append(v_entry_ids,v_entry_id);
  update public.procurement_ap_postings
  set finance_entry_ids=v_entry_ids,updated_at=now()
  where id=v_posting.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_journal.draft_created',
    'procurement_ap_posting',v_posting.id::text,
    jsonb_build_object('tenant_id',v_invoice.tenant_id,'branch_id',v_invoice.branch_id,
      'invoice_id',v_invoice.id,'amount_idr',v_invoice.total_idr,
      'fiscal_period_id',p_fiscal_period_id,'finance_entry_ids',v_entry_ids,
      'idempotency_key',p_idempotency_key));
  return jsonb_build_object('posting_id',v_posting.id,'status','draft',
    'finance_entry_ids',v_entry_ids,'created',true);
end $$;
revoke all on function public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.procurement_prepare_supplier_ap_journal(uuid,uuid,text,uuid) to service_role;

create or replace function public.procurement_finalize_supplier_ap_journal(
 p_posting_id uuid,p_actor_user_id uuid
) returns jsonb language plpgsql security invoker set search_path=''
as $$
declare
  v_posting public.procurement_ap_postings%rowtype;
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_entry_count integer;
begin
  if p_posting_id is null or p_actor_user_id is null then
    raise exception using errcode='22023',message='INVALID_SUPPLIER_AP_FINALIZATION';
  end if;
  select * into v_posting from public.procurement_ap_postings where id=p_posting_id for update;
  if not found then
    raise exception using errcode='P0002',message='SUPPLIER_AP_POSTING_NOT_FOUND';
  end if;
  if v_posting.status='posted' then
    if v_posting.posted_by=p_actor_user_id then
      return jsonb_build_object('posting_id',v_posting.id,'status','posted',
        'invoice_id',v_posting.invoice_id,'finance_entry_ids',v_posting.finance_entry_ids,
        'posted_at',v_posting.posted_at,'created',false);
    end if;
    raise exception using errcode='23514',message='SUPPLIER_AP_POSTING_ALREADY_FINALIZED';
  end if;
  if v_posting.status<>'draft' then
    raise exception using errcode='23514',message='SUPPLIER_AP_POSTING_NOT_DRAFT';
  end if;
  if v_posting.prepared_by=p_actor_user_id then
    raise exception using errcode='42501',message='INDEPENDENT_SUPPLIER_AP_POSTER_REQUIRED';
  end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_posting.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active'
      and (tm.permissions @> '["finance"]'::jsonb or tm.permissions @> '["*"]'::jsonb)
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_FINANCE_PERMISSION_REQUIRED'; end if;
  if not exists(
    select 1 from public.tenant_memberships tm
    where tm.tenant_id=v_posting.tenant_id and tm.user_id=p_actor_user_id
      and tm.status='active' and tm.role in ('tenant_owner','tenant_admin')
  ) and not exists(
    select 1 from public.branch_assignments ba
    join public.job_positions jp on jp.id=ba.job_position_id
    where ba.branch_id=v_posting.branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active' and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
      and jp.code in ('finance_controller','finance_clerk') and jp.is_active
  ) then raise exception using errcode='42501',message='SUPPLIER_AP_BRANCH_FINANCE_ASSIGNMENT_REQUIRED'; end if;
  select * into v_invoice
  from public.procurement_supplier_invoices
  where tenant_id=v_posting.tenant_id and id=v_posting.invoice_id
  for update;
  if not found or v_invoice.status<>'approved' or v_invoice.approved_by is null
     or v_invoice.approved_by=v_posting.prepared_by
     or v_invoice.approved_by=p_actor_user_id then
    raise exception using errcode='23514',message='SUPPLIER_AP_INDEPENDENT_APPROVAL_REQUIRED';
  end if;
  if exists(
    select 1 from public.fiscal_periods p
    where p.id=v_posting.fiscal_period_id and p.status<>'open'
  ) then raise exception using errcode='23514',message='OPEN_FISCAL_PERIOD_REQUIRED'; end if;
  select count(*) into v_entry_count
  from public.finance_journal_entries e
  where e.id=any(v_posting.finance_entry_ids)
    and e.status='draft'
    and e.source_type='procurement_supplier_invoice'
    and e.source_id=v_invoice.id
    and e.branch_id=v_invoice.branch_id
    and e.fiscal_period_id=v_posting.fiscal_period_id
    and e.amount_idr=v_posting.amount_idr;
  if v_entry_count<>cardinality(v_posting.finance_entry_ids) or v_entry_count<>1 then
    raise exception using errcode='23514',message='SUPPLIER_AP_JOURNAL_NOT_RECONCILED';
  end if;
  update public.finance_journal_entries set status='posted'
  where id=any(v_posting.finance_entry_ids);
  update public.procurement_ap_postings
  set status='posted',posted_by=p_actor_user_id,posted_at=now(),updated_at=now()
  where id=v_posting.id;
  update public.procurement_supplier_invoices
  set status='posted',posted_at=now()
  where tenant_id=v_posting.tenant_id and id=v_invoice.id;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'procurement.ap_journal.posted',
    'procurement_ap_posting',v_posting.id::text,
    jsonb_build_object('tenant_id',v_posting.tenant_id,'branch_id',v_posting.branch_id,
      'invoice_id',v_invoice.id,'amount_idr',v_posting.amount_idr,
      'prepared_by',v_posting.prepared_by,'finance_entry_ids',v_posting.finance_entry_ids));
  return jsonb_build_object('posting_id',v_posting.id,'status','posted',
    'invoice_id',v_invoice.id,'invoice_status','posted',
    'finance_entry_ids',v_posting.finance_entry_ids);
end $$;
revoke all on function public.procurement_finalize_supplier_ap_journal(uuid,uuid) from public,anon,authenticated;
grant execute on function public.procurement_finalize_supplier_ap_journal(uuid,uuid) to service_role;

commit;
