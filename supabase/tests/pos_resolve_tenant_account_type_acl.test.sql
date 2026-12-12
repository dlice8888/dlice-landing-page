BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(5);

SELECT ok(
  to_regprocedure('public.pos_resolve_tenant_account_type(uuid)') IS NOT NULL,
  'POS tenant account type resolver exists'
);

SELECT ok(
  (SELECT p.prosecdef
   FROM pg_proc p
   WHERE p.oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure)
  AND EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure
      AND coalesce(array_to_string(p.proconfig, ','),'') LIKE '%search_path=pg_catalog, public, auth%'
  ),
  'POS tenant account type resolver is SECURITY DEFINER with a fixed search_path'
);

SELECT ok(
  has_function_privilege('authenticated','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'authenticated role can execute the scoped POS tenant resolver'
);

SELECT ok(
  NOT has_function_privilege('anon','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'anon role cannot execute the scoped POS tenant resolver'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure
      AND a.grantee IN (0, 'anon'::regrole, 'service_role'::regrole)
  ),
  'POS tenant resolver is not executable by PUBLIC, anon or service_role'
);

SELECT * FROM finish();
ROLLBACK;
