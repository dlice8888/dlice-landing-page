-- Finance authorization gate for the seven historical Cash tender repairs.
-- The legacy RPC is retained for provenance but becomes non-executable by API roles.
-- This RPC writes tender, immutable receipt, approved-period Finance journal,
-- idempotency and both cashier/Finance approval audit events in one transaction.
begin;

revoke all on function public.pos_backfill_historical_cash_tender_atomic(
  uuid,uuid,uuid,uuid,text,text
) from public, anon, authenticated, service_role;

create or replace function public.pos_backfill_historical_cash_tender_approved_atomic(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_actor_user_id uuid,
  p_sale_id uuid,
  p_idempotency_key text,
  p_reference text,
  p_finance_controller_approval_reference text,
  p_finance_controller_user_id uuid,
  p_fiscal_period_id uuid,
  p_approved_posting_date date
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_sale public.pos_sales%rowtype;
  v_shift public.pos_shifts%rowtype;
  v_existing public.pos_tender_idempotency_requests%rowtype;
  v_period public.fiscal_periods%rowtype;
  v_approval public.executive_approval_requests%rowtype;
  v_approval_decision_count integer;
  v_period_count integer;
  v_paid_sales integer;
  v_pending_sales integer;
  v_item_count integer;
  v_kds_ticket_count integer;
  v_stock_movement_count integer;
  v_membership_count integer;
  v_controller_assignment_count integer;
  v_tender_id uuid;
  v_fingerprint text;
  v_response jsonb;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='POS_FINANCE_BACKFILL_SERVICE_ROLE_REQUIRED';
  end if;

  if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null or p_sale_id is null
     or p_finance_controller_user_id is null or p_fiscal_period_id is null or p_approved_posting_date is null
     or length(btrim(coalesce(p_idempotency_key,''))) not between 8 and 120
     or length(btrim(coalesce(p_reference,''))) not between 8 and 120
     or length(btrim(coalesce(p_finance_controller_approval_reference,''))) not between 6 and 120 then
    raise exception using errcode='22023', message='POS_FINANCE_BACKFILL_APPROVAL_INPUT_INVALID';
  end if;

  if btrim(p_reference) <> 'historical-cash-tender-backfill-2026-12-04' then
    raise exception using errcode='42501', message='POS_HISTORICAL_BACKFILL_REFERENCE_NOT_ALLOWLISTED';
  end if;

  if p_sale_id not in (
    'a563f13d-5bfc-4c8a-b5c9-5854e491f2c8'::uuid,
    '289613a8-29e2-4545-aefb-c5b70e229609'::uuid,
    '10772b2d-c6c0-44f8-b2fe-2e9417a16dbe'::uuid,
    '9c9c35b1-7455-4f01-ba5c-67855d53d0bf'::uuid,
    '8b0a6dd0-ba2c-4889-a951-95340e31afdf'::uuid,
    'ba4f1628-b8a2-4652-8748-ab89926f8cbb'::uuid,
    'cbce8b2d-623b-45c8-9754-108903a02df9'::uuid
  ) then
    raise exception using errcode='42501', message='POS_HISTORICAL_BACKFILL_SALE_NOT_ALLOWLISTED';
  end if;

  if p_finance_controller_user_id = p_actor_user_id then
    raise exception using errcode='42501', message='POS_FINANCE_BACKFILL_SEPARATION_OF_DUTIES_REQUIRED';
  end if;

  if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
    raise exception using errcode='42501', message='POS_BRANCH_SCOPE_DENIED';
  end if;

  select s.* into v_sale
  from public.pos_sales s
  join public.branches b on b.id=s.branch_id
  where s.id=p_sale_id and s.branch_id=p_branch_id and b.tenant_id=p_tenant_id
  for update of s;

  if not found then
    raise exception using errcode='P0002', message='POS_SALE_NOT_FOUND';
  end if;

  if v_sale.cashier_user_id is distinct from p_actor_user_id then
    raise exception using errcode='42501', message='POS_HISTORICAL_CASHIER_ACTOR_MISMATCH';
  end if;

  -- Resolve a completed request before rechecking mutable approval/period state.
  -- A retry after period close or later sale lifecycle changes must return the
  -- original committed result, never attempt a second posting.
  v_fingerprint := encode(extensions.digest(
    jsonb_build_object(
      'tenant_id',p_tenant_id,
      'branch_id',p_branch_id,
      'actor_user_id',p_actor_user_id,
      'sale_id',p_sale_id,
      'payment_method',v_sale.payment_method,
      'amount_idr',v_sale.total_idr,
      'source_business_date',v_sale.business_date,
      'approved_posting_date',p_approved_posting_date,
      'fiscal_period_id',p_fiscal_period_id,
      'finance_controller_user_id',p_finance_controller_user_id,
      'finance_controller_approval_reference',btrim(p_finance_controller_approval_reference),
      'reference',btrim(p_reference)
    )::text,'sha256'
  ),'hex');

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||btrim(p_idempotency_key),0));

  select * into v_existing
  from public.pos_tender_idempotency_requests
  where tenant_id=p_tenant_id and idempotency_key=btrim(p_idempotency_key)
  for update;

  if found then
    if v_existing.sale_id <> p_sale_id or v_existing.payload_fingerprint <> v_fingerprint then
      raise exception using errcode='23505', message='POS_HISTORICAL_BACKFILL_IDEMPOTENCY_MISMATCH';
    end if;
    return v_existing.response || jsonb_build_object('idempotentReplay',true);
  end if;

  if v_sale.payment_method <> 'cash'
     or v_sale.payment_status <> 'paid'
     or v_sale.business_date is null
     or v_sale.total_idr <= 0 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SALE_NOT_ELIGIBLE';
  end if;

  select * into v_shift
  from public.pos_shifts
  where id=v_sale.shift_id and branch_id=p_branch_id
  for update;

  if not found or v_shift.status <> 'closed'
     or v_shift.expected_cash_idr <> v_sale.total_idr
     or v_shift.counted_cash_idr <> v_sale.total_idr
     or coalesce(v_shift.cash_variance_idr,0) <> 0 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_RECONCILIATION_MISMATCH';
  end if;

  select count(*) into v_paid_sales
  from public.pos_sales
  where shift_id=v_sale.shift_id and payment_status='paid';

  if v_paid_sales <> 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_HAS_OTHER_PAID_SALES';
  end if;

  select count(*) into v_pending_sales
  from public.pos_sales
  where shift_id=v_sale.shift_id and payment_status='pending';

  if v_pending_sales <> 0 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_HAS_PENDING_SALES';
  end if;

  select count(*) into v_item_count
  from public.pos_sale_items
  where sale_id=p_sale_id;

  if v_item_count < 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SALE_ITEMS_MISSING';
  end if;

  select count(*) into v_kds_ticket_count
  from public.kitchen_tickets
  where pos_sale_id=p_sale_id;

  if v_kds_ticket_count <> 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SALE_KDS_EVIDENCE_MISSING';
  end if;

  select count(*) into v_stock_movement_count
  from public.stock_movements
  where reference_id=p_sale_id;

  if v_stock_movement_count <> 2 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SALE_STOCK_EVIDENCE_MISMATCH';
  end if;

  select count(*) into v_membership_count
  from public.tenant_memberships tm
  where tm.tenant_id=p_tenant_id
    and tm.user_id=p_finance_controller_user_id
    and tm.status='active';

  if v_membership_count <> 1 then
    raise exception using errcode='42501', message='POS_FINANCE_CONTROLLER_TENANT_MEMBERSHIP_REQUIRED';
  end if;

  select count(*) into v_controller_assignment_count
  from public.branch_assignments ba
  join public.branches b on b.id=ba.branch_id and b.tenant_id=p_tenant_id
  join public.job_positions jp on jp.id=ba.job_position_id
  where ba.branch_id=p_branch_id
    and ba.user_id=p_finance_controller_user_id
    and ba.employment_status='active'
    and ba.starts_on<=p_approved_posting_date
    and (ba.ends_on is null or ba.ends_on>=p_approved_posting_date)
    and jp.code='finance_controller'
    and jp.is_active=true;

  if v_controller_assignment_count <> 1 then
    raise exception using errcode='42501', message='POS_FINANCE_CONTROLLER_BRANCH_ASSIGNMENT_REQUIRED';
  end if;

  -- The external approval reference must also resolve to a completed approval
  -- in the tenant approval ledger, explicitly decided by this Finance Controller.
  select * into v_approval
  from public.executive_approval_requests ar
  where ar.tenant_id=p_tenant_id
    and ar.category='finance'
    and ar.entity_type='historical_cash_tender_backfill'
    and ar.entity_id=p_sale_id
    and ar.branch_id=p_branch_id
    and ar.reason=btrim(p_finance_controller_approval_reference)
    and ar.amount_idr=v_sale.total_idr
    and ar.status='approved'
    and ar.decided_by=p_finance_controller_user_id
    and ar.created_by<>p_finance_controller_user_id
    and ar.allow_self_approval=false
    and 'finance_controller'=any(ar.required_roles)
  for update;

  if not found then
    raise exception using errcode='42501', message='POS_FINANCE_CONTROLLER_APPROVAL_NOT_FOUND_OR_INVALID';
  end if;

  select count(*) into v_approval_decision_count
  from public.executive_approval_decisions d
  where d.tenant_id=p_tenant_id
    and d.approval_id=v_approval.id
    and d.actor_user_id=p_finance_controller_user_id
    and d.decision='approve'
    and d.source_version=v_approval.source_version
    and length(btrim(coalesce(d.reason,'')))>=8;

  if v_approval_decision_count <> 1 then
    raise exception using errcode='42501', message='POS_FINANCE_CONTROLLER_APPROVAL_DECISION_NOT_VERIFIED';
  end if;

  select count(*) into v_period_count
  from public.fiscal_periods fp
  where fp.starts_on<=p_approved_posting_date
    and fp.ends_on>=p_approved_posting_date
    and fp.status='open';

  if v_period_count <> 1 then
    raise exception using errcode='23514', message='POS_FINANCE_BACKFILL_REQUIRES_ONE_OPEN_PERIOD';
  end if;

  select * into v_period
  from public.fiscal_periods
  where id=p_fiscal_period_id
    and starts_on<=p_approved_posting_date
    and ends_on>=p_approved_posting_date
    and status='open'
  for update;

  if not found then
    raise exception using errcode='23514', message='POS_FINANCE_BACKFILL_APPROVED_PERIOD_MISMATCH';
  end if;

  if exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
     or exists(select 1 from public.pos_sale_tenders where sale_id=p_sale_id)
     or exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id)
     or exists(select 1 from public.finance_journal_entries where source_id=p_sale_id) then
    raise exception using errcode='23514', message='POS_HISTORICAL_BACKFILL_PARTIAL_OR_ALREADY_FINALIZED';
  end if;

  insert into public.pos_sale_tenders(
    sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by
  ) values (
    p_sale_id,p_branch_id,1,'cash',v_sale.total_idr,left(btrim(p_reference),120),p_actor_user_id
  ) returning id into v_tender_id;

  insert into public.pos_sale_receipts(
    sale_id,branch_id,receipt_version,snapshot,created_by
  ) values (
    p_sale_id,p_branch_id,1,
    jsonb_build_object(
      'sale',to_jsonb(v_sale),
      'items',(select coalesce(jsonb_agg(to_jsonb(i) order by i.id),'[]'::jsonb)
               from public.pos_sale_items i where i.sale_id=p_sale_id),
      'tenders',(select coalesce(jsonb_agg(to_jsonb(t) order by t.tender_sequence),'[]'::jsonb)
                 from public.pos_sale_tenders t where t.sale_id=p_sale_id),
      'historical_backfill',jsonb_build_object(
        'reference',p_reference,
        'business_date',v_sale.business_date,
        'reason','legacy_paid_cash_sale_missing_tender',
        'finance_controller_approval_reference',btrim(p_finance_controller_approval_reference),
        'finance_controller_user_id',p_finance_controller_user_id,
        'finance_controller_approval_request_id',v_approval.id,
        'fiscal_period_id',p_fiscal_period_id,
        'approved_posting_date',p_approved_posting_date
      )
    ),
    p_actor_user_id
  );

  insert into public.finance_journal_entries(
    fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date,
    debit_account,credit_account,amount_idr,description,status,created_by
  ) values (
    p_fiscal_period_id,'POSPAY-'||left(v_sale.transaction_code,45),p_branch_id,
    'pos_sale_payment',p_sale_id,p_approved_posting_date,
    'Cash on Hand','Sales Revenue',v_sale.total_idr,
    'Historical POS cash adjustment for '||v_sale.transaction_code||
      ' (source business date '||v_sale.business_date||'; Finance approval '||
      btrim(p_finance_controller_approval_reference)||')',
    'posted',p_actor_user_id
  );

  v_response := jsonb_build_object(
    'tenderId',v_tender_id,
    'tenantId',p_tenant_id,
    'branchId',p_branch_id,
    'saleId',p_sale_id,
    'paymentStatus',v_sale.payment_status,
    'allocatedTotalIdr',v_sale.total_idr,
    'businessDate',v_sale.business_date,
    'sourceBusinessDate',v_sale.business_date,
    'financeEntryDate',p_approved_posting_date,
    'fiscalPeriodId',p_fiscal_period_id,
    'fiscalPeriodCode',v_period.period_code,
    'financeApprovalReference',btrim(p_finance_controller_approval_reference),
    'financeControllerUserId',p_finance_controller_user_id,
    'financeApprovalRequestId',v_approval.id,
    'approvalGate','passed',
    'remainingIdr',0,
    'idempotentReplay',false
  );

  insert into public.pos_tender_idempotency_requests(
    tenant_id,sale_id,idempotency_key,payload_fingerprint,response
  ) values (
    p_tenant_id,p_sale_id,btrim(p_idempotency_key),v_fingerprint,v_response
  );

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values (
    p_actor_user_id,'pos_historical_cash_tender_backfilled','pos_sale_tender',v_tender_id::text,
    jsonb_build_object(
      'tenant_id',p_tenant_id,'branch_id',p_branch_id,'sale_id',p_sale_id,
      'transaction_code',v_sale.transaction_code,'amount_idr',v_sale.total_idr,
      'business_date',v_sale.business_date,'reference',p_reference,
      'finance_entry_date',p_approved_posting_date,
      'fiscal_period_id',p_fiscal_period_id,
      'finance_controller_approval_reference',btrim(p_finance_controller_approval_reference),
      'finance_controller_user_id',p_finance_controller_user_id
    )
  );

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values (
    p_finance_controller_user_id,'finance.historical_cash_tender.adjustment_authorized','pos_sale',p_sale_id::text,
    jsonb_build_object(
      'tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'cashier_user_id',p_actor_user_id,
      'finance_controller_user_id',p_finance_controller_user_id,
      'finance_controller_approval_reference',btrim(p_finance_controller_approval_reference),
      'finance_approval_request_id',v_approval.id,
      'fiscal_period_id',p_fiscal_period_id,
      'fiscal_period_code',v_period.period_code,
      'source_business_date',v_sale.business_date,
      'approved_posting_date',p_approved_posting_date,
      'sale_id',p_sale_id,'amount_idr',v_sale.total_idr
    )
  );

  return v_response;
end;
$function$;

revoke all on function public.pos_backfill_historical_cash_tender_approved_atomic(
  uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date
) from public, anon, authenticated;
grant execute on function public.pos_backfill_historical_cash_tender_approved_atomic(
  uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date
) to service_role;

commit;
