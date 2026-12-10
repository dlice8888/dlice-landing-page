-- Source provenance for migration 20261210172847, already applied to staging.
-- Retires QA-only tenant/branch labels while preserving tenant UUIDs, branch UUIDs,
-- memberships, assignments and all foreign-key relationships.
DO $$
DECLARE
  v_primary uuid;
  v_isolation uuid;
  v_reseller uuid;
BEGIN
  SELECT id INTO v_primary
  FROM public.tenants
  WHERE slug = 'dlice-default' AND legal_name = 'D’Lice FnB'
  LIMIT 1
  FOR UPDATE;

  IF v_primary IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'STAGING-OPS-01') AND
       EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'QA-DLICE-A') THEN
      RAISE EXCEPTION 'Cannot rename QA-DLICE-A: STAGING-OPS-01 already exists in the same tenant.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'STAGING-OPS-02') AND
       EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'QA-DLICE-B') THEN
      RAISE EXCEPTION 'Cannot rename QA-DLICE-B: STAGING-OPS-02 already exists in the same tenant.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'STAGING-OPS-03') AND
       EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_primary AND code = 'QA-DLICE-C') THEN
      RAISE EXCEPTION 'Cannot rename QA-DLICE-C: STAGING-OPS-03 already exists in the same tenant.';
    END IF;
    UPDATE public.branches SET code = 'STAGING-OPS-01', name = 'Staging Operations 01'
    WHERE tenant_id = v_primary AND code = 'QA-DLICE-A';
    UPDATE public.branches SET code = 'STAGING-OPS-02', name = 'Staging Operations 02'
    WHERE tenant_id = v_primary AND code = 'QA-DLICE-B';
    UPDATE public.branches SET code = 'STAGING-OPS-03', name = 'Staging Operations 03'
    WHERE tenant_id = v_primary AND code = 'QA-DLICE-C';
  END IF;

  SELECT id INTO v_isolation
  FROM public.tenants
  WHERE slug IN ('dlice-qa-isolation-b', 'staging-isolation')
    AND legal_name IN ('Dlice QA Tenant B - Isolation Fixture', 'D’Lice Staging Isolation')
  ORDER BY CASE WHEN slug = 'dlice-qa-isolation-b' THEN 0 ELSE 1 END
  LIMIT 1
  FOR UPDATE;

  IF v_isolation IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.tenants WHERE slug = 'staging-isolation' AND id <> v_isolation) THEN
      RAISE EXCEPTION 'Cannot rename legacy isolation tenant: staging-isolation slug is already in use.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_isolation AND code = 'STAGING-ISOLATION-01') AND
       EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_isolation AND code = 'QA-TENANT-B') THEN
      RAISE EXCEPTION 'Cannot rename QA-TENANT-B: STAGING-ISOLATION-01 already exists in the same tenant.';
    END IF;
    UPDATE public.tenants
    SET slug = 'staging-isolation', legal_name = 'D’Lice Staging Isolation'
    WHERE id = v_isolation;
    UPDATE public.branches
    SET code = 'STAGING-ISOLATION-01', name = 'Staging Isolation Branch'
    WHERE tenant_id = v_isolation AND code = 'QA-TENANT-B';
  END IF;

  SELECT id INTO v_reseller
  FROM public.tenants
  WHERE slug IN ('qa-reseller-e6-20261130', 'staging-reseller')
    AND legal_name IN ('[TEST] D’Lice Reseller QA E6', 'D’Lice Reseller Staging')
  ORDER BY CASE WHEN slug = 'qa-reseller-e6-20261130' THEN 0 ELSE 1 END
  LIMIT 1
  FOR UPDATE;

  IF v_reseller IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.tenants WHERE slug = 'staging-reseller' AND id <> v_reseller) THEN
      RAISE EXCEPTION 'Cannot rename legacy reseller tenant: staging-reseller slug is already in use.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_reseller AND code = 'STAGING-RESELLER-01') AND
       EXISTS (SELECT 1 FROM public.branches WHERE tenant_id = v_reseller AND code = 'QA-RESELLER-E6') THEN
      RAISE EXCEPTION 'Cannot rename QA-RESELLER-E6: STAGING-RESELLER-01 already exists in the same tenant.';
    END IF;
    UPDATE public.tenants
    SET slug = 'staging-reseller', legal_name = 'D’Lice Reseller Staging'
    WHERE id = v_reseller;
    UPDATE public.branches
    SET code = 'STAGING-RESELLER-01', name = 'Staging Reseller Branch'
    WHERE tenant_id = v_reseller AND code = 'QA-RESELLER-E6';
  END IF;
END
$$;
