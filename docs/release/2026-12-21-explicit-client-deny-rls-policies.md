# Staging release note: explicit client-deny policies for service-only tables

## Scope

This change adds an explicit PostgreSQL RLS defense-in-depth layer to four existing service-role-only tables:

- `public.products`
- `public.online_order_idempotency`
- `public.procurement_purchase_order_approval_policies`
- `public.procurement_purchase_order_transitions`

Each table already has RLS enabled and currently has no policies. The migration adds a `RESTRICTIVE`, `FOR ALL` policy for `anon` and `authenticated` with `USING (false)` and `WITH CHECK (false)`. Existing grants are not widened; no grants are added.

## Deployment guard

- Target environment: Supabase Staging project `higoadrzxnhzbbwhdbmh` only.
- Production: audit-only; do not apply this migration to Production.
- Apply only after PR checks pass on the exact reviewed head and the migration replay succeeds.
- After application, verify that all four tables still have RLS enabled, each has its named restrictive deny policy, and ACLs remain limited to the existing server roles.
- Verify authenticated/anon direct SELECT, INSERT, UPDATE and DELETE are denied; verify service-role server paths remain functional.
- If any expected table is absent, RLS is disabled, or an unexpected grant appears, stop and do not apply.

## Test evidence and limitations

The contract test statically checks the policy definitions and confirms the migration contains no GRANT or ALTER TABLE privilege statements. This is not a substitute for authenticated database role tests. Disposable local migration replay and the security test workflow are required before merge.

The migration does not change business data, Auth identities, membership, branch assignments, pricing, or orders. It does not enable leaked-password protection or alter the `pos_resolve_tenant_account_type` SECURITY DEFINER function.

## Rollback

Do not disable RLS or grant client access as a rollback. If application compatibility issues occur, stop rollout and prepare a reviewed corrective migration that preserves deny-by-default access. Keep the release gates `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until their independent acceptance criteria pass.
