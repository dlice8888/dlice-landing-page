# Staging rollout note — Cashier access attestation

Date: 2026-12-21  
Target: D'Lice Supabase Staging project `higoadrzxnhzbbwhdbmh`

## Runtime finding

The Owner Cashier/POS attestation RPC `public.dlice_set_tenant_cashier_access_atomic(uuid, uuid, uuid)` attempted to read `auth.users.confirmed_at` while running as an invoker. Staging PostgreSQL recorded SQLSTATE `42501` (`permission denied for table users`) when called by the Edge Function using the service-role client.

## Corrected design

The forward migration `20261221140100_cashier_access_security_definer_least_privilege.sql` replaces the RPC body while keeping it `SECURITY INVOKER` and `search_path=''`. It removes all direct `auth.users` reads. The trusted Edge Function verifies Platform Owner identity through the existing `isPlatformOwnerIdentity` check (active Owner profile, exact allowlist membership, and boolean `app_metadata.platform_owner=true`) and verifies the target through `admin.auth.admin.getUserById`, requiring a confirmed email or phone. The database RPC independently checks service-role invocation, active Owner profile, active tenant membership, exactly one effective assignment to the selected branch, and active Cashier job position with only POS permission.

The RPC EXECUTE grant remains limited to `service_role`; PUBLIC, anon, and authenticated are revoked. No SECURITY DEFINER function is introduced, and no broad SELECT grant on `auth.users` is added.

## Rollout and verification

1. Run exact-head CI on the PR.
2. Merge into `staging` only after checks pass.
3. Apply the forward migration to Staging using the approved migration workflow.
4. Verify the function remains invoker, its empty search path is pinned, and only service_role has EXECUTE.
5. Re-run the existing-user Owner Cashier attestation workflow on the exact deployed Staging HEAD.
6. Continue Cashier POS E6 only after attestation passes and the approved D'Lice product, Standard price, recipe, and Finished Goods preflight is satisfied.

No tenant RLS policy, membership, assignment, price, stock, payment, or business transaction is modified by this change. Production remains audit-only. Both tenant release flags remain false until authenticated P01–P09, cross-module, and E6 acceptance are complete.
