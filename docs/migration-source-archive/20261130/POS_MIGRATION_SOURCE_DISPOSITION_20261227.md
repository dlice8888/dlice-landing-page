# POS migration source disposition — 2026-12-27

This archive preserves candidate SQL and tests from omnibus PRs #481/#482. Files under this folder are evidence only; only migrations under `supabase/migrations` are executable by Supabase CLI.

## Current Staging source of truth

- `20261129133000_pos_single_cash_tender_allocation.sql`: applied Staging migration. The active file is byte-identical to the Staging source baseline. The corrected same-version draft is preserved as `20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql`; never rewrite an applied migration under the same version.
- `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql`: retired duplicate timestamp alias; not active.
- `20261129180000_pos_atomic_receipt_persistence.sql`: unapproved forward candidate; archived only, not active.
- `20261130121101_pos_hq_manual_payment_cross_tenant.sql`: unapproved forward candidate; archived only, not active. It expands HQ manual payment to Standard and Reseller. Current Staging policy remains Reseller-only and no manual-payment Edge actions are exposed.
- `20261130121103_pos_cash_tender_single_atomic_finalize.sql`: intermediate forward candidate; archived only, not active. The later DLC-HQ capacity migration is the canonical current definition of the POS sale/tender workflow.
- Owner branch-assignment hardening `20261130121102` is preserved and reconciled separately by Domain 15 follow-up PR #502; it is not a POS migration.
- OIDC machine-session audit migration `20261216005000` is archived under Domain 16 PR #500; it remains non-active until the master workflow has a dedicated consumer and the broker is approved.

## Tests and runtime fixtures

The Standard+Reseller HQ manual-payment pgTAP/runtime fixtures and old checkout-policy Node tests are preserved under `tests/` in this archive. They are not executed by the active disposable replay because they validate an unapproved expansion beyond the current Reseller-only policy.

## Current POS behavior

POS cashier checkout remains cash-only until provider verification is certified. Manual bank transfer and static QRIS remain Reseller-only through the trusted server-side policy resolver. Split tender remains blocked in the browser/Edge checkout path. Refund creation validates the canonical Executive approval ID and positive approval version returned by the atomic refund RPC.

PR #497 carries the retired Midtrans payment-creation endpoint and its 410 response test; this retirement is pending its exact-head CI and merge. The separate signed Midtrans webhook is retained for verified historical provider events only.

## Provenance and safety

No archived file is applied or executed by the master workflow. Active migrations require exact-head disposable replay, protected read-only acceptance and explicit Staging approval. No hosted Staging migration apply or history repair has been performed; Production remains unchanged.
