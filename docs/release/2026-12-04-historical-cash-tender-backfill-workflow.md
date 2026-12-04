# Staging historical Cash backfill — controlled acceptance

Date: 2026-12-04  
Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only

## Accounting posting rule

The approved accounting treatment is **Prior-Period Adjustment**. Each sale keeps its original business date (2026-10-25, 2026-10-27 or 2026-11-29). The Finance journal must post on a separately authorized posting date into one explicitly identified OPEN adjustment period, and preserve the original business date, original-period reference, adjustment-period ID, posting date and Finance approval reference in immutable audit linkage. It must not silently substitute the current period, use a null `fiscal_period_id`, or create/reopen a fiscal period.

The existing `pos_backfill_historical_cash_tender_atomic` RPC is not yet adjustment-aware: it derives the journal date and period from the original sale date. Migration `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql` therefore hardens that legacy RPC to reject a missing period instead of writing a Finance journal with `fiscal_period_id = NULL`. This is a safety fix, not the final adjustment-posting implementation.

## Mutation controls

- Manual `workflow_dispatch` only, from the exact `staging` branch.
- GitHub Environment `staging`; service-role key is read only from `STAGING_SUPABASE_SERVICE_ROLE_KEY`.
- Exact Supabase URL, fixed Tenant A / QA-DLICE-A / cashier, and seven transaction ID + code pairs.
- Explicit staging mutation confirmation and separate Finance-period authorization.
- Read-only preflight verifies all seven sales, one OPEN original-date fiscal period per sale, and the service-role-only historical snapshot RPC before invoking the mutator.
- Stable per-sale idempotency key: `historical-cash-v1-<sale UUID>`; stable repair reference.
- All writes use the existing atomic RPCs. The script verifies tender, immutable receipt, posted Finance journal, idempotency, audit, cash reconciliation snapshot and shift-close snapshot.
- Sanitized evidence is retained as a workflow artifact. No secrets or bearer tokens are written to logs or artifacts.

## Current verified blocker

Staging has no OPEN fiscal period covering the seven original business dates, and the Finance approval query returned no approval request/decision for this adjustment. The `finance` approval policy currently requires `tenant_owner`; although the `finance_controller` job position exists, the dedicated Finance Controller approval contract for this adjustment has not yet been wired into the approval workflow. No approval reference, OPEN adjustment-period ID or authorized posting date has been supplied.

The workflow runner still checks for an OPEN period covering each original business date and invokes the legacy RPC. It is therefore intentionally **not runnable for the chosen Prior-Period Adjustment method** until an adjustment-aware, approval-bound RPC and matching runner preflight are implemented and tested. Do not dispatch this workflow or set the authorization input to true as a workaround.

Local verification on the isolated native Supabase stack: all 117 migrations replayed successfully; 28 pgTAP files / 1,815 assertions passed; 730 Node contract tests passed. These are local E3/code-contract results only. The new fail-closed migration has not been applied to staging. No staging or production data/schema was mutated.

Production remains audit-only. This workflow does not dispatch itself, change production, or alter tenant-isolation release flags.
