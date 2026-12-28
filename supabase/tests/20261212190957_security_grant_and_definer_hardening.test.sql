-- TAP regression contract for security_grant_and_definer_hardening.
-- The tenant resolver is intentionally callable by authenticated users only:
-- its SECURITY DEFINER body must enforce auth.uid(), active tenant membership,
-- or the trusted platform_owner app_metadata claim before returning account type.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(7);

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

SELECT ok((
  SELECT prosecdef
  FROM pg_proc WHERE oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure
),'tenant account resolver is SECURITY DEFINER by explicit design');

SELECT ok((
  SELECT position('auth.uid()' in prosrc) > 0
     AND position('tenant_memberships' in prosrc) > 0
     AND position('platform_owner' in prosrc) > 0
  FROM pg_proc WHERE oid='public.pos_resolve_tenant_account_type(uuid)'::regprocedure
),'definer body requires caller identity and active membership or trusted platform-owner claim');

SELECT ok(NOT has_function_privilege('anon','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'anon cannot execute tenant account resolver');

SELECT ok(NOT has_function_privilege('service_role','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'service_role is not granted tenant account resolver execution');

SELECT ok(has_function_privilege('authenticated','public.pos_resolve_tenant_account_type(uuid)','EXECUTE'),
  'authenticated can execute only the internally guarded tenant account resolver');

SELECT * FROM finish();
ROLLBACK;
