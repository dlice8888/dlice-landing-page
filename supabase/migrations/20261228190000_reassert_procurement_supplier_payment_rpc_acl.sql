BEGIN;

DO $$
BEGIN
  IF to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'PROCUREMENT_RECONCILIATION_RPC_MISSING';
  END IF;
END;
$$;

-- Reassert the intended server-only API contract after all procurement and
-- security migrations: service_role may invoke; client roles and PUBLIC may not.
REVOKE ALL ON FUNCTION public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
  TO service_role;

DO $$
BEGIN
  IF NOT has_function_privilege('service_role',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'PROCUREMENT_RECONCILIATION_RPC_ACL_INVALID';
  END IF;
END;
$$;

COMMIT;
