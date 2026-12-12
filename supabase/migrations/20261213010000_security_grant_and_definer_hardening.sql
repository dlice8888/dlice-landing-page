-- Security hardening: remove redundant client grants from explicitly server-only tables
-- Scope: Staging project only. Tables are selected only when an explicit deny-all
-- RLS policy exists for anon/authenticated; no business-facing policy is changed.
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT DISTINCT p.schemaname, p.tablename
    FROM pg_policies p
    WHERE p.schemaname = 'public'
      AND coalesce(p.qual, '') = 'false'
      AND coalesce(p.with_check, '') = 'false'
      AND p.roles::text[] && ARRAY['anon', 'authenticated']::text[]
  LOOP
    EXECUTE format(
      'REVOKE ALL PRIVILEGES ON TABLE %I.%I FROM anon, authenticated',
      r.schemaname,
      r.tablename
    );
  END LOOP;
END;
$$;

-- The account-type resolver is intentionally callable by authenticated users:
-- it verifies auth.uid(), active tenant membership (or platform_owner metadata),
-- and an active tenant before returning only the account_type.
-- Pinning search_path to empty and schema-qualifying auth functions prevents
-- public-schema object shadowing in this SECURITY DEFINER function.
CREATE OR REPLACE FUNCTION public.pos_resolve_tenant_account_type(p_tenant_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid;
  v_account_type text;
  v_platform_owner boolean;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_ACCOUNT_TYPE_AUTH_REQUIRED';
  END IF;

  v_platform_owner := coalesce(auth.jwt() -> 'app_metadata' ->> 'platform_owner', 'false') = 'true';
  IF NOT v_platform_owner AND NOT EXISTS (
    SELECT 1
    FROM public.tenant_memberships tm
    WHERE tm.tenant_id = p_tenant_id
      AND tm.user_id = v_user_id
      AND tm.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_TENANT_MEMBERSHIP_REQUIRED';
  END IF;

  SELECT t.account_type
    INTO v_account_type
  FROM public.tenants t
  WHERE t.id = p_tenant_id
    AND t.status IN ('active', 'trial');

  IF NOT FOUND OR v_account_type NOT IN ('standard', 'reseller') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_ACCOUNT_TYPE_LOOKUP_FAILED';
  END IF;

  RETURN v_account_type;
END;
$function$;

COMMENT ON FUNCTION public.pos_resolve_tenant_account_type(uuid) IS
  'Authenticated-only SECURITY DEFINER resolver. Enforces auth.uid plus active tenant membership or platform_owner app_metadata; uses empty search_path and schema-qualified references.';
