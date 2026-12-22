# Reseller Provisional Order and Cutoff Price Finalization

**Status:** Implementation candidate — not yet deployed to hosted Staging.  
**Migration:** `20261222183000_reseller_cutoff_provisional_finalization.sql`  
**Target:** D’Lice Supabase Staging only. Production remains audit-only.

## Business rule

- A reseller submits a provisional order at least H-2 before the fulfillment date.
- H-2 cutoff is 00:00 local branch time on the date two calendar days before fulfillment.
- Quantity is evaluated independently for each product.
- At cutoff, the highest reached quantity tier's per-jar price applies to every unit of that product.
- Reseller tier 1 (minimum one jar) must equal the Owner-authored standard/buyer retail policy for the same product at the cutoff instant.
- Finalized order-item prices and price snapshots are immutable. Provisional quantities remain editable only before cutoff.

## Data lifecycle

1. Submission creates a provisional order and provisional product quantities; it does not create priced order items or payment totals.
2. Edits use optimistic `state_version` checking and are rejected after cutoff.
3. Finalization locks the order, resolves Owner-authored policies effective at the persisted `cutoff_at`, checks tier-1 retail parity, and writes immutable order items and price snapshots in one transaction.
4. Finalization is idempotent through a unique `finalization_key`; the batch worker uses `FOR UPDATE SKIP LOCKED`.
5. Payment-status changes are rejected until pricing is finalized.

## Security controls

- Provisional-item table uses RLS and is service-role-only.
- Create/edit/list/finalize RPCs are revoked from `PUBLIC`, `anon`, and `authenticated`; only `service_role` may execute them.
- Payment guard trigger function is also revoked from client roles.
- Edge Function verifies authenticated actor, active reseller tenant membership, branch assignment and exact branch scope before calling privileged RPCs.
- No Auth users, memberships, branch assignments, or service-role credentials are created or exposed by this migration.

## Migration and test evidence

- Disposable local Supabase migration replay and pgTAP are required before merge.
- `supabase/tests/reseller_cutoff_finalization.test.sql` covers schema lifecycle, RLS/ACL, payment guard, unique finalization key, cutoff-time policy selection, retail tier-1 parity, concurrent worker locking and the Asia/Jakarta H-2 instant.
- Node contracts cover Edge action boundaries, finalizer ordering, UI provisional state and error mapping.
- Current Staging read-only inspection found 7 existing reseller orders; all 7 already have immutable price snapshots and none are legacy orders without snapshots. This means the migration's legacy backfill does not need to reconstruct provisional items for the current Staging dataset.
- Migration version `20261222183000` was confirmed absent from `supabase_migrations.schema_migrations` at review time. No hosted Staging migration has been applied by this PR.

## Explicit remaining gaps

- The Edge Function invokes due-order finalization when a reseller lists orders or creates a new order. An independent scheduled finalizer is not included yet; an idle reseller may see delayed finalization until a request triggers the worker.
- Dedicated post-cutoff payment-instruction issuance, payment proof, settlement allocation and Finance journal reconciliation are not included.
- Owner price policies are checked as authored by an active Platform Owner, but a separate persisted approval decision entity/history is not implemented.
- No authenticated reseller order, payment, settlement, Finance E6, P01–P09 or browser end-to-end acceptance is claimed.
- Do not deploy the migration or enable tenant/public routing release flags until exact-head replay, authenticated staging acceptance and reconciliation gates pass.

## Safety

No hosted Staging schema/data/Auth/Storage mutation is part of this PR. Production remains audit-only. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
