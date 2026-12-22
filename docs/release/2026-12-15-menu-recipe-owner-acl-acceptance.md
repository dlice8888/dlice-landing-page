# Menu & Recipe Owner ACL Acceptance

Date: 2026-12-15

## Scope

This change pins the execute ACL for `public.pos_resolve_tenant_account_type(uuid)` and adds pgTAP coverage for Owner-only catalog, availability, pricing-policy, recipe/BOM and approval boundaries.

## Security contract

- Revoke PUBLIC and anon execution of the tenant-account resolver.
- Preserve authenticated execution only for the guarded resolver, which validates the caller's identity, active membership and platform-owner metadata.
- Keep callable SECURITY DEFINER functions on an empty search_path and prevent anon access.
- Keep service-role-only RPC boundaries explicit; trigger-returning functions are not direct callable RPCs.
- Enforce forced RLS and deny direct client access to protected Owner/R&D data.

## Pricing and order snapshot contract

- Owner controls Standard fixed-buyer and Reseller quantity-tier policies.
- Price resolution is server-side; browser-supplied final prices are not authoritative.
- Checkout persists the resolved unit price and policy context as an immutable order-item snapshot.
- Recipe/BOM and approval data remain confidential to authorized Owner/R&D roles.

## Validation and release limits

The PR's disposable migration replay, CRM replay, Feature Acceptance/Midtrans contracts and Kitchen KDS Offline contract are independently checked by GitHub Actions. pgTAP verifies schema, RLS and ACL contracts; it does not prove that a live Owner has configured an active policy or completed checkout.

Still required before E6: authenticated Owner policy setup, Standard and Reseller price-resolution E2E, proof that order-item price/policy snapshots persist and reject mutation, P01-P09 runtime isolation evidence, and transaction-level Order-to-Cash reconciliation.

No Staging or Production migration is applied by this PR. No active pricing policy or operational order is created. Release gates remain closed until the separate release process proves all required evidence.
