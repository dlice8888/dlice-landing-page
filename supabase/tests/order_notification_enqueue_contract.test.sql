BEGIN;
SELECT plan(6);

SELECT ok(
  position('order_notification_outbox' in pg_get_functiondef(
    'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'::regprocedure
  )) > 0,
  'timeline transitions enqueue a durable customer notification'
);

SELECT ok(
  position('p_status_type in (''payment'',''operational'',''fulfillment'')' in pg_get_functiondef(
    'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'::regprocedure
  )) > 0,
  'only customer-visible status domains enqueue notifications'
);

SELECT ok(
  position('order-status:' in pg_get_functiondef(
    'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'::regprocedure
  )) > 0
  AND position('on conflict(tenant_id,idempotency_key) do nothing' in pg_get_functiondef(
    'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)'::regprocedure
  )) > 0,
  'notification enqueue is idempotent by immutable timeline event identity'
);

SELECT ok(
  position('skip locked' in lower(pg_get_functiondef(
    'public.claim_order_notification_outbox(text,integer)'::regprocedure
  ))) > 0
  AND position('lease_expires_at' in pg_get_functiondef(
    'public.claim_order_notification_outbox(text,integer)'::regprocedure
  )) > 0,
  'worker claims are concurrency-safe and lease bounded'
);

SELECT ok(
  position('if not coalesce(v_consent,false)' in pg_get_functiondef(
    'public.claim_order_notification_outbox(text,integer)'::regprocedure
  )) > 0
  AND position('status=''suppressed''' in pg_get_functiondef(
    'public.claim_order_notification_outbox(text,integer)'::regprocedure
  )) > 0,
  'notifications without recorded consent are suppressed'
);

SELECT ok(
  has_function_privilege('service_role', 'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.append_order_timeline_event(uuid,uuid,uuid,text,text,uuid,text,text,text,text,integer,text,text,text)', 'EXECUTE'),
  'timeline and outbox write path remains service-role-only'
);

SELECT * FROM finish();
ROLLBACK;
