# Reseller payment lifecycle — Domain 11 implementation record

Date: 2026-12-26
Canonical owner: Issue #332 — Finance & Accounting
Source lineage: PR #473 base implementation + PR #474 final migration/atomic Finance correction.
Staging base: `85ff1fa1006483306746911fd4c22f1d052fa5df`

## Ported vertical slice
- Migration `20261223160000_reseller_payment_lifecycle_settlement_finance.sql`.
- Reseller payment submission/listing and Finance decision/settlement Edge actions in `supabase/functions/dlice-orders/index.ts`.
- Owner/Finance action permission map and branch/tenant permission helpers.
- Atomic reseller Finance COA mapping via `reseller_set_finance_account_mapping_atomic`; no direct browser-authorized upsert.
- Dedicated payment ledger, idempotency, approval, settlement and journal reconciliation contracts.
- Local-only reseller payment lifecycle runtime scenario; it requires the disposable local Supabase confirmation and loopback URL.

## Provenance
- Final migration source PR #474 blob: `bd81e5a8b34e76c90b207e5dcab3ef22b7e77534`.
- Final Edge Function source PR #474 blob: `893684186a86364adf2eee9c13611d8c53c06def`.
- Edge Function was reconstructed by applying all 7 PR #473 hunks and the 1 final PR #474 hunk to the Staging base. The resulting Git blob matches the PR #474 source blob byte-for-byte.
- PR #473 supplied the reseller payment API surface; PR #474 supplies the final atomic Finance mapping correction and migration. They are one dependency chain, not duplicate implementations.

## Dependency and safety boundary
- This migration depends on the reseller sales-order schema already present in the 180-version Staging applied ledger.
- The subsequent POD/revenue-recognition migration `20261224120000` belongs to Domain 09 and depends on this payment lifecycle schema. Apply order is therefore 11 before 09.
- The remote Staging ledger previously showed this version as source-only/pending. This PR restores source provenance; it does not authorize hosted apply.
- All release gates remain closed. No hosted migration, Auth, business transaction, or Production mutation is performed by this PR.
