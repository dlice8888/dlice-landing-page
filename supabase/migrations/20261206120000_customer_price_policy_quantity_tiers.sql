-- D'Lice customer price policies: retail fixed price and reseller quantity tiers.
-- Forward-only. Keep all client access closed; Edge Function server actions call the service-role RPCs.
-- Do not apply until migration provenance is reconciled and this file passes disposable Postgres replay.

BEGIN;

CREATE TABLE IF NOT EXISTS public.customer_price_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  customer_type text NOT NULL CHECK (customer_type IN ('standard', 'reseller')),
  scope text NOT NULL CHECK (scope IN ('central', 'regional', 'branch')),
  branch_id uuid NULL,
  region_id uuid NULL,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  min_quantity integer NOT NULL DEFAULT 1 CHECK (min_quantity >= 1),
  max_quantity integer NULL CHECK (max_quantity IS NULL OR max_quantity >= min_quantity),
  unit_price_idr bigint NOT NULL CHECK (unit_price_idr >= 0),
  effective_from timestamptz NOT NULL,
  effective_to timestamptz NULL,
  version integer NOT NULL CHECK (version >= 1),
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  payload_sha256 text NOT NULL CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT customer_price_policy_effective_range_check
    CHECK (effective_to IS NULL OR effective_to > effective_from),
  CONSTRAINT customer_price_policy_scope_check CHECK (
    (scope = 'central' AND branch_id IS NULL AND region_id IS NULL)
    OR (scope = 'regional' AND branch_id IS NULL AND region_id IS NOT NULL)
    OR (scope = 'branch' AND branch_id IS NOT NULL AND region_id IS NULL)
  ),
  CONSTRAINT customer_price_policy_standard_fixed_price_check CHECK (
    customer_type <> 'standard' OR (min_quantity = 1 AND max_quantity IS NULL)
  ),
  CONSTRAINT customer_price_policy_tenant_idempotency_unique
    UNIQUE (seller_tenant_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS customer_price_policies_lookup_idx
  ON public.customer_price_policies
  (seller_tenant_id, customer_type, product_id, scope, effective_from DESC);

CREATE INDEX IF NOT EXISTS customer_price_policies_branch_idx
  ON public.customer_price_policies (seller_tenant_id, branch_id, product_id)
  WHERE branch_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS customer_price_policies_region_idx
  ON public.customer_price_policies (seller_tenant_id, region_id, product_id)
  WHERE region_id IS NOT NULL;

ALTER TABLE public.customer_price_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_price_policies FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS customer_price_policies_deny_client ON public.customer_price_policies;
CREATE POLICY customer_price_policies_deny_client
  ON public.customer_price_policies
  FOR ALL TO anon, authenticated
  USING (false)
  WITH CHECK (false);

REVOKE ALL ON TABLE public.customer_price_policies FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE public.customer_price_policies IS
  'Owner-managed, effective-dated retail and reseller quantity-tier prices. Client access is server-RPC only.';
COMMENT ON COLUMN public.customer_price_policies.customer_type IS
  'standard = retail buyer fixed unit price; reseller = quantity-tier B2B price.';
COMMENT ON COLUMN public.customer_price_policies.version IS
  'Monotonic version for the exact tenant/customer/scope/product/quantity tier.';

CREATE OR REPLACE FUNCTION public.dlice_set_customer_price_tier(
  p_actor_user_id uuid,
  p_seller_tenant_id uuid,
  p_customer_type text,
  p_scope text,
  p_branch_id uuid,
  p_region_id uuid,
  p_product_id uuid,
  p_min_quantity integer,
  p_max_quantity integer,
  p_unit_price_idr bigint,
  p_effective_from timestamptz,
  p_effective_to timestamptz,
  p_reason text,
  p_idempotency_key text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_hash text;
  v_existing public.customer_price_policies%ROWTYPE;
  v_new public.customer_price_policies%ROWTYPE;
  v_closed jsonb := '[]'::jsonb;
  v_version integer;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF p_actor_user_id IS NULL OR p_seller_tenant_id IS NULL OR p_product_id IS NULL
     OR p_customer_type IS NULL OR p_customer_type NOT IN ('standard', 'reseller')
     OR p_scope IS NULL OR p_scope NOT IN ('central', 'regional', 'branch')
     OR p_min_quantity IS NULL OR p_min_quantity < 1
     OR (p_max_quantity IS NOT NULL AND p_max_quantity < p_min_quantity)
     OR p_unit_price_idr IS NULL OR p_unit_price_idr < 0
     OR p_effective_from IS NULL
     OR (p_effective_to IS NOT NULL AND p_effective_to <= p_effective_from)
     OR length(btrim(coalesce(p_reason, ''))) < 8
     OR length(btrim(coalesce(p_idempotency_key, ''))) NOT BETWEEN 8 AND 160
     OR (p_customer_type = 'standard' AND (p_min_quantity <> 1 OR p_max_quantity IS NOT NULL))
     OR (p_scope = 'central' AND (p_branch_id IS NOT NULL OR p_region_id IS NOT NULL))
     OR (p_scope = 'regional' AND (p_branch_id IS NOT NULL OR p_region_id IS NULL))
     OR (p_scope = 'branch' AND (p_branch_id IS NULL OR p_region_id IS NOT NULL))
  THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.admin_profiles profile
    JOIN auth.users auth_user ON auth_user.id = profile.user_id
    WHERE profile.user_id = p_actor_user_id
      AND profile.role = 'owner'
      AND profile.is_active IS TRUE
      AND auth_user.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
  ) THEN
    RAISE EXCEPTION 'ACTIVE_PLATFORM_OWNER_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tenants tenant
    WHERE tenant.id = p_seller_tenant_id AND tenant.status IN ('active', 'trial')
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_SELLER_TENANT_INVALID' USING ERRCODE = '42501';
  END IF;

  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches branch
    WHERE branch.id = p_branch_id AND branch.tenant_id = p_seller_tenant_id
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_BRANCH_SCOPE_DENIED' USING ERRCODE = '42501';
  END IF;

  IF p_region_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tenant_regions region
    WHERE region.id = p_region_id AND region.tenant_id = p_seller_tenant_id
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_REGION_SCOPE_DENIED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tenant_product_catalog catalog
    WHERE catalog.tenant_id = p_seller_tenant_id
      AND catalog.product_id = p_product_id
      AND catalog.is_active IS TRUE
      AND catalog.mapping_status = 'published'
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_PRODUCT_NOT_PUBLISHED' USING ERRCODE = '42501';
  END IF;

  v_hash := encode(extensions.digest(
    jsonb_build_object(
      'customer_type', p_customer_type,
      'scope', p_scope,
      'branch_id', p_branch_id,
      'region_id', p_region_id,
      'product_id', p_product_id,
      'min_quantity', p_min_quantity,
      'max_quantity', p_max_quantity,
      'unit_price_idr', p_unit_price_idr,
      'effective_from', p_effective_from,
      'effective_to', p_effective_to,
      'reason', btrim(p_reason)
    )::text,
    'sha256'
  ), 'hex');

  SELECT * INTO v_existing
  FROM public.customer_price_policies policy
  WHERE policy.seller_tenant_id = p_seller_tenant_id
    AND policy.idempotency_key = p_idempotency_key
  FOR SHARE;

  IF FOUND THEN
    IF v_existing.payload_sha256 <> v_hash THEN
      RAISE EXCEPTION 'CUSTOMER_PRICE_IDEMPOTENCY_MISMATCH' USING ERRCODE = '23505';
    END IF;
    RETURN jsonb_build_object(
      'policyId', v_existing.id,
      'version', v_existing.version,
      'customerType', v_existing.customer_type,
      'unitPriceIdr', v_existing.unit_price_idr,
      'replayed', true
    );
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    concat_ws(':', p_seller_tenant_id, p_customer_type, p_scope,
      coalesce(p_branch_id::text, ''), coalesce(p_region_id::text, ''), p_product_id),
    0
  ));

  -- Replacing an exact tier closes its previous open effective period; old price rows remain queryable.
  WITH closed AS (
    UPDATE public.customer_price_policies policy
    SET effective_to = p_effective_from
    WHERE policy.seller_tenant_id = p_seller_tenant_id
      AND policy.customer_type = p_customer_type
      AND policy.scope = p_scope
      AND policy.branch_id IS NOT DISTINCT FROM p_branch_id
      AND policy.region_id IS NOT DISTINCT FROM p_region_id
      AND policy.product_id = p_product_id
      AND policy.min_quantity = p_min_quantity
      AND policy.max_quantity IS NOT DISTINCT FROM p_max_quantity
      AND policy.effective_to IS NULL
      AND policy.effective_from < p_effective_from
    RETURNING policy.id, policy.version, policy.unit_price_idr, policy.effective_from, policy.effective_to
  )
  SELECT coalesce(jsonb_agg(to_jsonb(closed)), '[]'::jsonb)
  INTO v_closed
  FROM closed;

  IF EXISTS (
    SELECT 1
    FROM public.customer_price_policies policy
    WHERE policy.seller_tenant_id = p_seller_tenant_id
      AND policy.customer_type = p_customer_type
      AND policy.scope = p_scope
      AND policy.branch_id IS NOT DISTINCT FROM p_branch_id
      AND policy.region_id IS NOT DISTINCT FROM p_region_id
      AND policy.product_id = p_product_id
      AND policy.min_quantity <= coalesce(p_max_quantity, 2147483647)
      AND coalesce(policy.max_quantity, 2147483647) >= p_min_quantity
      AND policy.effective_from < coalesce(p_effective_to, 'infinity'::timestamptz)
      AND coalesce(policy.effective_to, 'infinity'::timestamptz) > p_effective_from
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_TIER_OR_EFFECTIVE_RANGE_OVERLAP' USING ERRCODE = '23P01';
  END IF;

  SELECT coalesce(max(policy.version), 0) + 1 INTO v_version
  FROM public.customer_price_policies policy
  WHERE policy.seller_tenant_id = p_seller_tenant_id
    AND policy.customer_type = p_customer_type
    AND policy.scope = p_scope
    AND policy.branch_id IS NOT DISTINCT FROM p_branch_id
    AND policy.region_id IS NOT DISTINCT FROM p_region_id
    AND policy.product_id = p_product_id
    AND policy.min_quantity = p_min_quantity
    AND policy.max_quantity IS NOT DISTINCT FROM p_max_quantity;

  INSERT INTO public.customer_price_policies (
    seller_tenant_id, customer_type, scope, branch_id, region_id, product_id,
    min_quantity, max_quantity, unit_price_idr, effective_from, effective_to,
    version, idempotency_key, payload_sha256, created_by
  ) VALUES (
    p_seller_tenant_id, p_customer_type, p_scope, p_branch_id, p_region_id, p_product_id,
    p_min_quantity, p_max_quantity, p_unit_price_idr, p_effective_from, p_effective_to,
    v_version, p_idempotency_key, v_hash, p_actor_user_id
  ) RETURNING * INTO v_new;

  INSERT INTO public.admin_audit_logs (
    actor_user_id, action, entity_type, entity_id, metadata
  ) VALUES (
    p_actor_user_id,
    'customer_price_policy.created',
    'customer_price_policy',
    v_new.id::text,
    jsonb_build_object(
      'seller_tenant_id', p_seller_tenant_id,
      'customer_type', p_customer_type,
      'scope', p_scope,
      'branch_id', p_branch_id,
      'region_id', p_region_id,
      'product_id', p_product_id,
      'min_quantity', p_min_quantity,
      'max_quantity', p_max_quantity,
      'unit_price_idr', p_unit_price_idr,
      'effective_from', p_effective_from,
      'effective_to', p_effective_to,
      'version', v_version,
      'reason', left(btrim(p_reason), 1000),
      'closed_previous_tiers', v_closed
    )
  );

  RETURN jsonb_build_object(
    'policyId', v_new.id,
    'version', v_new.version,
    'customerType', v_new.customer_type,
    'unitPriceIdr', v_new.unit_price_idr,
    'minQuantity', v_new.min_quantity,
    'maxQuantity', v_new.max_quantity,
    'effectiveFrom', v_new.effective_from,
    'replayed', false
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_set_customer_price_tier(
  uuid, uuid, text, text, uuid, uuid, uuid, integer, integer, bigint,
  timestamptz, timestamptz, text, text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_set_customer_price_tier(
  uuid, uuid, text, text, uuid, uuid, uuid, integer, integer, bigint,
  timestamptz, timestamptz, text, text
) TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_resolve_customer_product_price(
  p_seller_tenant_id uuid,
  p_customer_type text,
  p_branch_id uuid,
  p_product_id uuid,
  p_quantity integer,
  p_business_at timestamptz
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_region_id uuid;
  v_policy public.customer_price_policies%ROWTYPE;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF p_seller_tenant_id IS NULL OR p_product_id IS NULL
     OR p_customer_type IS NULL OR p_customer_type NOT IN ('standard', 'reseller')
     OR p_quantity IS NULL OR p_quantity < 1
     OR p_business_at IS NULL
  THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_RESOLUTION_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  IF p_branch_id IS NOT NULL THEN
    SELECT branch.region_id INTO v_region_id
    FROM public.branches branch
    WHERE branch.id = p_branch_id AND branch.tenant_id = p_seller_tenant_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'CUSTOMER_PRICE_BRANCH_SCOPE_DENIED' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tenant_product_catalog catalog
    WHERE catalog.tenant_id = p_seller_tenant_id
      AND catalog.product_id = p_product_id
      AND catalog.is_active IS TRUE
      AND catalog.mapping_status = 'published'
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_PRODUCT_NOT_PUBLISHED' USING ERRCODE = '42501';
  END IF;

  SELECT policy.* INTO v_policy
  FROM public.customer_price_policies policy
  WHERE policy.seller_tenant_id = p_seller_tenant_id
    AND policy.customer_type = p_customer_type
    AND policy.product_id = p_product_id
    AND policy.effective_from <= p_business_at
    AND (policy.effective_to IS NULL OR policy.effective_to > p_business_at)
    AND p_quantity >= policy.min_quantity
    AND (policy.max_quantity IS NULL OR p_quantity <= policy.max_quantity)
    AND (
      (policy.scope = 'branch' AND policy.branch_id = p_branch_id)
      OR (policy.scope = 'regional' AND policy.region_id = v_region_id)
      OR policy.scope = 'central'
    )
  ORDER BY
    CASE policy.scope WHEN 'branch' THEN 1 WHEN 'regional' THEN 2 ELSE 3 END,
    policy.effective_from DESC,
    policy.version DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_POLICY_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  RETURN jsonb_build_object(
    'sellerTenantId', p_seller_tenant_id,
    'customerType', p_customer_type,
    'branchId', p_branch_id,
    'productId', p_product_id,
    'quantity', p_quantity,
    'unitPriceIdr', v_policy.unit_price_idr,
    'lineTotalIdr', v_policy.unit_price_idr * p_quantity,
    'policyId', v_policy.id,
    'policyVersion', v_policy.version,
    'minQuantity', v_policy.min_quantity,
    'maxQuantity', v_policy.max_quantity,
    'scope', v_policy.scope,
    'effectiveFrom', v_policy.effective_from
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_resolve_customer_product_price(
  uuid, text, uuid, uuid, integer, timestamptz
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_resolve_customer_product_price(
  uuid, text, uuid, uuid, integer, timestamptz
) TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_list_customer_price_policies(
  p_actor_user_id uuid,
  p_seller_tenant_id uuid DEFAULT NULL,
  p_customer_type text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_seller_tenant_id uuid;
  v_policies jsonb;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF p_actor_user_id IS NULL OR
     (p_customer_type IS NOT NULL AND p_customer_type NOT IN ('standard', 'reseller')) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_LIST_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.admin_profiles profile
    JOIN auth.users auth_user ON auth_user.id = profile.user_id
    WHERE profile.user_id = p_actor_user_id
      AND profile.role = 'owner'
      AND profile.is_active IS TRUE
      AND auth_user.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb
  ) THEN
    RAISE EXCEPTION 'ACTIVE_PLATFORM_OWNER_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF p_seller_tenant_id IS NULL THEN
    SELECT tenant.id INTO v_seller_tenant_id
    FROM public.tenants tenant
    WHERE tenant.slug = 'dlice-default';
  ELSE
    v_seller_tenant_id := p_seller_tenant_id;
  END IF;

  IF v_seller_tenant_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.tenants tenant
    WHERE tenant.id = v_seller_tenant_id AND tenant.status IN ('active', 'trial')
  ) THEN
    RAISE EXCEPTION 'CUSTOMER_PRICE_SELLER_TENANT_INVALID' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', policy.id,
        'customerType', policy.customer_type,
        'scope', policy.scope,
        'branchId', policy.branch_id,
        'regionId', policy.region_id,
        'productId', policy.product_id,
        'minQuantity', policy.min_quantity,
        'maxQuantity', policy.max_quantity,
        'unitPriceIdr', policy.unit_price_idr,
        'effectiveFrom', policy.effective_from,
        'effectiveTo', policy.effective_to,
        'version', policy.version,
        'createdBy', policy.created_by,
        'createdAt', policy.created_at
      )
      ORDER BY policy.customer_type, policy.product_id, policy.min_quantity, policy.effective_from DESC
    ),
    '[]'::jsonb
  ) INTO v_policies
  FROM public.customer_price_policies policy
  WHERE policy.seller_tenant_id = v_seller_tenant_id
    AND (p_customer_type IS NULL OR policy.customer_type = p_customer_type);

  RETURN jsonb_build_object(
    'sellerTenantId', v_seller_tenant_id,
    'policies', v_policies
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_list_customer_price_policies(uuid, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_list_customer_price_policies(uuid, uuid, text)
  TO service_role;

COMMIT;
