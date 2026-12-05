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
    and ar.source_version::numeric=hashtextextended(to_jsonb(v_sale)::text,0)::numeric+1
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



-- Extend the shared approval ledger so Finance Controllers can review this
-- narrowly allowlisted repair through the existing claim/decision workflow.
CREATE OR REPLACE FUNCTION public.enqueue_executive_approval(p_tenant_id uuid, p_category text, p_entity_type text, p_entity_id uuid, p_branch_id uuid, p_created_by uuid, p_amount_idr bigint, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_policy public.executive_approval_policies%rowtype;
 v_id uuid;
 v_source_version bigint;
 v_historical_sale public.pos_sales%rowtype;
 v_created boolean:=false;
begin
 select * into v_policy from public.executive_approval_policies
 where tenant_id=p_tenant_id and category=p_category and enabled;
 if not found then return null;end if;

 if p_entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version
  from public.purchase_requisitions r
  where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='submitted';
 elsif p_entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version
  from public.refund_records r
  where r.id=p_entity_id and r.branch_id=p_branch_id and r.status='requested';
 elsif p_entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version
  from public.hr_payroll_runs r
  where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version
  from public.branch_ops_compliance_checks r
  where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.status='submitted';
 elsif p_entity_type='finance_prior_period_adjustment' then
  select hashtextextended(to_jsonb(r)::text,0) into v_source_version
  from public.finance_prior_period_adjustments r
  where r.id=p_entity_id and r.tenant_id=p_tenant_id and r.branch_id=p_branch_id and r.status='submitted';
 elsif p_entity_type='historical_cash_tender_backfill' then
  if p_category<>'finance' or p_branch_id is null
    or length(btrim(coalesce(p_reason,''))) not between 6 and 120 then
   raise exception using errcode='22023',message='HISTORICAL_CASH_APPROVAL_INPUT_INVALID';
  end if;
  select s.* into v_historical_sale
  from public.pos_sales s
  join public.branches b on b.id=s.branch_id and b.tenant_id=p_tenant_id
  join public.pos_shifts sh on sh.id=s.shift_id and sh.branch_id=s.branch_id
  where s.id=p_entity_id and s.branch_id=p_branch_id
   and s.payment_method='cash' and s.payment_status='paid'
   and s.business_date is not null and s.total_idr>0
   and s.cashier_user_id=p_created_by
   and sh.status='closed'
   and sh.expected_cash_idr=s.total_idr
   and sh.counted_cash_idr=s.total_idr
   and coalesce(sh.cash_variance_idr,0)=0
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='paid')=1
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='pending')=0
   and (select count(*) from public.pos_sale_items i where i.sale_id=s.id)>=1
   and (select count(*) from public.kitchen_tickets k where k.pos_sale_id=s.id)=1
   and (select count(*) from public.stock_movements m where m.reference_id=s.id)=2
   and not exists(select 1 from public.pos_tender_idempotency_requests i where i.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_tenders t where t.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_receipts r where r.sale_id=s.id)
   and not exists(select 1 from public.finance_journal_entries j where j.source_id=s.id)
  for update of s,sh;
  if not found then
   raise exception using errcode='40001',message='HISTORICAL_CASH_APPROVAL_SOURCE_NOT_ELIGIBLE';
  end if;
  if p_amount_idr is distinct from v_historical_sale.total_idr
    or v_policy.allow_self_approval then
   raise exception using errcode='42501',message='HISTORICAL_CASH_APPROVAL_POLICY_INVALID';
  end if;
  if not exists(
   select 1
   from public.branch_assignments ba
   join public.branches b on b.id=ba.branch_id and b.tenant_id=p_tenant_id
   join public.job_positions jp on jp.id=ba.job_position_id and jp.code='finance_controller' and jp.is_active=true
   join public.tenant_memberships tm on tm.tenant_id=p_tenant_id and tm.user_id=ba.user_id and tm.status='active'
   where ba.branch_id=p_branch_id and ba.employment_status='active'
    and ba.starts_on<=current_date and (ba.ends_on is null or ba.ends_on>=current_date)
    and case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+
  v_source_version:=hashtextextended(to_jsonb(v_historical_sale)::text,0);
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;

 if v_source_version is null then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_NOT_SUBMITTED_OR_SCOPE_MISMATCH';
 end if;

 insert into public.executive_approval_requests(
  tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,
  required_roles,allow_self_approval,source_version,expires_at
 ) values(
  p_tenant_id,p_category,p_entity_type,p_entity_id,p_branch_id,p_created_by,
  greatest(coalesce(p_amount_idr,0),0),left(coalesce(p_reason,''),1000),
  v_policy.required_roles,v_policy.allow_self_approval,v_source_version,now()+v_policy.expiry_after
 )
 on conflict(tenant_id,entity_type,entity_id) do update set
  status='pending',created_by=excluded.created_by,amount_idr=excluded.amount_idr,reason=excluded.reason,
  required_roles=excluded.required_roles,allow_self_approval=excluded.allow_self_approval,
  expires_at=excluded.expires_at,claimed_by=null,claimed_at=null,claim_expires_at=null,decided_by=null,decided_at=null,
  decision_reason=null,source_version=excluded.source_version,
  version=public.executive_approval_requests.version+1,updated_at=now()
 where public.executive_approval_requests.status in ('rejected','expired')
  and p_entity_type<>'historical_cash_tender_backfill'
 returning id into v_id;
 v_created:=v_id is not null;

 if v_id is null then
  select id into v_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type=p_entity_type and entity_id=p_entity_id;
 end if;
 if v_created and p_entity_type='historical_cash_tender_backfill' then
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_created_by,'executive.approval.requested',p_entity_type,p_entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'approval_id',v_id,
    'amount_idr',p_amount_idr,'approval_reference',left(p_reason,120),'required_roles',v_policy.required_roles));
 end if;
 return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.decide_approval(p_actor_user_id uuid, p_tenant_id uuid, p_branch_ids uuid[], p_approval_id uuid, p_decision text, p_reason text, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 a public.executive_approval_requests%rowtype;
 v_role text;
 v_effective_role text;
 v_delegator uuid;
 v_delegator_role text;
 v_limit bigint;
 v_updated integer:=0;
 v_source_version bigint;
 v_current_source_version bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8
   or p_expected_version is null or p_expected_version<1 then
  raise exception using errcode='22023',message='APPROVAL_DECISION_INPUT_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
 where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x
  where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id)) then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 select * into a from public.executive_approval_requests
 where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))))
  or (a.branch_id is null and v_role is distinct from 'tenant_owner') then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
  where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then
  raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';
 end if;

 if a.entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.purchase_requisitions r
  where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.refund_records r
  where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='requested' for update;
 elsif a.entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.hr_payroll_runs r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.branch_ops_compliance_checks r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='finance_prior_period_adjustment' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.finance_prior_period_adjustments r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='historical_cash_tender_backfill' then
  if a.category<>'finance' or a.allow_self_approval
    or not ('finance_controller'=any(coalesce(a.required_roles,'{}'::text[]))) then
   raise exception using errcode='42501',message='HISTORICAL_CASH_APPROVAL_POLICY_INVALID';
  end if;
  select hashtextextended(to_jsonb(s)::text,0) into v_current_source_version
  from public.pos_sales s
  join public.branches b on b.id=s.branch_id and b.tenant_id=p_tenant_id
  join public.pos_shifts sh on sh.id=s.shift_id and sh.branch_id=s.branch_id
  where s.id=a.entity_id and s.branch_id=a.branch_id
   and s.payment_method='cash' and s.payment_status='paid'
   and s.business_date is not null and s.total_idr=a.amount_idr
   and s.cashier_user_id=a.created_by
   and sh.status='closed'
   and sh.expected_cash_idr=s.total_idr
   and sh.counted_cash_idr=s.total_idr
   and coalesce(sh.cash_variance_idr,0)=0
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='paid')=1
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='pending')=0
   and (select count(*) from public.pos_sale_items i where i.sale_id=s.id)>=1
   and (select count(*) from public.kitchen_tickets k where k.pos_sale_id=s.id)=1
   and (select count(*) from public.stock_movements m where m.reference_id=s.id)=2
   and not exists(select 1 from public.pos_tender_idempotency_requests i where i.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_tenders t where t.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_receipts r where r.sale_id=s.id)
   and not exists(select 1 from public.finance_journal_entries j where j.source_id=s.id)
  for update of s,sh;
 end if;

 if v_current_source_version is null or v_current_source_version<>a.source_version then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_VERSION_MISMATCH';
 end if;

 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator
  from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now()>=d.starts_at and now()<d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;

 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id) and tm.status='active'
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status<>'claimed' or a.claimed_by is distinct from p_actor_user_id
   or a.claim_expires_at is null or a.claim_expires_at<=now() then
  raise exception using errcode='42501',message='APPROVAL_CLAIM_REQUIRED';
 end if;

 if a.entity_type='purchase_requisition' then
  perform public.erp_transition_purchase_requisition(
   a.entity_id,case when p_decision='approve' then 'approved' else 'rejected' end,p_actor_user_id,null
  );
  v_updated:=1;
 elsif a.entity_type='refund_record' then
  update public.refund_records set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   reviewed_by=p_actor_user_id,reviewed_at=now()
  where id=a.entity_id and status='requested';
  get diagnostics v_updated=row_count;
 elsif a.entity_type='hr_payroll_run' then
  if p_decision='approve' then
   perform public.hr_approve_payroll_run(a.entity_id,p_actor_user_id);
   v_updated:=1;
  else
   update public.hr_payroll_runs set status='cancelled',updated_at=now()
   where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
   get diagnostics v_updated=row_count;
  end if;
 elsif a.entity_type='branch_ops_compliance_check' then
  update public.branch_ops_compliance_checks set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else approved_by end,
   approved_at=case when p_decision='approve' then now() else approved_at end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 elsif a.entity_type='finance_prior_period_adjustment' then
  update public.finance_prior_period_adjustments set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else null end,
   approved_at=case when p_decision='approve' then now() else null end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and branch_id=a.branch_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 elsif a.entity_type='historical_cash_tender_backfill' then
  -- The source sale is immutable here; the approval ledger transition is the authorization event.
  v_updated:=1;
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;

 if v_updated<>1 then raise exception using errcode='40001',message='APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED';end if;
 v_source_version:=a.source_version+1;
 update public.executive_approval_requests set status=case when p_decision='approve' then 'approved' else 'rejected' end,
  decided_by=p_actor_user_id,decided_at=now(),decision_reason=left(p_reason,1000),source_version=v_source_version,
  version=version+1,updated_at=now() where id=a.id returning version into a.version;
 insert into public.executive_approval_decisions(tenant_id,approval_id,actor_user_id,decision,reason,source_version,delegated_by)
 values(p_tenant_id,a.id,p_actor_user_id,p_decision,left(p_reason,1000),v_source_version,v_delegator);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.'||p_decision,a.entity_type,a.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'source_version',v_source_version,'delegated_by',v_delegator,'reason',left(p_reason,1000)));
 return jsonb_build_object('approval_id',a.id,'decision',p_decision,'source_version',v_source_version,'version',a.version);
end $function$;

commit;

      then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end >= p_amount_idr
  ) then
   raise exception using errcode='42501',message='HISTORICAL_CASH_FINANCE_CONTROLLER_NOT_ASSIGNED';
  end if;
  -- This one-off historical repair always requires the Finance Controller,
  -- regardless of the broader tenant finance policy's default role.
  v_policy.required_roles:=array['finance_controller']::text[];
  v_source_version:=hashtextextended(to_jsonb(v_historical_sale)::text,0);
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;

 if v_source_version is null then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_NOT_SUBMITTED_OR_SCOPE_MISMATCH';
 end if;

 insert into public.executive_approval_requests(
  tenant_id,category,entity_type,entity_id,branch_id,created_by,amount_idr,reason,
  required_roles,allow_self_approval,source_version,expires_at
 ) values(
  p_tenant_id,p_category,p_entity_type,p_entity_id,p_branch_id,p_created_by,
  greatest(coalesce(p_amount_idr,0),0),left(coalesce(p_reason,''),1000),
  v_policy.required_roles,v_policy.allow_self_approval,v_source_version,now()+v_policy.expiry_after
 )
 on conflict(tenant_id,entity_type,entity_id) do update set
  status='pending',created_by=excluded.created_by,amount_idr=excluded.amount_idr,reason=excluded.reason,
  required_roles=excluded.required_roles,allow_self_approval=excluded.allow_self_approval,
  expires_at=excluded.expires_at,claimed_by=null,claimed_at=null,claim_expires_at=null,decided_by=null,decided_at=null,
  decision_reason=null,source_version=excluded.source_version,
  version=public.executive_approval_requests.version+1,updated_at=now()
 where public.executive_approval_requests.status in ('rejected','expired')
 returning id into v_id;
 v_created:=v_id is not null;

 if v_id is null then
  select id into v_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type=p_entity_type and entity_id=p_entity_id;
 end if;
 if v_created and p_entity_type='historical_cash_tender_backfill' then
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_created_by,'executive.approval.requested',p_entity_type,p_entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'branch_id',p_branch_id,'approval_id',v_id,
    'amount_idr',p_amount_idr,'approval_reference',left(p_reason,120),'required_roles',v_policy.required_roles));
 end if;
 return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.decide_approval(p_actor_user_id uuid, p_tenant_id uuid, p_branch_ids uuid[], p_approval_id uuid, p_decision text, p_reason text, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 a public.executive_approval_requests%rowtype;
 v_role text;
 v_effective_role text;
 v_delegator uuid;
 v_delegator_role text;
 v_limit bigint;
 v_updated integer:=0;
 v_source_version bigint;
 v_current_source_version bigint;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception using errcode='42501',message='APPROVAL_SERVICE_ROLE_REQUIRED';
 end if;
 if p_decision not in ('approve','reject') or length(btrim(coalesce(p_reason,'')))<8
   or p_expected_version is null or p_expected_version<1 then
  raise exception using errcode='22023',message='APPROVAL_DECISION_INPUT_INVALID';
 end if;
 select role into v_role from public.tenant_memberships
 where tenant_id=p_tenant_id and user_id=p_actor_user_id and status='active';
 if v_role is null then raise exception using errcode='42501',message='APPROVAL_TENANT_MEMBERSHIP_REQUIRED';end if;
 if exists(select 1 from unnest(coalesce(p_branch_ids,'{}'::uuid[])) x
  where not exists(select 1 from public.branches b where b.id=x and b.tenant_id=p_tenant_id)) then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 select * into a from public.executive_approval_requests
 where id=p_approval_id and tenant_id=p_tenant_id for update;
 if not found then raise exception using errcode='P0002',message='APPROVAL_NOT_FOUND';end if;
 if (a.branch_id is not null and not (a.branch_id=any(coalesce(p_branch_ids,'{}'::uuid[]))))
  or (a.branch_id is null and v_role is distinct from 'tenant_owner') then
  raise exception using errcode='42501',message='APPROVAL_BRANCH_SCOPE_DENIED';
 end if;
 if a.version<>p_expected_version then raise exception using errcode='40001',message='APPROVAL_STALE_VERSION';end if;
 if a.status in ('pending','claimed') and a.expires_at<=now() then
  update public.executive_approval_requests set status='expired',version=version+1,updated_at=now()
  where id=a.id returning version into a.version;
  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(p_actor_user_id,'executive.approval.expired',a.entity_type,a.entity_id::text,
   jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'branch_id',a.branch_id,'version',a.version));
  return jsonb_build_object('approval_id',a.id,'status','expired','version',a.version);
 end if;
 if a.status not in ('pending','claimed') then
  raise exception using errcode='55000',message='APPROVAL_NOT_PENDING_OR_EXPIRED';
 end if;
 if a.created_by=p_actor_user_id and not a.allow_self_approval then
  raise exception using errcode='42501',message='APPROVAL_SELF_APPROVAL_DENIED';
 end if;

 if a.entity_type='purchase_requisition' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.purchase_requisitions r
  where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='refund_record' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.refund_records r
  where r.id=a.entity_id and r.branch_id=a.branch_id and r.status='requested' for update;
 elsif a.entity_type='hr_payroll_run' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.hr_payroll_runs r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='branch_ops_compliance_check' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.branch_ops_compliance_checks r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.status='submitted' for update;
 elsif a.entity_type='finance_prior_period_adjustment' then
  select hashtextextended(to_jsonb(r)::text,0) into v_current_source_version
  from public.finance_prior_period_adjustments r
  where r.id=a.entity_id and r.tenant_id=p_tenant_id and r.branch_id=a.branch_id and r.status='submitted' for update;
 elsif a.entity_type='historical_cash_tender_backfill' then
  if a.category<>'finance' or a.allow_self_approval
    or not ('finance_controller'=any(coalesce(a.required_roles,'{}'::text[]))) then
   raise exception using errcode='42501',message='HISTORICAL_CASH_APPROVAL_POLICY_INVALID';
  end if;
  select hashtextextended(to_jsonb(s)::text,0) into v_current_source_version
  from public.pos_sales s
  join public.branches b on b.id=s.branch_id and b.tenant_id=p_tenant_id
  join public.pos_shifts sh on sh.id=s.shift_id and sh.branch_id=s.branch_id
  where s.id=a.entity_id and s.branch_id=a.branch_id
   and s.payment_method='cash' and s.payment_status='paid'
   and s.business_date is not null and s.total_idr=a.amount_idr
   and s.cashier_user_id=a.created_by
   and sh.status='closed'
   and sh.expected_cash_idr=s.total_idr
   and sh.counted_cash_idr=s.total_idr
   and coalesce(sh.cash_variance_idr,0)=0
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='paid')=1
   and (select count(*) from public.pos_sales x where x.shift_id=s.shift_id and x.payment_status='pending')=0
   and (select count(*) from public.pos_sale_items i where i.sale_id=s.id)>=1
   and (select count(*) from public.kitchen_tickets k where k.pos_sale_id=s.id)=1
   and (select count(*) from public.stock_movements m where m.reference_id=s.id)=2
   and not exists(select 1 from public.pos_tender_idempotency_requests i where i.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_tenders t where t.sale_id=s.id)
   and not exists(select 1 from public.pos_sale_receipts r where r.sale_id=s.id)
   and not exists(select 1 from public.finance_journal_entries j where j.source_id=s.id)
  for update of s,sh;
 end if;

 if v_current_source_version is null or v_current_source_version<>a.source_version then
  raise exception using errcode='40001',message='APPROVAL_SOURCE_VERSION_MISMATCH';
 end if;

 v_effective_role:=public.executive_approval_actor_role(p_actor_user_id,p_tenant_id,a.branch_id,a.required_roles);
 if v_effective_role is null then
  select d.delegator_user_id into v_delegator
  from public.executive_approval_delegations d
  where d.tenant_id=p_tenant_id and d.delegate_user_id=p_actor_user_id and d.category=a.category
   and (d.branch_id is null or d.branch_id is not distinct from a.branch_id)
   and d.approved_at is not null and d.revoked_at is null and now()>=d.starts_at and now()<d.ends_at
   and public.executive_approval_actor_role(d.delegator_user_id,p_tenant_id,a.branch_id,a.required_roles) is not null
  order by d.ends_at asc limit 1;
  if v_delegator is null then raise exception using errcode='42501',message='APPROVAL_ROLE_OR_DELEGATION_REQUIRED';end if;
  v_delegator_role:=public.executive_approval_actor_role(v_delegator,p_tenant_id,a.branch_id,a.required_roles);
 end if;

 v_limit:=case
  when coalesce(v_delegator_role,v_effective_role)='tenant_owner' then 9223372036854775807::bigint
  else coalesce((
   select case when coalesce(tm.permissions->>'approval_limit_idr','') ~ '^[0-9]+$'
    then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint end
   from public.tenant_memberships tm
   where tm.tenant_id=p_tenant_id and tm.user_id=coalesce(v_delegator,p_actor_user_id) and tm.status='active'
  ),0::bigint)
 end;
 if a.amount_idr>v_limit then raise exception using errcode='42501',message='APPROVAL_AMOUNT_LIMIT';end if;
 if a.status<>'claimed' or a.claimed_by is distinct from p_actor_user_id
   or a.claim_expires_at is null or a.claim_expires_at<=now() then
  raise exception using errcode='42501',message='APPROVAL_CLAIM_REQUIRED';
 end if;

 if a.entity_type='purchase_requisition' then
  perform public.erp_transition_purchase_requisition(
   a.entity_id,case when p_decision='approve' then 'approved' else 'rejected' end,p_actor_user_id,null
  );
  v_updated:=1;
 elsif a.entity_type='refund_record' then
  update public.refund_records set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   reviewed_by=p_actor_user_id,reviewed_at=now()
  where id=a.entity_id and status='requested';
  get diagnostics v_updated=row_count;
 elsif a.entity_type='hr_payroll_run' then
  if p_decision='approve' then
   perform public.hr_approve_payroll_run(a.entity_id,p_actor_user_id);
   v_updated:=1;
  else
   update public.hr_payroll_runs set status='cancelled',updated_at=now()
   where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
   get diagnostics v_updated=row_count;
  end if;
 elsif a.entity_type='branch_ops_compliance_check' then
  update public.branch_ops_compliance_checks set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else approved_by end,
   approved_at=case when p_decision='approve' then now() else approved_at end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 elsif a.entity_type='finance_prior_period_adjustment' then
  update public.finance_prior_period_adjustments set status=case when p_decision='approve' then 'approved' else 'rejected' end,
   approved_by=case when p_decision='approve' then p_actor_user_id else null end,
   approved_at=case when p_decision='approve' then now() else null end,updated_at=now()
  where id=a.entity_id and tenant_id=p_tenant_id and branch_id=a.branch_id and status='submitted' and created_by<>p_actor_user_id;
  get diagnostics v_updated=row_count;
 elsif a.entity_type='historical_cash_tender_backfill' then
  -- The source sale is immutable here; the approval ledger transition is the authorization event.
  v_updated:=1;
 else
  raise exception using errcode='22023',message='APPROVAL_SOURCE_TYPE_UNSUPPORTED';
 end if;

 if v_updated<>1 then raise exception using errcode='40001',message='APPROVAL_SOURCE_STALE_OR_ALREADY_CHANGED';end if;
 v_source_version:=a.source_version+1;
 update public.executive_approval_requests set status=case when p_decision='approve' then 'approved' else 'rejected' end,
  decided_by=p_actor_user_id,decided_at=now(),decision_reason=left(p_reason,1000),source_version=v_source_version,
  version=version+1,updated_at=now() where id=a.id returning version into a.version;
 insert into public.executive_approval_decisions(tenant_id,approval_id,actor_user_id,decision,reason,source_version,delegated_by)
 values(p_tenant_id,a.id,p_actor_user_id,p_decision,left(p_reason,1000),v_source_version,v_delegator);
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'executive.approval.'||p_decision,a.entity_type,a.entity_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'approval_id',a.id,'source_version',v_source_version,'delegated_by',v_delegator,'reason',left(p_reason,1000)));
 return jsonb_build_object('approval_id',a.id,'decision',p_decision,'source_version',v_source_version,'version',a.version);
end $function$;

commit;
