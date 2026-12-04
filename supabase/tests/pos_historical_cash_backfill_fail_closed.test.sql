begin;
select plan(5);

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
  and not has_function_privilege('authenticated', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE'),
  'historical Cash backfill remains unavailable to client API roles'
);

select ok(
  has_function_privilege('service_role', 'public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)', 'EXECUTE'),
  'historical Cash backfill remains callable by service_role only'
);

select * from finish();
rollback;
