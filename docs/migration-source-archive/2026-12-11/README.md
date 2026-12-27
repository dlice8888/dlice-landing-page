# Migration source disposition — 2026-12-11

This archive preserves the original source blobs from the controlled cash/procurement port. Archived SQL is provenance only: it is not under `supabase/migrations`, is not part of the active migration count, and must not be applied.

| Original source version | Disposition | Canonical Staging source |
|---|---|---|
| `20261205100000` historical Cash Finance approval gate | Ported with forward-only version; original retained here | `20261211220300_pos_historical_cash_finance_approval_gate.sql` |
| `20261205120000` historical cash backfill source-evidence adjustment path | Explicitly excluded as a parallel `finance_prior_period_adjustments` approval path; archive only | None |
| `20261205130000` default table/sequence client-privilege revocation | Superseded by the consolidated forward migration; archive only | `20261216193020_admin_default_table_sequence_acl_hardening.sql` |
| `20261205165400` supplier invoice intake | Ported with forward-only version; original retained here | `20261211220000_procurement_supplier_invoice_intake.sql` |
| `20261205173000` supplier three-way AP | Ported with reviewed SoD and quantity hardening; original retained here | `20261211220100_procurement_supplier_three_way_ap.sql` |
| `20261205174500` supplier payment settlement | Ported with forward-only version; original retained here | `20261211220200_procurement_supplier_payment_settlement.sql` |

The historical PO-approval candidate `20261205151704` was intentionally not ported because the equivalent PO-approval migration is already applied as `20261206063012`. Do not create a duplicate migration for it.

The original `MIGRATION_PORT_RECONCILIATION_2026-12-11.md` is retained alongside these source blobs for provenance. The old standalone `staging-apply-approved-migrations.yml` workflow is intentionally not restored; its approved migration gate is owned by the single `.github/workflows/dlice-master-staging-acceptance.yml` workflow.

## Safety state

- No hosted migration was applied during this reconciliation.
- The Staging migration history remains read-only evidence; the current source-only set is tracked separately from this archive.
- Do not run the archived `20261205120000` path: it is a distinct approval model and is not the canonical historical cash backfill.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until protected probes and authenticated E6 are actually PASS.
