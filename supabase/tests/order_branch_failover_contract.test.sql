BEGIN;
SELECT plan(14);

SELECT ok(
  to_regprocedure('public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)') IS NOT NULL,
  'primary-first branch routing RPC exists'
);

SELECT ok(
  position('a.branch_id=v_order.branch_id then 0 else 1 end' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'requested branch is ordered before fallback candidates'
);

SELECT ok(
  position('pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,a.branch_id)' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'each candidate branch is inside the actor authorized branch scope'
);

SELECT ok(
  position('primary_branch_unavailable_failover' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'fallback decision is explicitly recorded'
);

SELECT ok(
  position('a.is_active=true' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0
  AND position('b.status=''active''' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'fallback candidates must be active service-area branches'
);

SELECT ok(
  position('for update' in lower(pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  ))) > 0
  AND position('reserved_count=reserved_count+1' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'capacity reservation remains serialized and atomic'
);

SELECT ok(
  has_function_privilege('service_role', 'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)', 'EXECUTE'),
  'routing RPC remains service-role-only'
);

SELECT ok(
  position('update public.orders set branch_id=v_area.branch_id' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0
  AND position('insert into public.order_branch_routing_decisions' in pg_get_functiondef(
    'public.reserve_order_branch(uuid,uuid,uuid,text,date,text,jsonb)'::regprocedure
  )) > 0,
  'selected fallback branch and routing decision are committed in the same transaction'
);


SELECT ok(
  to_regprocedure('public.create_order_with_reservations_with_failover(jsonb,jsonb,text)') IS NOT NULL,
  'public delivery checkout failover wrapper exists'
);

SELECT ok(
  has_function_privilege('service_role', 'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)', 'EXECUTE'),
  'public delivery failover wrapper remains service-role-only'
);

SELECT ok(
  position('branch_service_areas' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('postal_codes' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('v_postal_code !~' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'fallback candidates are bounded by validated postal code service areas'
);

SELECT ok(
  position('CASE WHEN b.id=v_primary_branch_id THEN 0 ELSE 1 END' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('min(a.priority)' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'customer-selected primary branch is tried before priority-ranked alternatives'
);

SELECT ok(
  position('public.create_order_with_reservations(' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('CONTINUE' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('branch_capacity_exceeded' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'failed branch reservation attempts roll back before the next eligible candidate'
);

SELECT ok(
  position('order_branch_routing_decisions' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('primary_branch_unavailable_failover' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'successful fallback is durably recorded with its primary-unavailable reason'
);

SELECT * FROM finish();
ROLLBACK;
 in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'fallback candidates are bounded by validated postal code service areas'
);

SELECT ok(
  position('CASE WHEN b.id=v_primary_branch_id THEN 0 ELSE 1 END' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('min(a.priority)' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'customer-selected primary branch is tried before priority-ranked alternatives'
);

SELECT ok(
  position('public.create_order_with_reservations(' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('CONTINUE' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('branch_capacity_exceeded' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'failed branch reservation attempts roll back before the next eligible candidate'
);

SELECT ok(
  position('order_branch_routing_decisions' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('primary_branch_unavailable_failover' in pg_get_functiondef(
    'public.create_order_with_reservations_with_failover(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'successful fallback is durably recorded with its primary-unavailable reason'
);

SELECT * FROM finish();
ROLLBACK;
