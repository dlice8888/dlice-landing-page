-- Regression contract for 20261213010000_security_grant_and_definer_hardening.sql
DO $$
DECLARE
  v_count integer;
  v_config text[];
BEGIN
  SELECT count(*) INTO v_count
  FROM information_schema.role_table_grants g
  WHERE g.table_schema = 'public'
    AND g.grantee IN ('anon', 'authenticated')
    AND EXISTS (
      SELECT 1
      FROM pg_policies p
      WHERE p.schemaname = g.table_schema
        AND p.tablename = g.table_name
        AND coalesce(p.qual, '') = 'false'
        AND coalesce(p.with_check, '') = 'false'
        AND p.roles::text[] && ARRAY['anon', 'authenticated']::text[]
    );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'SECURITY_REGRESSION: % client grants remain on deny-all tables', v_count;
  END IF;

  SELECT p.proconfig INTO v_config
  FROM pg_proc p
  WHERE p.oid = 'public.pos_resolve_tenant_account_type(uuid)'::regprocedure;
  IF v_config IS NULL OR NOT ('search_path=""' = ANY(v_config)) THEN
    RAISE EXCEPTION 'SECURITY_REGRESSION: resolver search_path is not empty';
  END IF;

  IF has_function_privilege('anon', 'public.pos_resolve_tenant_account_type(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'SECURITY_REGRESSION: anon can execute tenant account resolver';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.pos_resolve_tenant_account_type(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'SECURITY_REGRESSION: authenticated resolver contract was removed unexpectedly';
  END IF;
END;
$$;
