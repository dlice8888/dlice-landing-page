# Staging rollout note — Cashier access attestation

Date: 2026-12-21  
Target: D'Lice Supabase Staging project `higoadrzxnhzbbwhdbmh`

## Runtime finding

The Owner Cashier/POS attestation RPC `public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)` attempted to read `auth.users.confirmed_at` while running as an invoker. The Staging PostgreSQL log recorded SQLSTATE `42501` (`permission denied for table users`) when invoked through the Edge Function using the service-role client.

## Change

The forward migration `20261221140100_cashier_access_security_definer_least_privilege.sql` changes only this RPC to `SECURITY DEFINER`, pins `search_path = ''`, revokes EXECUTE from `PUBLIC`, `anon`, and `authenticated`, and grants EXECUTE only to `service_role`.

The function retains its existing runtime guards: JWT role must be `service_role`; the actor must be an active Platform Owner with boolean `app_metadata.platform_owner=true`; the target Auth identity must be confirmed; membership must be active; exactly one effective branch assignment must exist for the supplied branch; and the job position must be active `cashier` with only `pos` permissions.

No broad SELECT grant on `auth.users` is added. No tenant RLS policy, membership, assignment, price, stock, payment, or business transaction is changed.

## Rollout and verification

1. Merge the reviewed migration PR into `staging` after exact-head CI passes.
2. Apply this forward migration to Staging through the migration workflow / Supabase migration runner.
3. Verify `prosecdef=true`, `proconfig` pins empty search path, and ACL contains only `service_role` EXECUTE for non-owner callers.
4. Re-run the existing-user Owner Cashier attestation workflow on the exact deployed Staging HEAD.
5. Continue Cashier POS E6 only after attestation passes and the Owner-approved product, Standard price policy, recipe scope, and Finished Goods policy preflight is satisfied.

Production remains audit-only. Both tenant release flags remain false until authenticated P01–P09, cross-module, and E6 acceptance are complete.
