# Staging migration provenance reconciliation — 2026-12-06

## Snapshot

- Supabase staging project: `higoadrzxnhzbbwhdbmh`
- Staging branch head: `158ab9904a76479fc76f5d9aa30dd50623766014`
- Applied rows in `supabase_migrations.schema_migrations`: **122**
- Migration source files on staging branch: **118**

## Applied migrations whose exact source files were absent

The following applied source files are restored byte-for-byte from open PR #215 head `facaa8c566958dafb6a379c9ef141f9e8a8295c0`:

| Applied version | Source file | Purpose |
|---|---|---|
| `20261204171235` | `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql` | Prevent historical cash backfill from posting without a unique OPEN fiscal period |
| `20261204173137` | `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` | Controlled prior-period adjustment request, approval and posting |
| `20261204194610` | `20261204194610_enforce_historical_cash_materiality_at_posting.sql` | Enforce materiality at posting time |

This PR restores source provenance only. It does not re-run these migrations or mutate the staging database.

## Duplicate migration-history pairs requiring further review

Three pairs have two applied history versions but one timestamp-prefixed source file in the current repository:

| Earlier applied version/name | Later applied version/name | Current source file |
|---|---|---|
| `20261129171431 / pos_cash_tender_receipt_finance_finalization` | `20261129172425 / 20261130102000_pos_cash_tender_receipt_finance_finalization` | `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` |
| `20261129171529 / kds_ticket_item_tenant_scope` | `20261129172429 / 20261130102500_kds_ticket_item_tenant_scope` | `20261130102500_kds_ticket_item_tenant_scope.sql` |
| `20261129172109 / admin_profile_audited_security_definer_owner_guard` | `20261129172431 / 20261130103000_admin_profile_audited_security_definer_owner_guard` | `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` |

Do not assume that the SQL bodies are identical merely because the names correspond. The original applied source for the earlier version must be recovered or the duplicate application must be proven harmless from historical commit/artifact evidence. Do not delete or rewrite migration history rows.

## Source files not recorded as applied

These two files exist on staging but do not have matching applied migration names:

- `20261129133000_pos_single_cash_tender_allocation.sql`
- `20261205150000_audited_branch_manager_sales_admin_activation.sql`

They are deliberately not included in this provenance-only PR. Their status must be classified as pending, superseded, or intentionally unapplied before any migration replay.

## Release controls

- No SQL is executed against staging by this PR.
- No `supabase_migrations.schema_migrations` rows are inserted, updated or deleted.
- No production database, secret, environment variable, deployment, or Edge Function is changed.
- Migration replay remains gated on resolution of the duplicate pairs and disposition of the two unapplied source files.
