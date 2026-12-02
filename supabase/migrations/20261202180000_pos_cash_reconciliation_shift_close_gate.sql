-- POS cash reconciliation snapshot and database-enforced shift-close gate.
-- Staging/disposable change only; production must remain untouched.

alter table public.cash_reconciliations
  add column if not exists tenant_id uuid,
  add column if not exists ledger_snapshot jsonb,
  add column if not exists snapshot_sha256 text,
  add column if not exists snapshot_at timestamptz,
  add column if not exists close_snapshot_id uuid;

update public.cash_reconciliations cr
set tenant_id = b.tenant_id
from public.branches b
where cr.branch_id = b.id
  and cr.tenant_id is null;

alter table public.cash_reconciliations
  alter column tenant_id set not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'cash_reconciliations_tenant_id_fkey'
      and conrelid = 'public.cash_reconciliations'::regclass
  ) then
    alter table public.cash_reconciliations
      add constraint cash_reconciliations_tenant_id_fkey
      foreign key (tenant_id) references public.tenants(id) on delete restrict;
  end if;
end $$;

create unique index if not exists cash_reconciliations_one_snapshot_per_shift
  on public.cash_reconciliations (tenant_id, branch_id, shift_id)
  where shift_id is not null;

alter table public.pos_shifts
  add column if not exists close_snapshot_id uuid,
  add column if not exists close_snapshot_sha256 text,
  add column if not exists close_snapshot jsonb,
  add column if not exists close_snapshot_at timestamptz;

create or replace function public.erp_reconcile_cash_drawer(
  p_shift_id uuid,
  p_counted_cash_idr bigint,
  p_actor_user_id uuid,
  p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_shift public.pos_shifts%rowtype;
  v_branch public.branches%rowtype;
  v_existing public.cash_reconciliations%rowtype;
  v_cash_sales bigint := 0;
  v_cash_refunds bigint := 0;
  v_cash_in bigint := 0;
  v_cash_out bigint := 0;
  v_pending_orders integer := 0;
  v_pending_payments integer := 0;
  v_expected bigint;
  v_variance bigint;
  v_business_date date;
  v_code text;
  v_ledger jsonb;
  v_snapshot text;
  v_reconciliation public.cash_reconciliations%rowtype;
begin
  if p_counted_cash_idr is null or p_counted_cash_idr < 0 or p_counted_cash_idr > 1000000000
  then
    raise exception 'invalid_counted_cash';
  end if;

  select * into v_shift
  from public.pos_shifts
  where id = p_shift_id
  for update;
  if not found then raise exception 'shift_not_found'; end if;
  if v_shift.status <> 'open' then raise exception 'shift_not_open'; end if;

  select * into v_branch
  from public.branches
  where id = v_shift.branch_id;
  if not found then raise exception 'branch_not_found'; end if;

  select * into v_existing
  from public.cash_reconciliations
  where tenant_id = v_branch.tenant_id
    and branch_id = v_shift.branch_id
    and shift_id = v_shift.id;
  if found then
    if v_existing.cash_counted_idr <> p_counted_cash_idr
    then
      raise exception 'reconciliation_snapshot_immutable';
    end if;
    return jsonb_build_object(
      'ok', true,
      'idempotent_replay', true,
      'reconciliationId', v_existing.id,
      'tenantId', v_existing.tenant_id,
      'branchId', v_existing.branch_id,
      'shiftId', v_existing.shift_id,
      'expectedCashIdr', v_existing.cash_expected_idr,
      'countedCashIdr', v_existing.cash_counted_idr,
      'varianceIdr', v_existing.cash_variance_idr,
      'ledger', v_existing.ledger_snapshot,
      'snapshotSha256', v_existing.snapshot_sha256
    );
  end if;

  select coalesce(sum(total_idr), 0)
  into v_cash_sales
  from public.pos_sales
  where branch_id = v_shift.branch_id
    and shift_id = v_shift.id
    and payment_method = 'cash'
    and payment_status = 'paid';

  select coalesce(sum(r.amount_idr), 0)
  into v_cash_refunds
  from public.refund_records r
  join public.pos_sales s on s.id = r.pos_sale_id
  where s.branch_id = v_shift.branch_id
    and s.shift_id = v_shift.id
    and r.status = 'processed'
    and s.payment_method = 'cash';

  select coalesce(sum(amount_idr), 0)
  into v_cash_in
  from public.branch_expenses
  where branch_id = v_shift.branch_id
    and payment_method = 'cash'
    and status = 'approved'
    and created_at >= v_shift.opened_at
    and created_at < coalesce(v_shift.closed_at, now());

  select coalesce(sum(amount_idr), 0)
  into v_cash_out
  from public.branch_expenses
  where branch_id = v_shift.branch_id
    and payment_method = 'cash'
    and status = 'paid'
    and created_at >= v_shift.opened_at
    and created_at < coalesce(v_shift.closed_at, now());

  select count(*)
  into v_pending_orders
  from public.orders
  where branch_id = v_shift.branch_id
    and payment_status in ('pending', 'failed')
    and created_at >= v_shift.opened_at
    and created_at < coalesce(v_shift.closed_at, now());

  select count(*)
  into v_pending_payments
  from public.payment_records p
  join public.orders o on o.id = p.order_id
  where o.branch_id = v_shift.branch_id
    and p.status in ('unpaid', 'pending_verification')
    and p.created_at >= v_shift.opened_at
    and p.created_at < coalesce(v_shift.closed_at, now());

  v_expected := v_shift.opening_cash_idr + v_cash_sales - v_cash_refunds - v_cash_in - v_cash_out;
  v_expected := greatest(v_expected, 0);
  v_variance := p_counted_cash_idr - v_expected;
  v_business_date := (v_shift.opened_at at time zone coalesce(v_branch.timezone, 'Asia/Jakarta'))::date;

  v_ledger := jsonb_build_object(
    'openingCashIdr', v_shift.opening_cash_idr,
    'cashSalesIdr', v_cash_sales,
    'cashRefundsIdr', v_cash_refunds,
    'cashInIdr', v_cash_in,
    'cashOutIdr', v_cash_out,
    'pendingOrderCount', v_pending_orders,
    'pendingPaymentCount', v_pending_payments
  );
  v_snapshot := v_ledger::text || '|tenant=' || v_branch.tenant_id::text
    || '|branch=' || v_shift.branch_id::text || '|shift=' || v_shift.id::text
    || '|expected=' || v_expected::text || '|counted=' || p_counted_cash_idr::text;
  v_code := 'REC-' || to_char(v_business_date, 'YYYYMMDD') || '-' ||
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  insert into public.cash_reconciliations (
    tenant_id, reconciliation_code, branch_id, shift_id, business_date,
    cash_expected_idr, cash_counted_idr, bank_expected_idr, bank_received_idr,
    qris_expected_idr, qris_received_idr, status, prepared_by, notes,
    ledger_snapshot, snapshot_sha256, snapshot_at
  ) values (
    v_branch.tenant_id, v_code, v_shift.branch_id, v_shift.id, v_business_date,
    v_expected, p_counted_cash_idr, 0, 0, 0, 0, 'submitted', p_actor_user_id,
    left(coalesce(p_notes, ''), 500), v_ledger,
    encode(extensions.digest(v_snapshot, 'sha256'), 'hex'), now()
  )
  returning * into v_reconciliation;

  insert into public.admin_audit_logs (
    actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_actor_user_id, 'pos_cash_reconciliation_snapshot',
    'cash_reconciliation', v_reconciliation.id::text,
    jsonb_build_object(
      'tenant_id', v_branch.tenant_id,
      'branch_id', v_shift.branch_id,
      'shift_id', v_shift.id,
      'expected_cash_idr', v_expected,
      'counted_cash_idr', p_counted_cash_idr,
      'cash_variance_idr', v_variance,
      'snapshot_sha256', v_reconciliation.snapshot_sha256
    )
  );

  return jsonb_build_object(
    'ok', true,
    'idempotent_replay', false,
    'reconciliationId', v_reconciliation.id,
    'tenantId', v_reconciliation.tenant_id,
    'branchId', v_reconciliation.branch_id,
    'shiftId', v_reconciliation.shift_id,
    'expectedCashIdr', v_reconciliation.cash_expected_idr,
    'countedCashIdr', v_reconciliation.cash_counted_idr,
    'varianceIdr', v_reconciliation.cash_variance_idr,
    'ledger', v_reconciliation.ledger_snapshot,
    'snapshotSha256', v_reconciliation.snapshot_sha256
  );
end $$;

revoke all on function public.erp_reconcile_cash_drawer(uuid,bigint,uuid,text) from public, anon, authenticated;
grant execute on function public.erp_reconcile_cash_drawer(uuid,bigint,uuid,text) to service_role;

create or replace function public.pos_require_cash_reconciliation()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_tenant_id uuid;
  v_reconciliation public.cash_reconciliations%rowtype;
  v_snapshot text;
begin
  if old.status = 'open' and new.status = 'closed' then
    select tenant_id into v_tenant_id
    from public.branches
    where id = new.branch_id;

    select * into v_reconciliation
    from public.cash_reconciliations
    where tenant_id = v_tenant_id
      and branch_id = new.branch_id
      and shift_id = new.id
      and status in ('submitted', 'approved')
    for update;

    if not found then
      raise exception 'cash_reconciliation_required';
    end if;
    if v_reconciliation.cash_counted_idr <> new.counted_cash_idr then
      raise exception 'cash_reconciliation_count_mismatch';
    end if;

    v_snapshot := jsonb_build_object(
      'tenantId', v_tenant_id,
      'branchId', new.branch_id,
      'shiftId', new.id,
      'reconciliationId', v_reconciliation.id,
      'expectedCashIdr', v_reconciliation.cash_expected_idr,
      'countedCashIdr', v_reconciliation.cash_counted_idr,
      'varianceIdr', v_reconciliation.cash_variance_idr,
      'snapshotSha256', v_reconciliation.snapshot_sha256,
      'closedAt', now()
    )::text;

    new.close_snapshot_id := v_reconciliation.id;
    new.close_snapshot_sha256 := encode(extensions.digest(v_snapshot, 'sha256'), 'hex');
    new.close_snapshot := v_reconciliation.ledger_snapshot ||
      jsonb_build_object(
        'reconciliationId', v_reconciliation.id,
        'snapshotSha256', v_reconciliation.snapshot_sha256,
        'closedAt', now()
      );
    new.close_snapshot_at := now();
  end if;
  return new;
end $$;

drop trigger if exists pos_require_cash_reconciliation on public.pos_shifts;
create trigger pos_require_cash_reconciliation
before update of status on public.pos_shifts
for each row execute function public.pos_require_cash_reconciliation();

revoke all on function public.pos_require_cash_reconciliation() from public, anon, authenticated;

create or replace function public.pos_cash_reconciliation_immutable()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'cash_reconciliation_snapshot_delete_forbidden';
  end if;
  if old.tenant_id is distinct from new.tenant_id
    or old.branch_id is distinct from new.branch_id
    or old.shift_id is distinct from new.shift_id
    or old.business_date is distinct from new.business_date
    or old.cash_expected_idr is distinct from new.cash_expected_idr
    or old.cash_counted_idr is distinct from new.cash_counted_idr
    or old.cash_variance_idr is distinct from new.cash_variance_idr
    or old.ledger_snapshot is distinct from new.ledger_snapshot
    or old.snapshot_sha256 is distinct from new.snapshot_sha256
    or old.snapshot_at is distinct from new.snapshot_at
  then
    raise exception 'cash_reconciliation_snapshot_immutable';
  end if;
  return new;
end $$;

drop trigger if exists pos_cash_reconciliation_immutable on public.cash_reconciliations;
create trigger pos_cash_reconciliation_immutable
before update or delete on public.cash_reconciliations
for each row execute function public.pos_cash_reconciliation_immutable();

revoke all on function public.pos_cash_reconciliation_immutable() from public, anon, authenticated;

create or replace function public.pos_cash_reconciliation_tenant_branch_match()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_tenant_id uuid;
begin
  select tenant_id into v_tenant_id
  from public.branches
  where id = new.branch_id;
  if not found or v_tenant_id is distinct from new.tenant_id then
    raise exception 'cash_reconciliation_tenant_branch_mismatch';
  end if;
  return new;
end $$;

drop trigger if exists pos_cash_reconciliation_tenant_branch_match on public.cash_reconciliations;
create trigger pos_cash_reconciliation_tenant_branch_match
before insert or update of tenant_id, branch_id on public.cash_reconciliations
for each row execute function public.pos_cash_reconciliation_tenant_branch_match();

revoke all on function public.pos_cash_reconciliation_tenant_branch_match() from public, anon, authenticated;
