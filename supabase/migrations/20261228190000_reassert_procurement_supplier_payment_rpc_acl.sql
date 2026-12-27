BEGIN;

DO $$
BEGIN
  IF to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'PROCUREMENT_RECONCILIATION_RPC_MISSING';
  END IF;
END;
$$;

-- Reassert the intended server-only API contract after all procurement and
-- security migrations: the legacy hash-only RPC is disabled for every API role; only the verified-evidence RPC may be invoked.
REVOKE ALL ON FUNCTION public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
  FROM PUBLIC, anon, authenticated, service_role;

DO $$
BEGIN
  IF has_function_privilege('service_role',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated',
      'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'PROCUREMENT_LEGACY_HASH_ONLY_RPC_MUST_REMAIN_DISABLED';
  END IF;
END;
$$;

COMMIT;
