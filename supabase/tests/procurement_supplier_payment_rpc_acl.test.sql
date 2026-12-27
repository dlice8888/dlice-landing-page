BEGIN;
SELECT plan(3);

SELECT ok(
  to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)') IS NOT NULL,
  'legacy hash-only supplier payment reconciliation RPC remains present for audit/history'
);
SELECT ok(
  NOT has_function_privilege('service_role',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE'),
  'legacy hash-only supplier reconciliation RPC is disabled for service_role'
);
SELECT ok(
  NOT has_function_privilege('anon',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated',
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE'),
  'legacy hash-only supplier reconciliation RPC remains unavailable to client roles'
);

SELECT * FROM finish();
ROLLBACK;
