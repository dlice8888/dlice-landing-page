# Staging migration history repair baseline after #248

Date: 2026-12-10

## Approved target

The approved post-#248 reconciliation target is:

- Executable migration source files: **131**
- Remote applied migration history rows after repair: **130**
- Local-only pending source: **1** — `20261129133000_pos_single_cash_tender_allocation.sql`
- Remote-only history rows: **0**

## Why the target changed

PR #240 established 130 executable source files and a 129-row remote applied history target before the delivery-proof migration was applied. PR #248 added one legitimate migration, recorded in staging as `20261209182140_delivery_proof_private_bucket`. PR #249 then reconciled its source filename to that exact applied version without reapplying DDL.

Therefore the post-#248 target increases both executable sources and applied history by one: 131 sources, 130 applied, and one intentionally pending local-only source. The five known duplicate versions remain the only versions to mark reverted:

- `20261129172425`
- `20261129172429`
- `20261129172431`
- `20261208141450`
- `20261208144511`

## Execution constraints

The protected GitHub Actions workflow remains manual, requires the explicit `confirm_history_repair=true` input, requires the `staging` Environment, checks the exact staging URL/project ref, and runs Supabase CLI `migration repair --status reverted` only for the five versions above.

Do not edit `supabase_migrations.schema_migrations` directly. Do not run `migration up`, `db push`, DDL, production changes, or release-gate changes as part of this metadata-only repair.

## Completion evidence required

After workflow execution, independently verify with `supabase migration list` and the staging database that there are exactly 130 applied history rows, one local-only pending source, and zero remote-only versions. Capture the workflow run URL and final migration list as evidence.
