begin;

select plan(6);

select ok(
  to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)') is not null,
  'Finance-approved historical cash backfill RPC exists'
);

select ok(
  has_function_privilege(
    'service_role',
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'),
    'EXECUTE'
  ),
  'Only the trusted service role can execute the Finance-approved backfill RPC'
);

select ok(
  not has_function_privilege(
    'anon',
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'),
    'EXECUTE'
  ),
  'Anonymous clients cannot execute the Finance-approved backfill RPC'
);

select ok(
  not has_function_privilege(
    'authenticated',
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'),
    'EXECUTE'
  ),
  'Authenticated clients cannot execute the Finance-approved backfill RPC directly'
);

select ok(
  not has_function_privilege(
    'service_role',
    to_regprocedure('public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)'),
    'EXECUTE'
  ),
  'The legacy backfill RPC cannot bypass the Finance approval gate'
);

select ok(
  (select p.prosecdef
   from pg_proc p
   where p.oid=to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')),
  'The approved RPC runs with its reviewed SECURITY DEFINER boundary'
);

select * from finish();
rollback;
