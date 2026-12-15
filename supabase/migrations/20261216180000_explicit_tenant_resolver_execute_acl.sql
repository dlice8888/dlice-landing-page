-- Forward-only correction for the tenant account resolver ACL.
-- CREATE OR REPLACE FUNCTION preserves the default PUBLIC EXECUTE grant unless
-- explicitly revoked. The resolver is the one intentional authenticated RPC;
-- it must never be executable by anon or PUBLIC.
BEGIN;

REVOKE ALL ON FUNCTION public.pos_resolve_tenant_account_type(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pos_resolve_tenant_account_type(uuid)
  TO authenticated;

COMMIT;
