# CRM customer segmentation — staging integration note

Date: 30 November 2026
PR: #176
Migration: `20261130120000_crm_customer_segmentation_atomic.sql`

## Scope
- Adds tenant-scoped segment definitions, immutable refresh snapshots, and snapshot membership rows.
- Derives segment metrics only from reconciled CRM financial-close projections, loyalty ledger entries, customer transaction links, and consent events.
- Refresh is performed by one atomic database RPC with a stable tenant-scoped idempotency key.
- Marketing consent is conservative: a customer is reported as `granted` only when the latest event for each of email, SMS, and WhatsApp marketing purposes is granted. Any latest withdrawal yields `withdrawn`; incomplete consent coverage yields `unknown`.
- The RPC checks the actor's active tenant-owner/admin membership or strict boolean platform-owner metadata and writes an audit event.

## Security
- All three new tables have RLS enabled and forced.
- Authenticated users receive read-only table grants subject to active tenant membership policies.
- Direct RPC execution is revoked from PUBLIC, anon, and authenticated; only service_role can execute it.
- The service-role RPC independently validates the supplied actor against active tenant membership or the platform-owner claim.
- Tenant-composite foreign keys bind segment branches and membership customers to the same tenant.

## Validation
- Added `supabase/tests/crm_customer_segmentation.test.sql` to verify tables, forced RLS, tenant-composite constraints, idempotency uniqueness, RPC security-definer status, and execute ACL.
- Extended `.github/workflows/crm-disposable-db.yml` to verify the new tables and RPC ACL after full canonical migration replay.
- Exact-head disposable replay and pgTAP results are pending; this note does not claim acceptance.

## Rollout
- This migration is not applied to shared staging or production.
- No production project, secret, deployment, or data was changed.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.
- Do not apply to staging until exact-head disposable replay, pgTAP, schema/RLS/ACL parity, and authenticated tenant-scope acceptance pass.
