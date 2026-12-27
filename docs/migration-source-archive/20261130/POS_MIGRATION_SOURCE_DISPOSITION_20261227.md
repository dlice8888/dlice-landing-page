# POS migration source disposition — 2026-12-27

This file records the active POS migration sources and their byte-identical provenance copies. Files under this archive are evidence only; the active migrations are under `supabase/migrations`.

- `20261129133000_pos_single_cash_tender_allocation.sql`: applied Staging migration. The active file is restored byte-for-byte from the Staging source baseline. The corrected same-version draft is preserved as `20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql`; never rewrite an applied migration under the same version.
- `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql`: retired alias, not active.
- `20261129180000_pos_atomic_receipt_persistence.sql`: active forward migration in `supabase/migrations`; this archive copy is byte-identical provenance.
- `20261130121101_pos_hq_manual_payment_cross_tenant.sql`: active forward migration in `supabase/migrations`; this archive copy is byte-identical provenance. It installs audited HQ manual-payment RPCs and retires legacy POS Midtrans intent/Snap creation. The corresponding Edge actions remain blocked until the shared API E2E contract is completed.
- `20261130121103_pos_cash_tender_single_atomic_finalize.sql`: active forward migration in `supabase/migrations`; this archive copy is byte-identical provenance.
- Owner branch-assignment hardening `20261130121102` is owned by Domain 18 PR #306 and is deliberately not duplicated in POS PR #452.

POS Admin checkout remains cash-only until provider verification is certified; split tender remains disabled. The legacy `pos-midtrans-payment` endpoint returns HTTP 410. The separate verified Midtrans webhook remains available for historical events under service-role authorization.

No archived file is applied or executed by the master workflow. Active migrations require exact-head disposable replay and explicit Staging approval. No hosted Staging migration apply or history repair has been performed; production remains unchanged.
