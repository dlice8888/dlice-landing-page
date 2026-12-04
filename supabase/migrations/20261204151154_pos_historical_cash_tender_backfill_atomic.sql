-- Controlled repair path for the seven reviewed QA-DLICE-A paid cash sales.
-- This is a forward-only RPC; it does not mutate or rewrite prior migration history.
-- Controlled repair path for historical paid cash sales whose original POS flow
-- persisted the sale/KDS/stock/shift evidence but omitted tender, receipt and Finance.
-- The posting date is the sale's business_date (not the repair execution date).
begin;

create or replace function public.pos_backfill_historical_cash_tender_atomic(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_actor_user_id uuid,
  p_sale_id uuid,
  p_idempotency_key text,
  p_reference text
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
  v_period_id uuid;
  v_period_status text;
  v_period_count integer;
  v_paid_sales integer;
  v_item_count integer;
  v_tender_id uuid;
  v_fingerprint text;
  v_response jsonb;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='POS_SERVICE_ROLE_REQUIRED';
  end if;

  if p_tenant_id is null or p_branch_id is null or p_actor_user_id is null
     or p_sale_id is null
     or p_idempotency_key is null
     or length(btrim(p_idempotency_key)) not between 8 and 120
     or p_reference is null or length(btrim(p_reference)) not between 8 and 120 then
    raise exception using errcode='22023', message='POS_HISTORICAL_BACKFILL_INPUT_INVALID';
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

  select count(*) into v_item_count
  from public.pos_sale_items
  where sale_id=p_sale_id;

  if v_item_count < 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SALE_ITEMS_MISSING';
  end if;

  v_fingerprint := encode(extensions.digest(
    jsonb_build_object(
      'tenant_id',p_tenant_id,
      'branch_id',p_branch_id,
      'actor_user_id',p_actor_user_id,
      'sale_id',p_sale_id,
      'payment_method','cash',
      'amount_idr',v_sale.total_idr,
      'business_date',v_sale.business_date,
      'reference',p_reference
    )::text,'sha256'
  ),'hex');

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));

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

  if exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
     or exists(select 1 from public.pos_sale_tenders where sale_id=p_sale_id)
     or exists(select 1 from public.pos_sale_receipts where sale_id=p_sale_id)
     or exists(select 1 from public.finance_journal_entries where source_id=p_sale_id) then
    raise exception using errcode='23514', message='POS_HISTORICAL_BACKFILL_PARTIAL_OR_ALREADY_FINALIZED';
  end if;

  select count(*), (array_agg(id))[1], (array_agg(status))[1]
    into v_period_count, v_period_id, v_period_status
  from public.fiscal_periods
  where v_sale.business_date between starts_on and ends_on;

  if v_period_count > 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_FISCAL_PERIOD_AMBIGUOUS';
  end if;

  if v_period_count = 1 and v_period_status <> 'open' then
    raise exception using errcode='23514', message='POS_HISTORICAL_FISCAL_PERIOD_CLOSED';
  end if;

  insert into public.pos_sale_tenders(
    sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by
  ) values (
    p_sale_id,p_branch_id,1,'cash',v_sale.total_idr,left(p_reference,120),p_actor_user_id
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
        'reason','legacy_paid_cash_sale_missing_tender'
      )
    ),
    p_actor_user_id
  );

  insert into public.finance_journal_entries(
    fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date,
    debit_account,credit_account,amount_idr,description,status,created_by
  ) values (
    v_period_id,'POSPAY-'||left(v_sale.transaction_code,45),p_branch_id,
    'pos_sale_payment',p_sale_id,v_sale.business_date,
    'Cash on Hand','Sales Revenue',v_sale.total_idr,
    'Historical POS cash payment for '||v_sale.transaction_code||' ('||p_reference||')',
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
    'financeEntryDate',v_sale.business_date,
    'fiscalPeriodId',v_period_id,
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
      'finance_entry_date',v_sale.business_date
    )
  );

  return v_response;
end;
$function$;

revoke all on function public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)
  from public, anon, authenticated;
grant execute on function public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)
  to service_role;

commit;
