-- Disposable migration-replay fixtures only; never run against shared Staging or Production.
-- Seed the exact tenant/branch identities required by the canonical display-name migration.
-- These rows are isolated to the ephemeral local Supabase database created by CI.

begin;

insert into public.tenants (id, slug, legal_name, status, plan_code, account_type)
values
  ('00000000-0000-4000-8000-000000000002', 'staging-isolation', 'D’Lice Staging Isolation', 'trial', 'qa', 'standard'),
  ('aa712d6a-ffc5-44c5-a15b-11054b83b26c', 'staging-reseller', 'D’Lice Reseller Staging', 'trial', 'qa', 'reseller')
on conflict (slug) do nothing;

insert into public.branches
  (id, tenant_id, code, name, status, timezone, accepts_online_orders, pickup_enabled, delivery_enabled)
values
  ('00000000-0000-4000-8000-000000000102', '00000000-0000-4000-8000-000000000002',
   'STAGING-ISOLATION-01', 'Staging Isolation Branch', 'active', 'Asia/Jakarta', false, true, false),
  ('aa712d6a-ffc5-44c5-a15b-11054b83b26d', 'aa712d6a-ffc5-44c5-a15b-11054b83b26c',
   'STAGING-RESELLER-01', 'Staging Reseller Branch', 'active', 'Asia/Jakarta', false, true, false)
on conflict (id) do nothing;

commit;

do $$
begin
  if (select count(*) from public.tenants where slug='dlice-default') <> 1
     or (select count(*) from public.tenants where slug='staging-isolation' and status='trial') <> 1
     or (select count(*) from public.tenants where slug='staging-reseller' and account_type='reseller' and status='trial') <> 1
     or (select count(*) from public.branches b join public.tenants t on t.id=b.tenant_id where t.slug='staging-isolation' and b.code='STAGING-ISOLATION-01') <> 1
     or (select count(*) from public.branches b join public.tenants t on t.id=b.tenant_id where t.slug='staging-reseller' and t.account_type='reseller' and b.code='STAGING-RESELLER-01') <> 1 then
    raise exception 'CANONICAL_TENANT_REPLAY_FIXTURE_INVALID';
  end if;
end $$;
