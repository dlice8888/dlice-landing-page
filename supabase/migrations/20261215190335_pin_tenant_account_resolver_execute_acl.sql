-- Explicitly pin the guarded tenant resolver ACL after all function creation migrations.
-- CREATE OR REPLACE FUNCTION preserves prior ACLs, and default privileges may differ
-- between migration owners in local replay versus the managed Staging project.
-- The resolver is intentionally callable by authenticated only; it validates auth.uid(),
-- active tenant membership and platform-owner metadata internally.
BEGIN;

REVOKE ALL ON FUNCTION public.pos_resolve_tenant_account_type(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pos_resolve_tenant_account_type(uuid) TO authenticated;

COMMIT;
