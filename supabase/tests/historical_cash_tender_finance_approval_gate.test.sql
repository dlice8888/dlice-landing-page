begin;

select plan(20);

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

select ok(
  position('executive.approval.requested' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0,
  'new historical cash Finance approval requests emit an audit event'
);


select ok(
  position('v_policy.required_roles:=array[''finance_controller'']::text[]' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0,
  'historical cash requests override broad Finance policy to require Finance Controller only'
);


select ok(
  position('HISTORICAL_CASH_FINANCE_CONTROLLER_NOT_ASSIGNED' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0
  AND position('approval_limit_idr' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0,
  'approval request creation fails closed without an active assigned Finance Controller and sufficient approval limit'
);


select ok(
  position('and p_entity_type<>''historical_cash_tender_backfill''' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0,
  'rejected or expired historical cash requests cannot be silently re-opened by retry'
);


select ok(
  position('ba.starts_on<=current_date' in pg_get_functiondef(
    'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'::regprocedure
  )) > 0
  AND position('ba.ends_on>=current_date' in pg_get_functiondef(
    'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'::regprocedure
  )) > 0,
  'Finance Controller assignment must remain active on the actual posting date'
);

select ok(
  position('p_entity_type=''historical_cash_tender_backfill''' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0
  AND position('HISTORICAL_CASH_APPROVAL_POLICY_INVALID' in pg_get_functiondef(
    'public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure
  )) > 0,
  'historical cash approval requests are created only from eligible cash source sales and Finance policy'
);

select ok(
  position('a.entity_type=''historical_cash_tender_backfill''' in pg_get_functiondef(
    'public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer)'::regprocedure
  )) > 0
  AND position('APPROVAL_AMOUNT_LIMIT' in pg_get_functiondef(
    'public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer)'::regprocedure
  )) > 0,
  'Finance Controller decisions use the existing role, branch, and approval-limit controls'
);

select ok(
  position('v_updated:=1' in pg_get_functiondef(
    'public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer)'::regprocedure
  )) > 0
  AND position('HISTORICAL_CASH_APPROVAL_POLICY_INVALID' in pg_get_functiondef(
    'public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer)'::regprocedure
  )) > 0,
  'historical cash approval records an immutable decision without changing the source sale'
);

select ok(
  position('ar.source_version::numeric=hashtextextended(to_jsonb(v_sale)::text,0)::numeric+1' in pg_get_functiondef(
    'public.pos_backfill_historical_cash_tender_approved_atomic(uuid,uuid,uuid,uuid,text,text,text,uuid,uuid,date)'::regprocedure
  )) > 0,
  'posting rejects a historical sale changed after Finance approval'
);

select * from finish();
rollback;
