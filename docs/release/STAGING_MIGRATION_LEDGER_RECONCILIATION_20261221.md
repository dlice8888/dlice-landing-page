# Staging Migration Ledger Reconciliation — 2026-12-21

## Scope
This note records a source-file naming reconciliation for the already-applied
`payment_attempt_supersession_guard` migration in the D’Lice Staging project.

## Observed state
- Hosted Staging migration ledger version: `20261220175123`.
- Hosted ledger migration name: `payment_attempt_supersession_guard`.
- The repository source had been named with a different timestamp prefix:
  `20261221103000_payment_attempt_supersession_guard.sql`.

## Change in PR #401
The SQL source is moved to
`supabase/migrations/20261220175123_payment_attempt_supersession_guard.sql`
so its filename matches the version recorded by the hosted migration ledger.
The SQL content is unchanged. This is a source/ledger naming correction only:
it must not be applied as a new migration and must not be replayed against
hosted Staging.

## Verification and safeguards
- The migration was applied to Staging only after disposable replay and pgTAP
  passed on the preceding exact source commit.
- Post-apply checks observed two no-proof stale attempts superseded, zero
  remaining stale no-proof pending attempts, and zero duplicate-paid orders.
- Three online transfer payments remain unmatched to settlement items and are
  not to be settled or journaled without independent bank evidence.
- Production remains audit-only.
- Tenant isolation and public tenant routing release gates remain closed.
- PR #401 must pass exact-HEAD disposable migration replay, quality checks,
  and source/ledger crosswalk before merge. Do not execute the SQL on Staging
  again as part of this filename-only change.
