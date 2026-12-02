begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

select ok(
 exists(select 1 from pg_indexes where schemaname='public' and tablename='pos_cash_reconciliation_snapshots'
  and indexname='pos_cash_reconciliation_snapshots_shift_id_key' and indexdef ilike 'create unique index%'),
 'enforces one reconciliation snapshot per shift with a unique index'
);

select has_trigger(
 'public','pos_cash_reconciliation_snapshots','pos_cash_reconciliation_snapshot_immutable',
 'installs immutable snapshot trigger'
);

select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_idempotency_conflict%',
 'rejects a repeated shift reconciliation when the payload differs'
);

select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_existing.ledger_snapshot=v_ledger%',
 'requires identical ledger payload for an idempotent replay'
);

select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_required%',
 'rejects shift close when no cash reconciliation snapshot exists'
);

select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_stale%',
 'rejects shift close when the reconciliation snapshot is stale or mismatched'
);

select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_reconciliation.tenant_id<>p_tenant_id%',
 'checks reconciliation tenant scope before closing'
);

select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_reconciliation.branch_id<>p_branch_id%',
 'checks reconciliation branch scope before closing'
);

select ok(
 not has_function_privilege('anon','public.reject_pos_cash_reconciliation_snapshot_mutation()','execute')
 and not has_function_privilege('authenticated','public.reject_pos_cash_reconciliation_snapshot_mutation()','execute'),
 'does not expose trigger function execution to anon or authenticated'
);

select ok(
 (select prosecdef=false from pg_proc where oid='public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure)
 and (select prosecdef=false from pg_proc where oid='public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 'preserves SECURITY INVOKER on both atomic POS RPCs'
);

select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%where shift_id=p_shift_id for update%',
 'serializes concurrent reconciliation attempts on the shift row'
);

select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%from public.pos_shifts where id=p_shift_id for update%',
 'serializes concurrent close attempts on the shift row'
);

select * from finish();
rollback;
