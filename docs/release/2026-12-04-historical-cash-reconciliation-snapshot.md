# Historical cash reconciliation snapshot reconstruction

Date: 2026-12-04  
Target: D'Lice staging only  
Migration: `20261204170000_pos_historical_cash_shift_snapshot_atomic.sql`

## Scope

This release adds a service-role-only RPC that reconstructs one immutable cash-reconciliation snapshot for each of the seven reviewed historical QA-DLICE-A cash sales. It does not change the original closed shift, sale, tender, receipt, stock movement, KDS, or Finance records.

The RPC is restricted to the exact seven reviewed sale UUIDs, the approved QA-DLICE-A branch, and the staging tenant. It verifies the closed-shift cash ledger, tender/receipt/posted Finance evidence, KDS ticket, stock movements, absence of pending payments, and zero cash variance before writing a snapshot and audit event. An advisory transaction lock and existing-snapshot check make retries idempotent.

## Migration and release controls

- Forward-only migration; do not rewrite or bulk-apply prior migration history.
- Apply only through the approved staging migration workflow after exact-head CI and disposable replay pass.
- The historical tender acceptance invokes the snapshot RPC only after all seven tender/receipt/Finance backfills have been verified.
- The workflow remains staging-only and requires `confirm_staging_mutations=true`.
- Production is audit-only; no production migration, data, secret, or deployment changes are authorized.

## Evidence limitations

The reconstructed snapshot records the Finance journal's `fiscal_period_id`. The reviewed historical business dates currently have no matching fiscal period, so a null fiscal-period reference remains an accounting provenance gap. This change does not invent or open fiscal periods and does not by itself establish complete Finance E6 acceptance.
