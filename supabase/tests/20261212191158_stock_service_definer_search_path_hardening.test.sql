-- pgTAP regression contract: public SECURITY DEFINER functions use an empty search_path.
BEGIN;
SELECT plan(3);

SELECT is((
  SELECT count(*)::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
), (
  SELECT count(*)::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
    AND coalesce(p.proconfig,'{}'::text[]) @> ARRAY['search_path=""']::text[]
), 'every public SECURITY DEFINER function has an empty search_path');

SELECT is((
  SELECT count(*)::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
    AND has_function_privilege('anon',p.oid,'EXECUTE')
), 0, 'no public SECURITY DEFINER function is executable by anon');

SELECT is((
  SELECT count(*)::integer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef
    AND has_function_privilege('authenticated',p.oid,'EXECUTE')
), 1, 'exactly one reviewed authenticated SECURITY DEFINER resolver is executable');

SELECT * FROM finish();
ROLLBACK;
