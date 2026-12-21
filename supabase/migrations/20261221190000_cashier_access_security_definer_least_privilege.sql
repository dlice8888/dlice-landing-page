-- The Owner-only Cashier attestation must inspect auth.users.confirmed_at.
-- Keep this narrow RPC SECURITY DEFINER instead of granting service_role
-- broad SELECT access to auth.users.
ALTER FUNCTION public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)
  SECURITY DEFINER
  SET search_path = '';

REVOKE ALL ON FUNCTION public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)
  TO service_role;

COMMENT ON FUNCTION public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)
  IS 'Owner-only, service-role-invoked atomic Cashier/POS access attestation; SECURITY DEFINER is limited to this RPC, with pinned empty search_path and explicit service_role-only EXECUTE.';
