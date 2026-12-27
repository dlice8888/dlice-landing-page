BEGIN;
SELECT plan(3);

SELECT ok(
  to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)') IS NOT NULL,
  'supplier payment reconciliation RPC exists'
);
SELECT ok(
  has_function_privilege('service_role',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE'),
  'only the server service role receives the supplier reconciliation execute grant'
);
SELECT ok(
  NOT has_function_privilege('anon',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE'),
  'supplier reconciliation RPC remains unavailable to client roles'
);

SELECT * FROM finish();
ROLLBACK;
