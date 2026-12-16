begin;
select plan(6);

select ok(
  position(
    'v_period_count = 0 or v_period_id is null' in
    pg_get_functiondef('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)
  ) > 0,
  'historical Cash backfill explicitly rejects a missing fiscal period'
);

select ok(
  position(
    'POS_HISTORICAL_FISCAL_PERIOD_MISSING' in
    pg_get_functiondef('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)
  ) > 0,
  'missing fiscal period returns a stable fail-closed error code'
);

select ok(
  position(
    'POS_HISTORICAL_FISCAL_PERIOD_AMBIGUOUS' in
    pg_get_functiondef('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)
  ) > 0,
  'ambiguous fiscal periods remain rejected'
);

select ok(
  not has_function_privilege('anon', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE'),
  'legacy historical Cash backfill is disabled for every API role'
);

select ok(
  to_regprocedure('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)') is not null,
  'approval-bound historical Cash adjustment RPC exists'
);

select ok(
  has_function_privilege('service_role', 'public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE'),
  'approval-bound historical Cash adjustment RPC is service-role only'
);

select * from finish();
rollback;

-- CI provenance: this forward-only Finance contract test is part of the exact-head replay gate.

-- Exact-head CI anchor after final crosswalk and manifest corrections.
