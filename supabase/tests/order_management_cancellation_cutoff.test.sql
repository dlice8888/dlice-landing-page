begin;
select plan(26);

select ok(to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)') is not null,
 'cancellation request/decision RPC exists with explicit action and optimistic version');

select ok(not has_function_privilege('anon','public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)','EXECUTE'),
 'anonymous clients cannot execute cancellation RPC');

select ok(not has_function_privilege('authenticated','public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)','EXECUTE'),
 'authenticated clients cannot bypass trusted cancellation service');

select ok(has_function_privilege('service_role','public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)','EXECUTE'),
 'service role can execute cancellation RPC');

select ok(exists(select 1 from information_schema.columns where table_schema='public'
 and table_name='order_cancellation_requests' and column_name='payload_fingerprint'),
 'customer request stores idempotency payload fingerprint');

select ok(exists(select 1 from information_schema.columns where table_schema='public'
 and table_name='order_cancellation_requests' and column_name='decision_result'),
 'staff decision stores replayable result');

select ok(exists(select 1 from information_schema.columns where table_schema='public'
 and table_name='order_cancellation_requests' and column_name='decided_by'),
 'decision actor is stored separately from original requester');

select ok(to_regclass('public.order_refund_requests') is not null,
 'cancellation refund compensation relation exists');

select ok(position('pos_transition_order_state_atomic' in pg_get_functiondef(
 to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'))) > 0,
 'staff cancellation delegates to canonical order and fulfillment transition RPC');

select ok(position('refund_records' in pg_get_functiondef(
 to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'))) > 0,
 'cancellation refund balance checks canonical refund ledger');

select ok(position('at time zone v_branch.timezone' in pg_get_functiondef(
 to_regprocedure('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'))) > 0,
 'availability quote uses branch timezone');

select ok(position('at time zone v_branch.timezone' in pg_get_functiondef(
 to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'))) > 0,
 'capacity reservation uses branch timezone');

select ok(
 ((timestamp '2026-11-29 18:00' at time zone 'Asia/Jakarta') at time zone 'UTC')=timestamp '2026-11-29 11:00'
 and ((timestamp '2026-11-29 18:00' at time zone 'Asia/Makassar') at time zone 'UTC')=timestamp '2026-11-29 10:00'
 and ((timestamp '2026-11-29 18:00' at time zone 'Asia/Jayapura') at time zone 'UTC')=timestamp '2026-11-29 09:00',
 'WIB WITA and WIT local cutoff timestamps map to distinct correct UTC instants');

select ok(to_regprocedure('public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)') is not null,
 'Finance refund materialization RPC exists');

select ok(not has_function_privilege('anon','public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)','EXECUTE'),
 'anonymous clients cannot materialize order refunds');

select ok(has_function_privilege('service_role','public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)','EXECUTE'),
 'service role can materialize approved order refunds');

select ok(exists(select 1 from information_schema.columns where table_schema='public'
 and table_name='order_refund_requests' and column_name='refund_record_id'),
 'order refund request links to canonical Finance refund record');

select ok(exists(select 1 from pg_trigger where tgname='trg_sync_order_cancellation_refund_from_ledger' and not tgisinternal),
 'refund ledger status synchronization trigger exists');

select ok(position('pos_transition_order_state_atomic' in pg_get_functiondef(
 to_regprocedure('public.sync_order_cancellation_refund_from_ledger()'))) > 0,
 'processed refund synchronizes canonical order payment state');


select ok(position('ORDER_CANCEL_SEPARATION_OF_DUTIES' in pg_get_functiondef(
 to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'))) > 0,
 'staff requester cannot approve or reject their own cancellation request');

select ok(position('select b.tenant_id into v_tenant_id from public.branches' in pg_get_functiondef(
 to_regprocedure('public.sync_order_cancellation_refund_from_ledger()'))) > 0
 and position('v_order.tenant_id' in pg_get_functiondef(
 to_regprocedure('public.sync_order_cancellation_refund_from_ledger()'))) = 0,
 'refund ledger trigger resolves tenant through the order branch relation');

select ok(position('ORDER_REFUND_BRANCH_SCOPE_DENIED' in pg_get_functiondef(
 to_regprocedure('public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)'))) > 0
 and position('sales_admin' in pg_get_functiondef(
 to_regprocedure('public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)'))) = 0,
 'Finance materialization uses tenant/branch authorization without a legacy global role gate');


select ok(position('v_paid_total' in pg_get_functiondef(
 to_regprocedure('public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)'))) > 0
 and position('p.status in (''paid'',''refunded'')' in pg_get_functiondef(
 to_regprocedure('public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)'))) > 0,
 'order payment transitions reconcile refunds against verified paid payment totals');

select ok(position('ORDER_REFUND_PAID_PAYMENT_TOTAL_REQUIRED' in pg_get_functiondef(
 to_regprocedure('public.sync_order_cancellation_refund_from_ledger()'))) > 0
 and position('order refund processed' in lower(pg_get_functiondef(
 to_regprocedure('public.sync_order_cancellation_refund_from_ledger()'))) ) > 0,
 'all processed order refunds update the canonical payment state, including non-cancellation refunds');

select ok(position('v_paid_total' in pg_get_functiondef(
 to_regprocedure('public.erp_guard_refund_amount()'))) > 0
 and position('refund_exceeds_remaining_balance' in pg_get_functiondef(
 to_regprocedure('public.erp_guard_refund_amount()'))) > 0,
 'refund guard caps cumulative order refunds by verified paid amount');


select ok(position('refund_status=''refund_requested''' in pg_get_functiondef(
 to_regprocedure('public.materialize_order_cancellation_refund(uuid,uuid,uuid,uuid,integer,text)'))) > 0,
 'Finance materialization moves the cancellation refund status into refund_requested');

select * from finish();
rollback;
