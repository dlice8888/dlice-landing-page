BEGIN;

CREATE OR REPLACE FUNCTION public.dlice_map_reseller_order_catalog_atomic(
  p_actor_user_id uuid,
  p_seller_tenant_id uuid,
  p_products jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_tenant public.tenants%ROWTYPE;
  v_item jsonb;
  v_product public.products%ROWTYPE;
  v_mapping public.tenant_product_catalog%ROWTYPE;
  v_product_id uuid;
  v_evidence text;
  v_mapped jsonb := '[]'::jsonb;
  v_count integer := 0;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='RESELLER_CATALOG_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_actor_user_id IS NULL OR p_seller_tenant_id IS NULL
     OR jsonb_typeof(p_products) <> 'array'
     OR jsonb_array_length(p_products) < 1
     OR jsonb_array_length(p_products) > 100 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='RESELLER_CATALOG_INPUT_INVALID';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.admin_profiles ap
    JOIN auth.users au ON au.id=ap.user_id
    WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
      AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='RESELLER_CATALOG_PLATFORM_OWNER_REQUIRED';
  END IF;

  SELECT * INTO v_tenant
  FROM public.tenants
  WHERE id=p_seller_tenant_id AND slug='dlice-default'
    AND account_type='standard' AND status IN ('active','trial')
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='RESELLER_CATALOG_SELLER_TENANT_INVALID';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_products) AS item(value)
    GROUP BY item.value->>'product_id'
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='RESELLER_CATALOG_DUPLICATE_PRODUCT';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_products) LOOP
    IF jsonb_typeof(v_item) <> 'object'
       OR coalesce(v_item->>'product_id','') !~* '^[0-9a-f-]{36}$'
       OR length(btrim(coalesce(v_item->>'evidence_reference',''))) NOT BETWEEN 8 AND 240 THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='RESELLER_CATALOG_PRODUCT_INPUT_INVALID';
    END IF;

    v_product_id := (v_item->>'product_id')::uuid;
    v_evidence := btrim(v_item->>'evidence_reference');

    SELECT * INTO v_product
    FROM public.products
    WHERE id=v_product_id AND is_active IS TRUE
      AND slug !~* '^qa-'
      AND name !~* '^\[test only\]'
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='RESELLER_CATALOG_PRODUCT_NOT_ELIGIBLE';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended(p_seller_tenant_id::text||':'||v_product_id::text,0));
    SELECT * INTO v_mapping
    FROM public.tenant_product_catalog
    WHERE tenant_id=p_seller_tenant_id AND product_id=v_product_id
    FOR UPDATE;

    IF FOUND THEN
      UPDATE public.tenant_product_catalog
      SET is_active=true,
          mapping_status='approved',
          mapping_source='owner_approved_explicit',
          mapping_evidence_reference=v_evidence,
          mapped_by=p_actor_user_id,
          mapped_at=statement_timestamp(),
          approved_by=p_actor_user_id,
          approved_at=statement_timestamp()
      WHERE tenant_id=p_seller_tenant_id AND product_id=v_product_id
      RETURNING * INTO v_mapping;
    ELSE
      INSERT INTO public.tenant_product_catalog(
        tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
        mapping_evidence_reference,mapped_by,mapped_at,approved_by,approved_at
      ) VALUES (
        p_seller_tenant_id,v_product_id,1,true,'approved','owner_approved_explicit',
        v_evidence,p_actor_user_id,statement_timestamp(),p_actor_user_id,statement_timestamp()
      ) RETURNING * INTO v_mapping;
    END IF;

    INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
    VALUES (
      p_actor_user_id,'reseller.catalog.product.mapped','tenant_product_catalog',
      p_seller_tenant_id::text||':'||v_product_id::text,
      jsonb_build_object(
        'seller_tenant_id',p_seller_tenant_id,
        'product_id',v_product_id,
        'catalog_version',v_mapping.catalog_version,
        'mapping_status',v_mapping.mapping_status,
        'catalog_channel','reseller',
        'public_branch_capacity_created',false,
        'evidence_reference',v_evidence
      )
    );

    v_mapped := v_mapped || jsonb_build_array(jsonb_build_object(
      'product_id',v_product_id,
      'product_name',v_product.name,
      'catalog_version',v_mapping.catalog_version,
      'mapping_status',v_mapping.mapping_status,
      'is_active',v_mapping.is_active
    ));
    v_count := v_count + 1;
  END LOOP;

  RETURN jsonb_build_object(
    'ok',true,
    'seller_tenant_id',p_seller_tenant_id,
    'mapped_count',v_count,
    'mappings',v_mapped,
    'public_branch_capacity_created',false
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_map_reseller_order_catalog_atomic(uuid,uuid,jsonb) TO service_role;

COMMIT;
