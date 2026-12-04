-- Reconstruct immutable cash-reconciliation evidence for the seven pre-reviewed
-- QA-DLICE-A historical sales. This does not alter closed shifts or sale ledgers.
-- Restricted to exact sale IDs, branch and tenant; service-role RPC only.
begin;

create or replace function public.pos_reconcile_historical_cash_shift_atomic(
  p_shift_id uuid,
  p_reference text
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_sale public.pos_sales%rowtype;
  v_shift public.pos_shifts%rowtype;
  v_tenant_id uuid;
  v_cash_sales bigint;
  v_cash_in bigint;
  v_cash_out bigint;
  v_cash_refunds bigint;
  v_expected bigint;
  v_variance bigint;
  v_tender_count integer;
  v_receipt_count integer;
  v_finance_count integer;
  v_item_count integer;
  v_kds_count integer;
  v_stock_count integer;
  v_pending_count integer;
  v_refund_count integer;
  v_existing public.pos_cash_reconciliation_snapshots%rowtype;
  v_close_existing public.pos_shift_close_snapshots%rowtype;
  v_snapshot_id uuid;
  v_close_snapshot_id uuid;
  v_ledger jsonb;
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    raise exception using errcode='42501', message='POS_SERVICE_ROLE_REQUIRED';
  end if;

  if p_shift_id is null or p_reference is null
     or length(btrim(p_reference)) not between 8 and 120 then
    raise exception using errcode='22023', message='POS_HISTORICAL_RECONCILIATION_INPUT_INVALID';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('historical-cash-shift:'||p_shift_id::text,0));

  select s.* into v_sale
  from public.pos_sales s
  where s.shift_id=p_shift_id
    and s.id in (
      'a563f13d-5bfc-4c8a-b5c9-5854e491f2c8'::uuid,
      '289613a8-29e2-4545-aefb-c5b70e229609'::uuid,
      '10772b2d-c6c0-44f8-b2fe-2e9417a16dbe'::uuid,
      '9c9c35b1-7455-4f01-ba5c-67855d53d0bf'::uuid,
      '8b0a6dd0-ba2c-4889-a951-95340e31afdf'::uuid,
      'ba4f1628-b8a2-4652-8748-ab89926f8cbb'::uuid,
      'cbce8b2d-623b-45c8-9754-108903a02df9'::uuid
    )
  for update;

  if not found then
    raise exception using errcode='P0002', message='POS_HISTORICAL_SHIFT_NOT_IN_APPROVED_REPAIR_SET';
  end if;

  select b.tenant_id into v_tenant_id
  from public.branches b
  where b.id=v_sale.branch_id and b.code='QA-DLICE-A';

  if v_tenant_id is distinct from '00000000-0000-4000-8000-000000000001'::uuid then
    raise exception using errcode='42501', message='POS_HISTORICAL_TENANT_BRANCH_SCOPE_MISMATCH';
  end if;

  select * into v_shift
  from public.pos_shifts sh
  where sh.id=p_shift_id and sh.branch_id=v_sale.branch_id
  for update;

  if not found or v_shift.status <> 'closed' or v_shift.closed_by is null
     or v_sale.payment_method <> 'cash' or v_sale.payment_status <> 'paid'
     or v_sale.business_date is null or v_sale.total_idr <= 0 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_OR_SALE_NOT_ELIGIBLE';
  end if;

  select count(*)::integer into v_pending_count
  from public.pos_sales s
  where s.shift_id=p_shift_id and s.payment_status='pending';

  if v_pending_count <> 0 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_HAS_PENDING_PAYMENTS';
  end if;

  if (select count(*) from public.pos_sales s
      where s.shift_id=p_shift_id and s.payment_status in ('paid','refunded')) <> 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_SALE_COUNT_MISMATCH';
  end if;

  select count(*)::integer into v_item_count
  from public.pos_sale_items i where i.sale_id=v_sale.id;
  select count(*)::integer into v_kds_count
  from public.kitchen_tickets k where k.pos_sale_id=v_sale.id;
  select count(*)::integer into v_stock_count
  from public.stock_movements sm where sm.reference_id=v_sale.id;

  if v_item_count < 1 or v_kds_count <> 1 or v_stock_count <> 2 then
    raise exception using errcode='23514', message='POS_HISTORICAL_OPERATIONAL_EVIDENCE_INCOMPLETE';
  end if;

  select count(*)::integer into v_tender_count
  from public.pos_sale_tenders t
  where t.sale_id=v_sale.id and t.branch_id=v_sale.branch_id
    and t.payment_method='cash' and t.amount_idr=v_sale.total_idr;

  select count(*)::integer into v_receipt_count
  from public.pos_sale_receipts r
  where r.sale_id=v_sale.id and r.branch_id=v_sale.branch_id
    and r.receipt_version=1;

  select count(*)::integer into v_finance_count
  from public.finance_journal_entries f
  where f.source_id=v_sale.id and f.source_type='pos_sale_payment'
    and f.branch_id=v_sale.branch_id and f.entry_date=v_sale.business_date
    and f.amount_idr=v_sale.total_idr and f.status='posted';

  if v_tender_count <> 1 or v_receipt_count <> 1 or v_finance_count <> 1 then
    raise exception using errcode='23514', message='POS_HISTORICAL_PAYMENT_EVIDENCE_INCOMPLETE';
  end if;

  select coalesce(sum(t.amount_idr),0)::bigint into v_cash_sales
  from public.pos_sale_tenders t
  join public.pos_sales s on s.id=t.sale_id
  where s.shift_id=p_shift_id and s.payment_status in ('paid','refunded')
    and t.payment_method='cash';

  select
    coalesce(sum(m.amount_idr) filter (where m.movement_type='cash_in'),0)::bigint,
    coalesce(sum(m.amount_idr) filter (where m.movement_type='cash_out'),0)::bigint
  into v_cash_in,v_cash_out
  from public.pos_shift_cash_movements m
  where m.shift_id=p_shift_id;

  select coalesce(sum(rf.amount_idr),0)::bigint, count(*)::integer
  into v_cash_refunds,v_refund_count
  from public.refund_records rf
  join public.pos_sales s on s.id=rf.pos_sale_id
  where s.shift_id=p_shift_id and s.payment_method='cash' and rf.status='processed';

  v_expected := v_shift.opening_cash_idr + v_cash_sales + v_cash_in - v_cash_out - v_cash_refunds;
  v_variance := v_shift.counted_cash_idr - v_expected;

  if v_expected <> v_shift.expected_cash_idr
     or v_variance <> 0
     or coalesce(v_shift.cash_variance_idr,0) <> 0
     or v_shift.counted_cash_idr is null then
    raise exception using errcode='23514', message='POS_HISTORICAL_CASH_LEDGER_DOES_NOT_RECONCILE';
  end if;

  select * into v_existing
  from public.pos_cash_reconciliation_snapshots c
  where c.shift_id=p_shift_id
  order by c.created_at desc
  limit 1;

  if found then
    if v_existing.tenant_id <> v_tenant_id
       or v_existing.branch_id <> v_sale.branch_id
       or v_existing.expected_cash_idr <> v_expected
       or v_existing.counted_cash_idr <> v_shift.counted_cash_idr
       or v_existing.variance_idr <> 0 then
      raise exception using errcode='23514', message='POS_HISTORICAL_CASH_SNAPSHOT_CONFLICT';
    end if;
    select * into v_close_existing
    from public.pos_shift_close_snapshots c
    where c.shift_id=p_shift_id
    limit 1;
    if found then
      if v_close_existing.tenant_id <> v_tenant_id
         or v_close_existing.branch_id <> v_sale.branch_id
         or v_close_existing.expected_cash_idr <> v_expected
         or v_close_existing.counted_cash_idr <> v_shift.counted_cash_idr
         or v_close_existing.variance_idr <> 0 then
        raise exception using errcode='23514', message='POS_HISTORICAL_SHIFT_CLOSE_SNAPSHOT_CONFLICT';
      end if;
    else
      insert into public.pos_shift_close_snapshots(
        tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,
        counted_cash_idr,variance_idr,ledger_snapshot
      ) values (
        v_tenant_id,v_sale.branch_id,p_shift_id,v_shift.closed_by,v_expected,
        v_shift.counted_cash_idr,0,v_existing.ledger_snapshot
      ) returning id into v_close_snapshot_id;
    end if;
    return jsonb_build_object(
      'snapshotId',v_existing.id,'shiftCloseSnapshotId',coalesce(v_close_existing.id,v_close_snapshot_id),
      'shiftId',p_shift_id,'saleId',v_sale.id,
      'expectedCashIdr',v_expected,'countedCashIdr',v_shift.counted_cash_idr,
      'varianceIdr',0,'idempotentReplay',true
    );
  end if;

  v_ledger := jsonb_build_object(
    'source','historical_cash_reconciliation_reconstruction',
    'reference',p_reference,
    'saleId',v_sale.id,
    'transactionCode',v_sale.transaction_code,
    'businessDate',v_sale.business_date,
    'cashierUserId',v_sale.cashier_user_id,
    'shiftClosedBy',v_shift.closed_by,
    'openingCashIdr',v_shift.opening_cash_idr,
    'cashSalesIdr',v_cash_sales,
    'cashInIdr',v_cash_in,
    'cashOutIdr',v_cash_out,
    'cashRefundsIdr',v_cash_refunds,
    'refundCount',v_refund_count,
    'pendingPaymentCount',v_pending_count,
    'saleItemCount',v_item_count,
    'kdsTicketCount',v_kds_count,
    'stockMovementCount',v_stock_count,
    'tenderCount',v_tender_count,
    'receiptCount',v_receipt_count,
    'financeJournalCount',v_finance_count,
    'financeFiscalPeriodId',(select f.fiscal_period_id from public.finance_journal_entries f
      where f.source_id=v_sale.id and f.source_type='pos_sale_payment' limit 1),
    'expectedCashIdr',v_expected,
    'countedCashIdr',v_shift.counted_cash_idr,
    'varianceIdr',v_variance
  );

  insert into public.pos_cash_reconciliation_snapshots(
    tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,
    counted_cash_idr,variance_idr,ledger_snapshot,reason
  ) values (
    v_tenant_id,v_sale.branch_id,p_shift_id,v_shift.closed_by,v_expected,
    v_shift.counted_cash_idr,0,v_ledger,left(p_reference,500)
  ) returning id into v_snapshot_id;

  insert into public.pos_shift_close_snapshots(
    tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,
    counted_cash_idr,variance_idr,ledger_snapshot
  ) values (
    v_tenant_id,v_sale.branch_id,p_shift_id,v_shift.closed_by,v_expected,
    v_shift.counted_cash_idr,0,v_ledger
  ) returning id into v_close_snapshot_id;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values (
    v_shift.closed_by,'pos_historical_cash_reconciliation_reconstructed',
    'pos_cash_reconciliation_snapshot',v_snapshot_id::text,
    jsonb_build_object(
      'tenant_id',v_tenant_id,'branch_id',v_sale.branch_id,'shift_id',p_shift_id,
      'sale_id',v_sale.id,'transaction_code',v_sale.transaction_code,
      'expected_cash_idr',v_expected,'counted_cash_idr',v_shift.counted_cash_idr,
      'variance_idr',0,'reference',p_reference,
      'shift_close_snapshot_id',v_close_snapshot_id
    )
  );

  return jsonb_build_object(
    'snapshotId',v_snapshot_id,'shiftCloseSnapshotId',v_close_snapshot_id,
    'shiftId',p_shift_id,'saleId',v_sale.id,
    'expectedCashIdr',v_expected,'countedCashIdr',v_shift.counted_cash_idr,
    'varianceIdr',0,'idempotentReplay',false
  );
end;
$function$;

revoke all on function public.pos_reconcile_historical_cash_shift_atomic(uuid,text)
  from public,anon,authenticated;
grant execute on function public.pos_reconcile_historical_cash_shift_atomic(uuid,text)
  to service_role;

commit;
