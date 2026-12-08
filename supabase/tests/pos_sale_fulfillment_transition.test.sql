begin;
select plan(22);
select ok(to_regprocedure('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)') is not null,
 'POS fulfillment transition RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure),
 'POS fulfillment transition uses SECURITY INVOKER');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%pos_fulfillment_service_role_required%',
 'only service-role execution context is accepted');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%pos_actor_can_access_branch%',
 'actor must have active tenant and branch access');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%payload_fingerprint%',
 'transition payload is fingerprinted for idempotency');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%pos_fulfillment_idempotency_collision%',
 'same idempotency key with changed payload is rejected');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%pos_fulfillment_version_conflict%',
 'stale expected version is rejected');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''accepted'' then v_row.fulfillment_status=''queued''%',
 'queued must transition to accepted');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''preparing'' then v_row.fulfillment_status=''accepted''%',
 'accepted must transition to preparing');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''ready'' then v_row.fulfillment_status=''preparing''%',
 'preparing must transition to ready');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%v_row.order_type=''delivery''%',
 'dispatch is restricted to delivery orders');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%v_row.fulfillment_status=''dispatched'' and v_row.order_type=''delivery''%',
 'delivery fulfillment completes only after dispatch');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%v_row.fulfillment_status=''ready'' and v_row.order_type<>''delivery''%',
 'non-delivery fulfillment can complete from ready');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''accepted'' then ''confirmed''%',
 'accepted fulfillment advances the independent order status');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''ready'' then case when v_row.order_type=''delivery'' then ''waiting_for_courier'' else ''ready_for_pickup'' end%',
 'ready fulfillment maps order status by order type');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''dispatched'' then ''in_delivery''%',
 'dispatch advances order status to in_delivery');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%when ''fulfilled'' then ''completed''%',
 'fulfilled advances order status to completed');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%insert into public.pos_sale_fulfillment_events%',
 'order and fulfillment transition events are appended');
select ok(lower(pg_get_functiondef('public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)'::regprocedure)) like '%insert into public.admin_audit_logs%',
 'every fulfillment transition writes an audit event');
select ok(not has_function_privilege('anon','public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)','EXECUTE')
 and not has_function_privilege('authenticated','public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)','EXECUTE'),
 'client roles cannot execute the privileged transition RPC');
select ok(has_function_privilege('service_role','public.pos_transition_sale_fulfillment_atomic(uuid,uuid,uuid,uuid,integer,text,text,text)','EXECUTE'),
 'service role can execute the transition RPC');
select ok((select relrowsecurity from pg_class where oid='public.pos_sale_fulfillment_transition_requests'::regclass),
 'transition idempotency table has RLS enabled');
select * from finish();
rollback;
