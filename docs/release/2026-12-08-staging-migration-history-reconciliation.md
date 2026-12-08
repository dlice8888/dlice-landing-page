# Staging migration source/history reconciliation — 2026-12-08

**Scope:** staging project \`higoadrzxnhzbbwhdbmh\` only. Production is out of scope.

## Baseline

- Staging Git HEAD after PR #229: \`9c1755e4ddbd71aa649722287c36202d0628597a\`.
- PR #226, #228 and #229 are merged.
- Full disposable migration replay, CRM replay and all nine PR #229 workflow checks passed at integrated head \`b719df223504e3fabe071f898476d7852352f4c8\`.
- The public checkout snapshot migration is present in staging schema. Do not reapply it.

## Byte-identical duplicate source files removed by this PR

The following files were byte-identical to their retained canonical source files. SHA values are the identical Git blob SHA for each pair.

| Retained source | Removed duplicate source | Identical blob SHA |
| --- | --- | --- |
| \`20261129171431_pos_cash_tender_receipt_finance_finalization.sql\` | \`20261130102000_pos_cash_tender_receipt_finance_finalization.sql\` | \`8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5\` |
| \`20261129171529_kds_ticket_item_tenant_scope.sql\` | \`20261130102500_kds_ticket_item_tenant_scope.sql\` | \`89af45d083c8ab02fabac72734c47674b4fc2d2e\` |
| \`20261129172109_admin_profile_audited_security_definer_owner_guard.sql\` | \`20261130103000_admin_profile_audited_security_definer_owner_guard.sql\` | \`5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34\` |

## Remote history duplicates requiring official CLI repair

No SQL updates or deletes against \`supabase_migrations.schema_migrations\` are authorized. After this source-cleanup PR is merged, use Supabase CLI \`migration repair\` against the linked staging project only.

| Keep/canonical source version | Remote history versions to mark reverted |
| --- | --- |
| \`20261129171431\` | \`20261129172425\` |
| \`20261129171529\` | \`20261129172429\` |
| \`20261129172109\` | \`20261129172431\` |
| \`20261206143000\` (\`reseller_sales_order_aggregate\`) | \`20261208141428\`, \`20261208141450\` |
| \`20261206160000\` (\`public_checkout_owner_price_snapshot\`) | \`20261208144423\`, \`20261208144511\` |

The reseller aggregate and public checkout schema objects already exist. After removing the generated history versions above, record the original source versions as applied using the CLI. This is a history-only repair; do not rerun either DDL migration.

\`\`\`bash
supabase link --project-ref higoadrzxnhzbbwhdbmh
supabase migration list
supabase migration repair 20261129172425 20261129172429 20261129172431 20261208141428 20261208141450 20261208144423 20261208144511 --status reverted
supabase migration repair 20261206143000 20261206160000 --status applied
supabase migration list
\`\`\`

Verify the CLI is linked to \`higoadrzxnhzbbwhdbmh\` before running any repair command. Do not run \`supabase db push\` as part of this repair.

## Intentionally pending source files

These two source files have no corresponding staging history row and remain pending; this PR does not authorize applying or deleting them:

- \`20261129133000_pos_single_cash_tender_allocation.sql\`
- \`20261205150000_audited_branch_manager_sales_admin_activation.sql\`

Their disposition must be reviewed separately before any future \`db push\`.

## Expected reconciliation after CLI repair

- 131 source files after the three byte-identical duplicate files are removed.
- 129 distinct applied source versions in remote history.
- Two source files remain intentionally pending.
- No duplicate history rows for the five logical migrations listed above.
- Verify with \`supabase migration list\` and read-only SQL checks; never edit the history table directly.
