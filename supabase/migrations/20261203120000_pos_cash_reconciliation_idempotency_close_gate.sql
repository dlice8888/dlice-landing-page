-- Enforce immutable/idempotent cash reconciliation snapshots and a database
-- close gate. This migration deliberately does not mutate existing business rows.
do $$
begin
 if exists (
  select 1 from public.pos_cash_reconciliation_snapshots
  group by shift_id having count(*) > 1
 ) then
  raise exception 'pos_cash_reconciliation_duplicate_shift_preflight_failed';
 end if;
end $$;

create unique index if not exists pos_cash_reconciliation_snapshots_shift_id_key
 on public.pos_cash_reconciliation_snapshots(shift_id);

create or replace function public.reject_pos_cash_reconciliation_snapshot_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
 raise exception using errcode='55000', message='pos_cash_reconciliation_snapshot_immutable';
end;
$$;
revoke all on function public.reject_pos_cash_reconciliation_snapshot_mutation() from public, anon, authenticated, service_role;
drop trigger if exists pos_cash_reconciliation_snapshot_immutable on public.pos_cash_reconciliation_snapshots;
create trigger pos_cash_reconciliation_snapshot_immutable
 before update or delete on public.pos_cash_reconciliation_snapshots
 for each row execute function public.reject_pos_cash_reconciliation_snapshot_mutation();

-- Extend the existing RPC in place, retaining its exact signature, SECURITY
-- INVOKER behavior, tenant checks, service-role gate and current ledger formula.
do $$
declare
 v_def text;
 v_old text;
 v_new text;
begin
 v_def := pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure);
 v_old := 'v_id uuid; v_supervisor boolean;';
 v_new := 'v_id uuid; v_supervisor boolean; v_existing public.pos_cash_reconciliation_snapshots%rowtype;';
 if position(v_old in v_def)=0 then raise exception 'pos_reconcile_rpc_declaration_anchor_missing'; end if;
 v_def := replace(v_def,v_old,v_new);
 v_old := ' insert into public.pos_cash_reconciliation_snapshots(tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot,reason)
 values(p_tenant_id,p_branch_id,p_shift_id,p_actor_user_id,v_expected,p_counted_cash_idr,v_variance,v_ledger,left(p_reason,500)) returning id into v_id;';
 v_new := ' select * into v_existing from public.pos_cash_reconciliation_snapshots where shift_id=p_shift_id for update;
 if found then
  if v_existing.tenant_id=p_tenant_id and v_existing.branch_id=p_branch_id
   and v_existing.actor_user_id=p_actor_user_id
   and v_existing.expected_cash_idr=v_expected and v_existing.counted_cash_idr=p_counted_cash_idr
   and v_existing.variance_idr=v_variance and v_existing.ledger_snapshot=v_ledger
   and v_existing.reason=left(p_reason,500) then
   return jsonb_build_object(''reconciliationId'',v_existing.id,''tenantId'',p_tenant_id,''branchId'',p_branch_id,''shiftId'',p_shift_id,
    ''expectedCashIdr'',v_expected,''countedCashIdr'',p_counted_cash_idr,''varianceIdr'',v_variance,''ledger'',v_ledger);
  end if;
  raise exception ''pos_cash_reconciliation_idempotency_conflict'';
 end if;
' || v_old;
 if position(v_old in v_def)=0 then raise exception 'pos_reconcile_rpc_insert_anchor_missing'; end if;
 v_def := replace(v_def,v_old,v_new);
 execute v_def;

 v_def := pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure);
 v_old := 'v_ledger jsonb; v_closed public.pos_shifts%rowtype;';
 v_new := 'v_ledger jsonb; v_closed public.pos_shifts%rowtype; v_reconciliation public.pos_cash_reconciliation_snapshots%rowtype;';
 if position(v_old in v_def)=0 then raise exception 'pos_close_rpc_declaration_anchor_missing'; end if;
 v_def := replace(v_def,v_old,v_new);
 v_old := ' v_ledger:=jsonb_build_object(''openingCashIdr'',v_shift.opening_cash_idr,''cashSalesIdr'',v_sales,''cashInIdr'',v_in,
  ''cashOutIdr'',v_out,''cashRefundsIdr'',v_refunds,''pendingPaymentCount'',v_pending,''pendingOrderCount'',v_pending_orders);';
 v_new := v_old || '
 select * into v_reconciliation from public.pos_cash_reconciliation_snapshots
 where shift_id=p_shift_id for update;
 if not found then raise exception ''pos_cash_reconciliation_required''; end if;
 if v_reconciliation.tenant_id<>p_tenant_id or v_reconciliation.branch_id<>p_branch_id
  or v_reconciliation.expected_cash_idr<>v_expected
  or v_reconciliation.counted_cash_idr<>p_counted_cash_idr
  or v_reconciliation.variance_idr<>v_variance
  or v_reconciliation.ledger_snapshot is distinct from v_ledger then
  raise exception ''pos_cash_reconciliation_stale'';
 end if;';
 if position(v_old in v_def)=0 then raise exception 'pos_close_rpc_ledger_anchor_missing'; end if;
 v_def := replace(v_def,v_old,v_new);
 execute v_def;
end $$;
