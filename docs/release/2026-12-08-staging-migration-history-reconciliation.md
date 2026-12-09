# Staging migration source/history reconciliation — 2026-12-09

**Scope:** Supabase staging project `higoadrzxnhzbbwhdbmh` only. Production is out of scope.

## Verified baseline

- Staging Git HEAD: `3a4feac6eeb9be1c7893e2fb297a8f77821b280e`.
- Supabase migration history: 134 rows.
- Repository migration source files: 136.
- Every applied history version has a source file; one source file has no staging history row and remains intentionally pending; an unapplied legacy staging fixture migration is archived and removed from the executable migration directory.
- Five pairs of migration source files have byte-identical SQL bodies, while both version IDs in each pair are recorded in the remote history. The later duplicate source files are removed from the migration directory and retained under `docs/migration-source-archive/20261208/` for provenance.

## Canonical sources and duplicate sources

Keep the earlier canonical source in each pair and remove the later duplicate source file. The blob SHA is identical within each pair.

| Keep canonical source | Remove duplicate source | Identical Git blob SHA |
| --- | --- | --- |
| `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` |
| `20261129171529_kds_ticket_item_tenant_scope.sql` | `20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` |
| `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | `20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` |
| `20261208141428_reseller_sales_order_aggregate.sql` | `20261208141450_reseller_sales_order_aggregate.sql` | `ad1b83fc8d3c1a8605cbc013a2bf4f1eac88ee74` |
| `20261208144423_public_checkout_owner_price_snapshot.sql` | `20261208144511_public_checkout_owner_price_snapshot.sql` | `b8fff9ba12cb1b25680d5541dd75e18fb7444597` |

The canonical versions above are already present in the staging migration ledger. Do not reapply their DDL. The archived copies are evidence only and must never be replayed by Supabase CLI.

## Official Supabase CLI history repair — staging only

Do not execute SQL against `supabase_migrations.schema_migrations`. After this source-cleanup PR is merged and independently accepted, use the official Supabase CLI against the verified staging project to mark only the duplicate version IDs as reverted:

```bash
supabase link --project-ref higoadrzxnhzbbwhdbmh
supabase migration list
supabase migration repair 20261129172425 20261129172429 20261129172431 20261208141450 20261208144511 --status reverted
supabase migration list
```

There is no `20261206143000` or `20261206160000` canonical source/version in the current repository or staging ledger. Do not attempt to mark either version applied. The canonical versions to retain are the five source versions listed in the table above.

This is a migration-history-only repair. Do not run `supabase db push`, reapply DDL, change application data, or make any production change as part of the repair.

## Intentionally pending source file

This source file has no corresponding staging history row. Keep it pending and review it separately; this PR does not authorize applying it:

- `20261129133000_pos_single_cash_tender_allocation.sql`

## Retired unapplied staging fixture migration

- `20261205150000_audited_branch_manager_sales_admin_activation.sql` has no staging history row and has never been applied.
- It is removed from `supabase/migrations/` and preserved byte-for-byte at `docs/migration-source-archive/20261208/20261205150000_audited_branch_manager_sales_admin_activation.sql`.
- This one-off activation migration contains legacy fixture-specific assumptions and is not part of the role/job-description provisioning workflow. Do not apply it or recreate its fixture behavior.

## Expected state after source cleanup and approved CLI repair

- 130 repository migration source files.
- 129 applied migration history rows.
- One source file intentionally pending with no staging history row.
- One retired, unapplied fixture migration preserved only in the archive.
- Five duplicate source files and one retired fixture migration are preserved in the migration-source archive, not in `supabase/migrations/`.
- No duplicate source files remain in the executable migration directory for the five logical migrations above.
- No duplicate applied history versions for those five logical migrations.
- Verify the result with `supabase migration list` and read-only database checks.

Do not run the CLI repair until the PR has passed exact-head disposable replay, independent review, and staging release acceptance. The repair does not authorize changing either release gate.


## Protected post-merge repair workflow

The repository now includes `.github/workflows/staging-migration-history-repair.yml`. It is a manual, staging-only GitHub Environment workflow that uses Supabase CLI 3.5.0 and the official `supabase migration repair` command to mark only the five duplicate remote history versions as reverted. It does not execute DDL, apply pending migrations, or change either release gate. The workflow refuses to run unless the reviewed source cleanup is present (130 source files), then verifies 129 remote history rows, one local-only pending source (`20261129133000`), and zero remote-only rows. It requires the protected `SUPABASE_ACCESS_TOKEN` and `STAGING_DB_PASSWORD` secrets in the GitHub `staging` Environment; the database password is passed to the CLI only through `SUPABASE_DB_PASSWORD` and is never printed in evidence. It has not been dispatched; independent review and merge of this PR must happen first.
