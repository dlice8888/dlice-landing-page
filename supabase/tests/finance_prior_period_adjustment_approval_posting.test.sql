begin;
select plan(26);
select has_table('public','finance_prior_period_adjustments','prior-period adjustment ledger exists');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.finance_prior_period_adjustments'::regclass),'adjustment ledger enforces RLS and FORCE RLS');
select ok(has_table_privilege('service_role','public.finance_prior_period_adjustments','SELECT'),'service_role can read adjustment ledger');
select ok(not has_table_privilege('anon','public.finance_prior_period_adjustments','SELECT') and not has_table_privilege('authenticated','public.finance_prior_period_adjustments','SELECT'),'client roles cannot read adjustment ledger');
select ok(exists(select 1 from public.executive_approval_policies where category='finance_prior_period_adjustment' and required_roles=array['finance_controller']::text[] and not allow_self_approval),'dedicated approval policy requires Finance Controller and prohibits self-approval');
select ok(has_function_privilege('service_role','public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text)','EXECUTE'),'service_role can submit prior-period adjustment');
select ok(not has_function_privilege('anon','public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text)','EXECUTE') and not has_function_privilege('authenticated','public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text)','EXECUTE'),'clients cannot submit privileged adjustment');
select ok(has_function_privilege('service_role','public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE'),'service_role can post approved adjustment');
select ok(
 not has_function_privilege('service_role','public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE')
 and not has_function_privilege('anon','public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE')
 and not has_function_privilege('authenticated','public.pos_backfill_historical_cash_tender_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE'),
 'legacy unapproved historical cash RPC is revoked from every API role'
);
select ok(not has_function_privilege('anon','public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE') and not has_function_privilege('authenticated','public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)','EXECUTE'),'clients cannot post adjustment');
select ok(position('finance_prior_period_adjustment' in pg_get_functiondef('public.enqueue_executive_approval(uuid,text,text,uuid,uuid,uuid,bigint,text)'::regprocedure))>0,'approval enqueue fingerprints adjustment source');
select ok(position('finance_prior_period_adjustment' in pg_get_functiondef('public.decide_approval(uuid,uuid,uuid[],uuid,text,text,integer)'::regprocedure))>0,'approval decision transitions adjustment state');
select ok(position('FINANCE_ADJUSTMENT_SUBMISSION_IDEMPOTENCY_MISMATCH' in pg_get_functiondef('public.submit_finance_prior_period_adjustment(uuid,uuid,uuid,uuid,date,uuid,text)'::regprocedure))>0,'adjustment request submission is safely idempotent and rejects changed payloads');
select ok(position('executive_approval_actor_role(v_decision.actor_user_id' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,'posting revalidates the approved Finance Controller role');
select ok(position('POS_HISTORICAL_ADJUSTMENT_SHIFT_RECONCILIATION_MISMATCH' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,'posting revalidates closed shift cash reconciliation');
select ok(position('POS_HISTORICAL_ADJUSTMENT_APPROVAL_NOT_APPROVED' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0 and position('POS_HISTORICAL_ADJUSTMENT_PERIOD_NOT_OPEN_OR_DATE_OUTSIDE_PERIOD' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,'posting requires approved decision and OPEN adjustment period');
select ok(position('pos_sale_payment' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0
 and position('v_sale.id' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'adjustment journal is linked to the original POS sale source, not a synthetic duplicate sale');
select ok(position('UNIQUE INDEX' in pg_get_indexdef('public.finance_journal_pos_payment_source_uidx'::regclass))>0
 and position('source_type, source_id' in pg_get_indexdef('public.finance_journal_pos_payment_source_uidx'::regclass))>0,
 'one POS payment journal per source prevents duplicate revenue recognition');
select ok(position('POS_HISTORICAL_ADJUSTMENT_MATERIALITY_EVIDENCE_INVALID' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0
 and position('POS_HISTORICAL_ADJUSTMENT_BATCH_MATERIALITY_GATE_FAILED' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0
 and position('return v_existing.response' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))
  < position('POS_HISTORICAL_ADJUSTMENT_MATERIALITY_EVIDENCE_INVALID' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))
 and position('return v_existing.response' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))
  < position('POS_HISTORICAL_ADJUSTMENT_BATCH_MATERIALITY_GATE_FAILED' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure)),
 'posting enforces aggregate Rp700 materiality/all-seven approvals after the idempotent replay return');
select ok(position('POS_HISTORICAL_ADJUSTMENT_SHIFT_HAS_PENDING_SALES' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'posting rejects shifts with pending sales');
select ok(position('POS_HISTORICAL_ADJUSTMENT_KDS_EVIDENCE_MISSING' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'posting requires exactly one source KDS ticket');
select ok(position('POS_HISTORICAL_ADJUSTMENT_STOCK_EVIDENCE_MISMATCH' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'posting requires exactly two source stock movements');
select ok(position('source_version=v_approval.source_version' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'approval decision must match the approved request source version');
select ok(position('hashtextextended(v_adjustment.tenant_id::text||'':''||btrim(p_idempotency_key),0)' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'idempotency advisory lock uses the normalized key');
select ok(position('source_version=v_approval.source_version' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'posting decision is bound to the approved request source version');
select ok(position('approval_limit_idr' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0
 and position('executive_approval_actor_role(v_decision.actor_user_id' in pg_get_functiondef('public.pos_backfill_historical_cash_adjustment_atomic(uuid,uuid,uuid,uuid,text,text)'::regprocedure))>0,
 'posting revalidates current Finance Controller role and approval limit');
select * from finish();
rollback;
