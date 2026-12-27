-- REVIEW DRAFT ONLY — not a timestamped Supabase migration and not approved for direct execution.
-- Forward-only correction for public.pos_resolve_tenant_account_type(uuid).
-- Preserve authenticated member lookup, but require platform_owner to be JSON boolean true.
-- The existing `->>` text extraction accepts both boolean true and string "true".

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

  v_platform_owner := COALESCE(
    jsonb_typeof(auth.jwt() -> 'app_metadata' -> 'platform_owner') = 'boolean'
    AND (auth.jwt() -> 'app_metadata' -> 'platform_owner') = 'true'::jsonb,
    false
  );

  IF NOT v_platform_owner AND NOT EXISTS (
    SELECT 1 FROM public.tenant_memberships tm
    WHERE tm.tenant_id = p_tenant_id
      AND tm.user_id = v_user_id
      AND tm.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_TENANT_MEMBERSHIP_REQUIRED';
  END IF;

  SELECT t.account_type INTO v_account_type
  FROM public.tenants t
  WHERE t.id = p_tenant_id AND t.status IN ('active', 'trial');

  IF NOT FOUND OR v_account_type NOT IN ('standard', 'reseller') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_ACCOUNT_TYPE_LOOKUP_FAILED';
  END IF;
  RETURN v_account_type;
END;
$function$;

REVOKE ALL ON FUNCTION public.pos_resolve_tenant_account_type(uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.pos_resolve_tenant_account_type(uuid)
  TO authenticated;

-- Required negative case before promotion: app_metadata.platform_owner = JSON string "true"
-- must NOT bypass the active tenant_memberships check. Only JSON boolean true may bypass it.