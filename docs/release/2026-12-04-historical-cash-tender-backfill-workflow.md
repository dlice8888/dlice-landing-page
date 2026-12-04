# Staging historical Cash backfill — controlled acceptance

Date: 2026-12-04  
Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only

## Accounting posting rule

The seven reviewed sales retain their original business dates (2026-10-25, 2026-10-27 and 2026-11-29). A Finance journal may be posted only when exactly one fiscal period covers that original business date and that period is OPEN. A null fiscal-period reference, a current-period substitution, an ambiguous period, or an automatically created/reopened period is not accepted by this workflow.

The protected GitHub Environment workflow requires an explicit `finance_periods_authorized=true` attestation from the operator acting under Finance Controller approval, and independently checks the actual fiscal-period rows before any mutation. It does not create, reopen, or change fiscal periods. If the approved historical periods do not exist or are closed, the workflow exits before the first tender write. Finance must first decide and provision the legally/accountingly correct period treatment through the approved Finance process.

## Mutation controls

- Manual `workflow_dispatch` only, from the exact `staging` branch.
- GitHub Environment `staging`; service-role key is read only from `STAGING_SUPABASE_SERVICE_ROLE_KEY`.
- Exact Supabase URL, fixed Tenant A / QA-DLICE-A / cashier, and seven transaction ID + code pairs.
- Explicit staging mutation confirmation and separate Finance-period authorization.
- Read-only preflight verifies all seven sales, one OPEN original-date fiscal period per sale, and the service-role-only historical snapshot RPC before invoking the mutator.
- Stable per-sale idempotency key: `historical-cash-v1-<sale UUID>`; stable repair reference.
- All writes use the existing atomic RPCs. The script verifies tender, immutable receipt, posted Finance journal, idempotency, audit, cash reconciliation snapshot and shift-close snapshot.
- Sanitized evidence is retained as a workflow artifact. No secrets or bearer tokens are written to logs or artifacts.

## Current verified blocker

The staging fiscal-period query returned zero matching periods for all three historical business dates. Therefore Finance authorization cannot truthfully be attested yet and the workflow must remain unrun until Finance provisions/approves the original-date OPEN period treatment. The snapshot migration `20261204170000_pos_historical_cash_shift_snapshot_atomic.sql` is present in source but was not in the applied migration history at the last inspection; its RPC preflight will also fail closed until the migration is applied through the approved staging migration path.

Production remains audit-only. This workflow does not dispatch itself, change production, or alter tenant-isolation release flags.
