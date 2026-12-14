-- Canonical tenant display names for D’Lice.
-- Staging-only data migration; immutable IDs, slugs, memberships, assignments and FKs remain unchanged.
begin;
do $$
declare
  v_internal integer;
  v_isolation integer;
  v_reseller integer;
  v_iso_branch integer;
  v_reseller_branch integer;
begin
  if (select count(*) from public.tenants where slug='dlice-default') <> 1 then
    raise exception 'CANONICAL_INTERNAL_TENANT_NOT_UNIQUE';
  end if;
  if (select count(*) from public.tenants where slug='staging-isolation' and status='trial') <> 1 then
    raise exception 'CANONICAL_ISOLATION_TENANT_NOT_UNIQUE';
  end if;
  if (select count(*) from public.tenants where slug='staging-reseller' and account_type='reseller' and status='trial') <> 1 then
    raise exception 'CANONICAL_RESELLER_TENANT_NOT_UNIQUE';
  end if;
  if (select count(*) from public.branches b join public.tenants t on t.id=b.tenant_id where t.slug='staging-isolation' and b.code='STAGING-ISOLATION-01') <> 1 then
    raise exception 'CANONICAL_ISOLATION_BRANCH_NOT_UNIQUE';
  end if;
  if (select count(*) from public.branches b join public.tenants t on t.id=b.tenant_id where t.slug='staging-reseller' and t.account_type='reseller' and b.code='STAGING-RESELLER-01') <> 1 then
    raise exception 'CANONICAL_RESELLER_BRANCH_NOT_UNIQUE';
  end if;

  update public.tenants set legal_name='D’Lice Internal', updated_at=now()
   where slug='dlice-default' and legal_name is distinct from 'D’Lice Internal';
  get diagnostics v_internal = row_count;

  update public.tenants set legal_name='D’Lice QA Isolation', updated_at=now()
   where slug='staging-isolation' and status='trial' and legal_name is distinct from 'D’Lice QA Isolation';
  get diagnostics v_isolation = row_count;

  update public.tenants set legal_name='D’Lice Reseller', updated_at=now()
   where slug='staging-reseller' and account_type='reseller' and status='trial' and legal_name is distinct from 'D’Lice Reseller';
  get diagnostics v_reseller = row_count;

  update public.branches b set name='QA Isolation Branch', updated_at=now()
    from public.tenants t where t.id=b.tenant_id and t.slug='staging-isolation'
      and t.status='trial' and b.code='STAGING-ISOLATION-01'
      and b.name is distinct from 'QA Isolation Branch';
  get diagnostics v_iso_branch = row_count;

  update public.branches b set name='QA Reseller Branch', updated_at=now()
    from public.tenants t where t.id=b.tenant_id and t.slug='staging-reseller'
      and t.account_type='reseller' and t.status='trial'
      and b.code='STAGING-RESELLER-01' and b.name is distinct from 'QA Reseller Branch';
  get diagnostics v_reseller_branch = row_count;

  raise notice 'canonical display rows updated: internal %, isolation %, reseller %, isolation branch %, reseller branch %',
    v_internal, v_isolation, v_reseller, v_iso_branch, v_reseller_branch;
end $$;
commit;
