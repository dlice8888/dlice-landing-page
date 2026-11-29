begin;
select plan(65);

select ok(to_regprocedure('public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[])') is not null,'Order RPC exists: list_unified_order_queue');
select ok(to_regprocedure('public.generate_business_order_number(uuid,uuid,uuid,uuid,text)') is not null,'Order RPC exists: generate_business_order_number');
select ok(to_regprocedure('public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)') is not null,'Order RPC exists: append_order_timeline_event');
select ok(to_regprocedure('public.list_order_timeline(uuid,uuid,uuid,uuid)') is not null,'Order RPC exists: list_order_timeline');
select ok(to_regprocedure('public.get_customer_order_history_by_token(text)') is not null,'Order RPC exists: get_customer_order_history_by_token');
select ok(to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)') is not null,'Order RPC exists: cancel_order_with_compensations');
select ok(to_regprocedure('public.claim_order_notification_outbox(text,integer)') is not null,'Order RPC exists: claim_order_notification_outbox');
select ok(to_regprocedure('public.complete_order_notification_attempt(uuid,text,text,text,text)') is not null,'Order RPC exists: complete_order_notification_attempt');
select ok(to_regprocedure('public.record_order_notification_failure(uuid,text,text,boolean)') is not null,'Order RPC exists: record_order_notification_failure');
select ok(to_regprocedure('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)') is not null,'Order RPC exists: quote_order_availability');
select ok(to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)') is not null,'Order RPC exists: reserve_order_branch');
select ok(to_regprocedure('public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text)') is not null,'Order RPC exists: release_order_branch_capacity');

select ok(has_function_privilege('service_role',to_regprocedure('public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[])'),'EXECUTE'),'service_role can execute list_unified_order_queue');
select ok(has_function_privilege('service_role',to_regprocedure('public.generate_business_order_number(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'service_role can execute generate_business_order_number');
select ok(has_function_privilege('service_role',to_regprocedure('public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'),'EXECUTE'),'service_role can execute append_order_timeline_event');
select ok(has_function_privilege('service_role',to_regprocedure('public.list_order_timeline(uuid,uuid,uuid,uuid)'),'EXECUTE'),'service_role can execute list_order_timeline');
select ok(has_function_privilege('service_role',to_regprocedure('public.get_customer_order_history_by_token(text)'),'EXECUTE'),'service_role can execute get_customer_order_history_by_token');
select ok(has_function_privilege('service_role',to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'),'EXECUTE'),'service_role can execute cancel_order_with_compensations');
select ok(has_function_privilege('service_role',to_regprocedure('public.claim_order_notification_outbox(text,integer)'),'EXECUTE'),'service_role can execute claim_order_notification_outbox');
select ok(has_function_privilege('service_role',to_regprocedure('public.complete_order_notification_attempt(uuid,text,text,text,text)'),'EXECUTE'),'service_role can execute complete_order_notification_attempt');
select ok(has_function_privilege('service_role',to_regprocedure('public.record_order_notification_failure(uuid,text,text,boolean)'),'EXECUTE'),'service_role can execute record_order_notification_failure');
select ok(has_function_privilege('service_role',to_regprocedure('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'),'EXECUTE'),'service_role can execute quote_order_availability');
select ok(has_function_privilege('service_role',to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'),'EXECUTE'),'service_role can execute reserve_order_branch');
select ok(has_function_privilege('service_role',to_regprocedure('public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'service_role can execute release_order_branch_capacity');

select ok(not has_function_privilege('anon',to_regprocedure('public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[])'),'EXECUTE'),'anon cannot execute list_unified_order_queue');
select ok(not has_function_privilege('anon',to_regprocedure('public.generate_business_order_number(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'anon cannot execute generate_business_order_number');
select ok(not has_function_privilege('anon',to_regprocedure('public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'),'EXECUTE'),'anon cannot execute append_order_timeline_event');
select ok(not has_function_privilege('anon',to_regprocedure('public.list_order_timeline(uuid,uuid,uuid,uuid)'),'EXECUTE'),'anon cannot execute list_order_timeline');
select ok(not has_function_privilege('anon',to_regprocedure('public.get_customer_order_history_by_token(text)'),'EXECUTE'),'anon cannot execute get_customer_order_history_by_token');
select ok(not has_function_privilege('anon',to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'),'EXECUTE'),'anon cannot execute cancel_order_with_compensations');
select ok(not has_function_privilege('anon',to_regprocedure('public.claim_order_notification_outbox(text,integer)'),'EXECUTE'),'anon cannot execute claim_order_notification_outbox');
select ok(not has_function_privilege('anon',to_regprocedure('public.complete_order_notification_attempt(uuid,text,text,text,text)'),'EXECUTE'),'anon cannot execute complete_order_notification_attempt');
select ok(not has_function_privilege('anon',to_regprocedure('public.record_order_notification_failure(uuid,text,text,boolean)'),'EXECUTE'),'anon cannot execute record_order_notification_failure');
select ok(not has_function_privilege('anon',to_regprocedure('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'),'EXECUTE'),'anon cannot execute quote_order_availability');
select ok(not has_function_privilege('anon',to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'),'EXECUTE'),'anon cannot execute reserve_order_branch');
select ok(not has_function_privilege('anon',to_regprocedure('public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'anon cannot execute release_order_branch_capacity');

select ok(not has_function_privilege('authenticated',to_regprocedure('public.list_unified_order_queue(uuid,uuid,uuid[],text[],timestamptz,integer,text[])'),'EXECUTE'),'authenticated cannot execute list_unified_order_queue');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.generate_business_order_number(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'authenticated cannot execute generate_business_order_number');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'),'EXECUTE'),'authenticated cannot execute append_order_timeline_event');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.list_order_timeline(uuid,uuid,uuid,uuid)'),'EXECUTE'),'authenticated cannot execute list_order_timeline');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.get_customer_order_history_by_token(text)'),'EXECUTE'),'authenticated cannot execute get_customer_order_history_by_token');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'),'EXECUTE'),'authenticated cannot execute cancel_order_with_compensations');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.claim_order_notification_outbox(text,integer)'),'EXECUTE'),'authenticated cannot execute claim_order_notification_outbox');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.complete_order_notification_attempt(uuid,text,text,text,text)'),'EXECUTE'),'authenticated cannot execute complete_order_notification_attempt');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.record_order_notification_failure(uuid,text,text,boolean)'),'EXECUTE'),'authenticated cannot execute record_order_notification_failure');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'),'EXECUTE'),'authenticated cannot execute quote_order_availability');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'),'EXECUTE'),'authenticated cannot execute reserve_order_branch');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text)'),'EXECUTE'),'authenticated cannot execute release_order_branch_capacity');

select ok(to_regprocedure('public.pos_actor_can_access_branch(uuid,uuid,uuid)') is not null,'POS branch authorization dependency exists');
select ok(has_function_privilege('service_role',to_regprocedure('public.pos_actor_can_access_branch(uuid,uuid,uuid)'),'EXECUTE'),'service_role can execute POS branch authorization dependency');
select ok(not has_function_privilege('anon',to_regprocedure('public.pos_actor_can_access_branch(uuid,uuid,uuid)'),'EXECUTE'),'anon cannot execute POS branch authorization dependency');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.pos_actor_can_access_branch(uuid,uuid,uuid)'),'EXECUTE'),'authenticated cannot execute POS branch authorization dependency');

select ok(exists(select 1 from information_schema.columns where table_schema='public' and table_name='branches' and column_name='business_day_cutoff'),'branch business-day cutoff dependency exists');
select ok(to_regclass('public.order_business_number_sequences') is not null,'business order number sequence table exists');
select ok(exists(select 1 from pg_constraint where conrelid='public.order_timeline_events'::regclass and contype='u' and pg_get_constraintdef(oid) ilike '%(tenant_id, order_id, idempotency_key)%'),'timeline has tenant/order-scoped idempotency uniqueness');
select ok(exists(select 1 from pg_indexes where schemaname='public' and tablename='orders' and indexname='orders_business_order_number_key' and indexdef ilike '%(branch_id, business_order_number)%'),'business order number uniqueness is branch scoped');
select ok((select count(*)=12 and bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=any(array['order_branch_routing_decisions','order_timeline_events','order_cancellation_requests','order_refund_requests','order_notification_preferences','order_notification_outbox','order_notification_attempts','order_business_number_sequences','branch_operating_hours','branch_operating_exceptions','branch_service_areas','branch_capacity_slots'])),'all 11 Order Management relations have RLS enabled');


select ok(exists(select 1 from information_schema.columns where table_schema='public' and table_name='order_branch_routing_decisions' and column_name='capacity_released_at'),'routing decision has once-only capacity release marker');
select ok(position('mapping_status' in pg_get_functiondef('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'::regprocedure))>0
 and position('branch_product_availability' in pg_get_functiondef('public.quote_order_availability(uuid,uuid,uuid,date,time,jsonb)'::regprocedure))>0,'availability quote enforces tenant catalog and branch availability');
select ok(position('mapping_status' in pg_get_functiondef('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure))>0
 and position('branch_product_availability' in pg_get_functiondef('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure))>0
 and position('capacity_released_at' in pg_get_functiondef('public.release_order_branch_capacity(uuid,uuid,uuid,uuid,text)'::regprocedure))>0,'routing reservation enforces tenant catalog and release is idempotent');


select ok(to_regclass('public.order_refund_requests') is not null,'paid cancellation refund request ledger exists');
select ok(position('source_payment_snapshot' in pg_get_functiondef('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'::regprocedure))>0
 and position('release_order_branch_capacity' in pg_get_functiondef('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'::regprocedure))>0,'cancellation persists paid source snapshot and releases route capacity');


select ok(position('pos_transition_order_state_atomic' in pg_get_functiondef('public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'::regprocedure))>0,'timeline delegates state changes to canonical atomic state machine');


select ok(position('business_day_cutoff' in pg_get_functiondef('public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure))>0,'online checkout reads the branch-local business-day cutoff');


select ok(position('pos_transition_order_state_atomic' in pg_get_functiondef('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'::regprocedure))>0
 and position('p_expected_version' in pg_get_functiondef('public.cancel_order_with_compensations(uuid,uuid,uuid,text,text,text,text,integer,uuid)'::regprocedure))>0,
 'compensated cancellation advances canonical state through optimistic-locked transition RPC');

select * from finish();
rollback;
