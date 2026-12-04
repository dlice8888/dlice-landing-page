-- Finance authorization gate for the seven historical Cash tender repairs.
-- The legacy RPC is retained for provenance but becomes non-executable by API roles.
-- All posting is routed through an explicit Finance Controller + OPEN period contract.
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
  v_period public.fiscal_periods%rowtype;
  v_period_count integer;
  v_controller_assignment_count integer;
  v_membership_count integer;
  v_result jsonb;
  v_journal_count integer;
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

  if not found or v_sale.cashier_user_id is distinct from p_actor_user_id then
    raise exception using errcode='42501', message='POS_HISTORICAL_CASHIER_ACTOR_MISMATCH';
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
    and ba.starts_on<=current_date
    and (ba.ends_on is null or ba.ends_on>=current_date)
    and jp.code='finance_controller'
    and jp.is_active=true;

  if v_controller_assignment_count <> 1 then
    raise exception using errcode='42501', message='POS_FINANCE_CONTROLLER_BRANCH_ASSIGNMENT_REQUIRED';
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

  v_result := public.pos_backfill_historical_cash_tender_atomic(
    p_tenant_id,p_branch_id,p_actor_user_id,p_sale_id,p_idempotency_key,p_reference
  );

  update public.finance_journal_entries
  set fiscal_period_id=p_fiscal_period_id,
      entry_date=p_approved_posting_date,
      description=left(description||' | Finance Controller approval '||btrim(p_finance_controller_approval_reference),1000)
  where source_type='pos_sale_payment'
    and source_id=p_sale_id
    and branch_id=p_branch_id;

  get diagnostics v_journal_count = row_count;
  if v_journal_count <> 1 then
    raise exception using errcode='23514', message='POS_FINANCE_BACKFILL_JOURNAL_REASSIGNMENT_FAILED';
  end if;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  select p_finance_controller_user_id,
    'finance.historical_cash_tender.adjustment_authorized',
    'pos_sale',
    p_sale_id::text,
    jsonb_build_object(
      'tenant_id',p_tenant_id,
      'branch_id',p_branch_id,
      'cashier_user_id',p_actor_user_id,
      'finance_controller_user_id',p_finance_controller_user_id,
      'finance_controller_approval_reference',btrim(p_finance_controller_approval_reference),
      'fiscal_period_id',p_fiscal_period_id,
      'fiscal_period_code',v_period.period_code,
      'source_business_date',v_sale.business_date,
      'approved_posting_date',p_approved_posting_date,
      'sale_id',p_sale_id,
      'amount_idr',v_sale.total_idr
    )
  where not exists (
    select 1 from public.admin_audit_logs l
    where l.actor_user_id=p_finance_controller_user_id
      and l.action='finance.historical_cash_tender.adjustment_authorized'
      and l.entity_type='pos_sale'
      and l.entity_id=p_sale_id::text
      and l.metadata->>'finance_controller_approval_reference'=btrim(p_finance_controller_approval_reference)
  );

  return v_result || jsonb_build_object(
    'sourceBusinessDate',v_sale.business_date,
    'financeEntryDate',p_approved_posting_date,
    'fiscalPeriodId',p_fiscal_period_id,
    'fiscalPeriodCode',v_period.period_code,
    'financeApprovalReference',btrim(p_finance_controller_approval_reference),
    'financeControllerUserId',p_finance_controller_user_id,
    'approvalGate','passed'
  );
end;
$function$;

revoke all on function public.pos_backfill_historical_cash_tender_approved_atomic(
  uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date
) from public, anon, authenticated;
grant execute on function public.pos_backfill_historical_cash_tender_approved_atomic(
  uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date
) to service_role;

commit;
