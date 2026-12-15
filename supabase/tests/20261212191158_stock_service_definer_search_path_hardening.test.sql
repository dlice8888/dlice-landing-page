-- TAP regression contract: SECURITY DEFINER functions use an empty search_path.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(3);

SELECT is((
  SELECT count(*) FILTER (WHERE NOT (coalesce(proconfig,'{}'::text[]) @> ARRAY['search_path=""']::text[]))::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
),0,'all public SECURITY DEFINER functions have empty search_path');

SELECT is((
  SELECT count(*) FILTER (WHERE has_function_privilege('anon',p.oid,'EXECUTE'))::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
),0,'no SECURITY DEFINER function is executable by anon');

SELECT is((
  SELECT count(*) FILTER (WHERE has_function_privilege('authenticated',p.oid,'EXECUTE'))::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
),1,'only the guarded tenant account resolver is executable by authenticated');

SELECT * FROM finish();
ROLLBACK;
