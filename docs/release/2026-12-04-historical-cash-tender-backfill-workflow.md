# Staging historical Cash backfill — controlled acceptance

Date: 2026-12-05
Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only

## Accounting posting rule

The operational treatment selected for the seven audited Cash sales is **Prior-Period Adjustment**, subject to the materiality gate below. Every sale retains its original `business_date` (2026-10-25, 2026-10-27 or 2026-11-29). Its Finance journal posts on a separately authorized `posting_date` into an explicitly identified OPEN adjustment period. The adjustment record, immutable receipt and audit event retain the original business date, original-period reference (including an explicit no-original-period marker where applicable), adjustment-period ID, posting date, approval request ID and decision ID. The workflow never silently substitutes the current period, writes a null `fiscal_period_id`, or creates/reopens a fiscal period.

**Accounting-standard boundary:** under Indonesian SAK PSAK 208 (which supersedes the former PSAK 25 numbering) and its IAS 8 basis, material prior-period errors are corrected retrospectively in the first financial statements authorised for issue after discovery, by restating comparative amounts or, where applicable, opening balances. This workflow is not a retrospective financial-statement restatement engine. It may post only after the Finance Controller documents that the aggregate seven-sale error is immaterial under the entity's approved quantitative and qualitative materiality policy. If the error is material, the Finance Controller must reject this posting route and use a separately controlled restatement process. The decision record must state:

- `AGGREGATE_AMOUNT_IDR=700`
- `MATERIALITY=IMMATERIAL`
- `FINANCIAL_STATEMENTS_ISSUED=YES` or `NO`
- `TREATMENT=ADJUSTMENT_PERIOD_POSTING`
- `MATERIALITY_BASIS=<substantive quantitative and qualitative assessment>`

The posting preflight refuses any missing or non-conforming assessment. The basis must explain why the combined amount is immaterial against the approved entity policy and relevant qualitative factors; treating each Rp100 sale separately is not sufficient. If the Controller cannot substantiate immateriality, no journal is posted.

The existing posting convention is a balanced two-sided entry: Debit `Cash on Hand`, Credit `Sales Revenue`, for the verified sale total. It is created once only after confirming that no tender, receipt, or Finance journal already exists for the sale. The `POSADJ-` reference and description explicitly identify the correction and original business date. This is a ledger/subledger repair for an immaterial omission, not permission to recognise a duplicate sale or to misclassify a material error as current-period revenue.

The legacy `pos_backfill_historical_cash_tender_atomic` RPC is fail-closed by migration `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql`. It cannot create a Finance journal without a fiscal-period reference.

## Implemented adjustment path

Migration `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql` adds:

- A tenant/branch-scoped `finance_prior_period_adjustments` ledger with RLS + FORCE RLS and service-role-only access.
- A separate `finance_prior_period_adjustment` approval category requiring `finance_controller` and prohibiting self-approval; existing refund Finance policy remains unchanged.
- Approval enqueue/decision support for the adjustment source, with source-version locking and the existing immutable decision/audit ledger.
- `submit_finance_prior_period_adjustment(...)`, which validates the sale's eligibility, cashier/branch scope, closed-shift cash count, one paid sale, sale items and OPEN adjustment period before creating the approval request; retries with the same request payload return the existing request safely.
- A separate manual `staging-historical-cash-adjustment-submit` workflow, which preflights all seven sales and submits approval requests only after an exact OPEN period ID, posting date and explicit Finance submission authorization are provided.
- `pos_backfill_historical_cash_adjustment_atomic(...)`, which requires the exact approved request + immutable decision, revalidates the current Finance Controller role and cashier/branch scope, rechecks closed-shift cash evidence and OPEN period/date, then atomically writes tender, immutable receipt, Finance journal, idempotency response, adjustment state and audit event.

Finance Controller authorization is not inferred from a job-position label alone. The approver must have active tenant membership, an active Finance Controller tenant role or branch assignment, sufficient `approval_limit_idr`, and be distinct from the submitting cashier. Approval rationale is immutable and checked again by the posting preflight.

## Mutation controls

- Manual `workflow_dispatch` only, from the exact `staging` branch and protected GitHub Environment `staging`.
- Exact staging URL, fixed Tenant A / QA-DLICE-A / cashier, and seven transaction ID + code pairs.
- Separate staging mutation and Finance adjustment authorization inputs.
- Read-only preflight requires all seven adjustment records, approved requests, immutable approve decisions, an aggregate immateriality assessment, active Finance Controller role/tenant membership, sufficient approval limits, and valid adjustment periods before importing the mutator.
- Stable per-sale idempotency key: `historical-cash-adjustment-v1-<sale UUID>`.
- The mutator calls only the adjustment-aware posting RPC, verifies tender/receipt/Finance/approval/audit evidence, then reconstructs historical cash reconciliation snapshots. It does not close shifts or change cash counts.
- Sanitized evidence is retained as a workflow artifact. No secrets or bearer tokens are written to logs or artifacts.

## Current verified blocker

Staging snapshot verified 2026-12-05:
- 122 migration records are applied, including `20261204171235`, `20261204173137`, and `20261204194610`.
- `finance_prior_period_adjustments` exists with RLS and FORCE RLS enabled; it currently has 0 rows.
- Fiscal periods: 0; OPEN fiscal periods: 0.
- Active Tenant A Finance Controller memberships: 0.
- Finance approval requests for the seven adjustments: 0.
- The seven audited cash sales remain missing tender, receipt and Finance journal evidence; aggregate value Rp700.
- The legacy `pos_backfill_historical_cash_tender_atomic` RPC remains EXECUTE-granted to `service_role` in current staging. Do not call it; the candidate forward migration revokes it from all API roles.
- New forward migration `20261205120000_harden_historical_cash_backfill_source_evidence.sql` is candidate-only and has not been applied to staging. It adds database-enforced rejection of pending sales and requires exactly one KDS ticket and two source stock movements before posting.

The previously applied Finance adjustment and materiality migrations are already present in staging; the earlier statement that the adjustment ledger migration was not applied is superseded by this live snapshot. The request workflow still cannot proceed because there is no OPEN period, no authorized posting date, no Finance Controller assignment/approval limit, and no approved requests.

Do not dispatch either mutation path, fabricate an approval reference, create/reopen a period, or change Finance Controller membership/permissions to bypass these gates. The required Finance Controller assignment and approval limit must be authorized through the existing access-control process.

## Local verification

On the isolated native Supabase stack (CLI 3.5.0): all 119 migrations replay successfully; 29 pgTAP files / 1,830 assertions pass; 734 Node contract tests pass; local database advisors report no issues. These are local E3/code-contract results only. No staging or production schema/data was mutated, and no Cashier E6, tenant-isolation P01–P09, or production release is claimed.

## Accounting references

- Ikatan Akuntan Indonesia, [Buletin Implementasi Volume 6 — Panduan untuk Memilih dan Menerapkan Kebijakan Akuntansi (PSAK 208)](https://web.iaiglobal.or.id/Berita-IAI/detail/buletin_implementasi_volume_6), 20 August 2025.
- IFRS Foundation, [IAS 8 — Accounting Policies, Changes in Accounting Estimates and Errors](https://www.ifrs.org/issued-standards/list-of-standards/ias-8-basis-of-preparation-of-financial-statements/).

Production remains audit-only. This workflow does not dispatch itself or alter tenant-isolation release flags.
