-- Canonical tenant display names for D’Lice.
-- Safe display-label migration: immutable tenant/branch IDs and all relationships remain unchanged.
-- Staging-only QA tenants retain explicit QA labels; they are not merged into the reseller tenant.
begin;

do $$
declare
  v_internal integer;
  v_isolation integer;
  v_reseller integer;
begin
  update public.tenants
     set legal_name = 'D’Lice Internal', updated_at = now()
   where slug = 'dlice-default'
     and legal_name is distinct from 'D’Lice Internal';
  get diagnostics v_internal = row_count;

  update public.tenants
     set legal_name = 'D’Lice QA Isolation', updated_at = now()
   where slug = 'staging-isolation'
     and legal_name is distinct from 'D’Lice QA Isolation'
     and status = 'trial';
  get diagnostics v_isolation = row_count;

  update public.tenants
     set legal_name = 'D’Lice Reseller', updated_at = now()
   where slug = 'staging-reseller'
     and legal_name is distinct from 'D’Lice Reseller'
     and account_type = 'reseller'
     and status = 'trial';
  get diagnostics v_reseller = row_count;

  -- A staging tenant slug must resolve to no more than one row (unique by schema).
  if (select count(*) from public.tenants where slug = 'dlice-default') <> 1 then
    raise exception 'CANONICAL_INTERNAL_TENANT_NOT_UNIQUE';
  end if;

  -- Rename only the two known QA branch display labels; never touch branch IDs or real branch master data.
  update public.branches b
     set name = 'QA Isolation Branch', updated_at = now()
    from public.tenants t
   where t.id = b.tenant_id
     and t.slug = 'staging-isolation'
     and t.status = 'trial'
     and b.code = 'STAGING-ISOLATION-01'
     and b.name is distinct from 'QA Isolation Branch';

  update public.branches b
     set name = 'QA Reseller Branch', updated_at = now()
    from public.tenants t
   where t.id = b.tenant_id
     and t.slug = 'staging-reseller'
     and t.account_type = 'reseller'
     and t.status = 'trial'
     and b.code = 'STAGING-RESELLER-01'
     and b.name is distinct from 'QA Reseller Branch';
end
$$;

commit;
