begin;

select plan(11);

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

select ok(
  position('d.source_version=v_approval.source_version' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0,
  'approval decision must match the current approval request source version'
);

select ok(
  position('POS_HISTORICAL_SHIFT_HAS_PENDING_SALES' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0,
  'historical shift must not contain pending sales'
);

select ok(
  position('public.kitchen_tickets' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0
  AND position('POS_HISTORICAL_SALE_KDS_EVIDENCE_MISSING' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0,
  'historical sale must have exactly one KDS ticket'
);

select ok(
  position('public.stock_movements' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0
  AND position('POS_HISTORICAL_SALE_STOCK_EVIDENCE_MISMATCH' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) > 0,
  'historical sale must have exactly two source stock movements'
);

select ok(
  position('from public.pos_tender_idempotency_requests' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )) < position('POS_FINANCE_BACKFILL_REQUIRES_ONE_OPEN_PERIOD' in pg_get_functiondef(
    to_regprocedure('public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)')
  )),
  'idempotent replay is resolved before mutable Finance period validation'
);

select * from finish();
rollback;
