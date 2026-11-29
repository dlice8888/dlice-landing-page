# PR #171 POS replay remediation — 2026-11-29

## Scope

This branch is a staging-targeted source correction stack. It does not apply migrations to shared staging and does not merge or release.

## Source corrections

- `supabase/migrations/20261128103000_pos_shift_cash_workflow.sql` now uses a named dollar-quote delimiter around `pos_actor_can_access_branch`, avoiding PostgreSQL SQLSTATE 42601 at the function body.
- `tests/contracts/order-management-sql-draft.test.mjs` now asserts the live helper signature `(p_actor_user_id, p_tenant_id, p_branch_id)`.

## Validation target

The parent source candidate before this validation note was `09dcf8a8e437cd74b9a1337e09f213b057957338`. The new commit containing this note is intended to trigger exact-head validation for:

1. Free Quality Checks.
2. Disposable local Supabase migration replay, including all migration files and pgTAP.
3. CRM disposable replay.

The exact resulting head SHA and workflow conclusions must be read from GitHub Actions; this document does not presume a PASS.

## Current staging boundary

Read-only staging inspection reports 82 applied migrations through `20261129104925` and RLS enabled on 204/204 public tables. The PR-only POS cash tender and immutable receipt changes are not applied to shared staging. Existing POS sales have no tender/receipt/cash-ledger rows, so no E6 reconciliation is claimed.

No production or shared staging mutation, secret/environment change, merge, deployment, auto-merge, force push, or release-flag change is performed. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain closed.
