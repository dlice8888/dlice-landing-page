-- Regression contract: all public SECURITY DEFINER functions have an empty search_path.
DO $$
DECLARE v_total integer; v_hardened integer; v_anon integer; v_auth integer;
BEGIN
  SELECT count(*),
         count(*) FILTER (WHERE coalesce(proconfig,'{}'::text[]) @> ARRAY['search_path=""']::text[]),
         count(*) FILTER (WHERE has_function_privilege('anon',p.oid,'EXECUTE')),
         count(*) FILTER (WHERE has_function_privilege('authenticated',p.oid,'EXECUTE'))
    INTO v_total,v_hardened,v_anon,v_auth
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prosecdef;
  IF v_total<>v_hardened THEN
    RAISE EXCEPTION 'SECURITY_REGRESSION: % of % SECURITY DEFINER functions lack empty search_path',v_total-v_hardened,v_total;
  END IF;
  IF v_anon<>0 THEN RAISE EXCEPTION 'SECURITY_REGRESSION: % SECURITY DEFINER functions executable by anon',v_anon; END IF;
  IF v_auth<>1 THEN RAISE EXCEPTION 'SECURITY_REVIEW: expected exactly one authenticated SECURITY DEFINER resolver, found %',v_auth; END IF;
END;
$$;
