# Staging historical Cash backfill — controlled acceptance

Date: 2026-12-04
Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only

## Accounting posting rule

The approved treatment is **Prior-Period Adjustment**. Every sale retains its original `business_date` (2026-10-25, 2026-10-27 or 2026-11-29). Its Finance journal posts on a separately authorized `posting_date` into an explicitly identified OPEN adjustment period. The adjustment record, immutable receipt and audit event retain the original business date, original-period reference (including an explicit no-original-period marker where applicable), adjustment-period ID, posting date, approval request ID and decision ID. The workflow never silently substitutes the current period, writes a null `fiscal_period_id`, or creates/reopens a fiscal period.

The legacy `pos_backfill_historical_cash_tender_atomic` RPC is fail-closed by migration `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql`. It cannot create a Finance journal without a fiscal-period reference.

## Implemented adjustment path

Migration `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` adds:

- A tenant/branch-scoped `finance_prior_period_adjustments` ledger with RLS + FORCE RLS and service-role-only access.
- A separate `finance_prior_period_adjustment` approval category requiring `finance_controller` and prohibiting self-approval; existing refund Finance policy remains unchanged.
- Approval enqueue/decision support for the adjustment source, with source-version locking and the existing immutable decision/audit ledger.
- `submit_finance_prior_period_adjustment(...)`, which validates the sale's eligibility, cashier/branch scope, closed-shift cash count, one paid sale, sale items and OPEN adjustment period before creating the approval request; retries with the same request payload return the existing request safely.
- A separate manual `staging-historical-cash-adjustment-submit` workflow, which preflights all seven sales and submits approval requests only after an exact OPEN period ID, posting date and explicit Finance submission authorization are provided.
- `pos_backfill_historical_cash_adjustment_atomic(...)`, which requires the exact approved request + immutable decision, revalidates the current Finance Controller role and cashier/branch scope, rechecks closed-shift cash evidence and OPEN period/date, then atomically writes tender, immutable receipt, Finance journal, idempotency response, adjustment state and audit event.

Finance Controller authorization is not inferred from a job-position label alone. The approver must have active tenant membership, an active Finance Controller tenant role or branch assignment, sufficient `approval_limit_idr`, and be distinct from the submitting cashier.

## Mutation controls

- Manual `workflow_dispatch` only, from the exact `staging` branch and protected GitHub Environment `staging`.
- Exact staging URL, fixed Tenant A / QA-DLICE-A / cashier, and seven transaction ID + code pairs.
- Separate staging mutation and Finance adjustment authorization inputs.
- Read-only preflight requires all seven adjustment records, approved requests, immutable approve decisions, active Finance Controller role/tenant membership, sufficient approval limits, and valid adjustment periods before importing the mutator.
- Stable per-sale idempotency key: `historical-cash-adjustment-v1-<sale UUID>`.
- The mutator calls only the adjustment-aware posting RPC, verifies tender/receipt/Finance/approval/audit evidence, then reconstructs historical cash reconciliation snapshots. It does not close shifts or change cash counts.
- Sanitized evidence is retained as a workflow artifact. No secrets or bearer tokens are written to logs or artifacts.

## Current verified blocker

Staging currently has **zero OPEN fiscal periods**, no Finance Controller approval requests/decisions for these seven adjustments, and no active Finance Controller membership/branch assignment for Tenant A / QA-DLICE-A. The new adjustment migration is not applied to staging. Consequently, the request RPC cannot create approval requests until an authorized OPEN adjustment period and posting date exist; the posting workflow will fail closed until the Finance Controller has approved all seven records.

Do not dispatch either mutation path, fabricate an approval reference, create/reopen a period, or change Finance Controller membership/permissions to bypass these gates. The required Finance Controller assignment and approval limit must be authorized through the existing access-control process.

## Local verification

On the isolated native Supabase stack (CLI 3.5.0): all 119 migrations replay successfully; 29 pgTAP files / 1,830 assertions pass; 732 Node contract tests pass; local database advisors report no issues. These are local E3/code-contract results only. No staging or production schema/data was mutated, and no Cashier E6, tenant-isolation P01–P09, or production release is claimed.

Production remains audit-only. This workflow does not dispatch itself or alter tenant-isolation release flags.
