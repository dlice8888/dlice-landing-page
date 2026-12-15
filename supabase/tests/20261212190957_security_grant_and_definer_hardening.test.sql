-- TAP regression contract for security_grant_and_definer_hardening.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(4);

SELECT is((
  SELECT count(*)::integer
  FROM information_schema.role_table_grants g
  WHERE g.table_schema='public' AND g.grantee IN ('anon','authenticated')
    AND EXISTS (
      SELECT 1 FROM pg_policies p
      WHERE p.schemaname=g.table_schema AND p.tablename=g.table_name
        AND coalesce(p.qual,'')='false' AND coalesce(p.with_check,'')='false'
        AND p.roles::text[] && ARRAY['anon','authenticated']::text[]
    )
),0,'no client grants remain on deny-all tables');

SELECT ok((
  SELECT coalesce(proconfig,'{}'::text[]) @> ARRAY['search_path=""']::text[]
  FROM pg_proc WHERE oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure
),'tenant account resolver has empty search_path');

SELECT ok(NOT has_function_privilege('anon','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'anon cannot execute tenant account resolver');

SELECT ok(has_function_privilege('authenticated','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'authenticated can execute the guarded tenant account resolver');

SELECT * FROM finish();
ROLLBACK;
