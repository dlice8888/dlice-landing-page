# Historical Cash Finance approval gate — 2026-12-05

## Scope

Migration: `supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql`

This migration replaces the legacy service-role-callable historical Cash tender repair path with a Finance-approval-gated atomic RPC for the seven previously audited QA-DLICE-A cash sales (7 × Rp100 = Rp700).

The new path validates the original paid Cash sale, closed-shift cash evidence, absence of pending sales, exactly one KDS ticket and two source stock movements, tenant and branch scope, active Finance Controller identity and branch assignment, the approved Finance request and a decision tied to the request source version, the exact OPEN fiscal period, the approved posting date, idempotency, and source uniqueness. Idempotent replay is resolved before mutable approval/period checks, so a retry after period close returns the original committed result. Tender, immutable receipt, Finance journal, idempotency, and audit events are written atomically.

## Security controls

- The legacy `pos_backfill_historical_cash_tender_atomic` RPC is revoked from `PUBLIC`, `anon`, `authenticated`, and `service_role`.
- The new `pos_backfill_historical_cash_tender_approved_atomic` RPC is executable only by `service_role`; its body independently requires the service-role JWT claim.
- No direct client grant is added.
- Finance Controller approval is separate from cashier acceptance; the special historical-cash request overrides the broader tenant Finance policy role, requires an active branch-assigned Finance Controller with sufficient approval limit before request creation, disables self-approval, and uses the existing claim/decision flow for expiry and source-version checks.
- Original sale business dates remain source evidence; Finance posting uses only the explicitly approved posting date and OPEN period.
- Production remains audit-only. No production migration, secret, data, or deployment change is part of this PR.

## Staging acceptance prerequisites

The four prior historical-cash migrations are present in staging, but the new approval-gate migration is a candidate change and has not been applied by this PR. The candidate adds a separate staging-only request operation that writes only seven Finance approval requests; posting remains a second, independent operation.

Staging currently has:
- 0 fiscal periods and 0 OPEN fiscal periods.
- 0 active `finance_controller` tenant memberships.
- 0 Finance approval requests for this repair.
- 0 prior-period adjustment rows.

Therefore no staging approval request, approval decision, posting, tender/receipt backfill, or Finance journal write is authorized or claimed. The request-only workflow must be explicitly dispatched after the migration is accepted; the Finance Controller must then claim and decide each request in the existing approval inbox. Do not dispatch the Finance adjustment operation until the migration is accepted and applied through the approved staging process, an authorized Finance Controller with sufficient approval limit exists, the exact OPEN period and posting date are authorized, and seven independent approval decisions are recorded.

## Validation status

- Exact-head Free quality checks: PASS.
- Disposable canonical migration replay and pgTAP: PASS — 28 SQL test files, 1,831 assertions/tests, `Result: PASS`.
- CRM disposable database replay: PASS — all 20 canonical CRM tables verified; segmentation RPC ACL verified; 28 SQL test files and 1,831 assertions/tests passed.
- Feature acceptance and Midtrans provider contracts: PASS.
- Staging Kitchen/KDS offline contract tests: PASS.
- Vercel preview deployment for exact commit `a0679e1ef37f92a608bf1b5ec661a50fb1b95828` is READY. Preview is SSO-protected; no authenticated browser workflow or staging runtime acceptance is claimed.
- Cashier access and POS E6 staging runtime: not executed by this PR.
- Historical Finance posting and reconciliation E6: BLOCKED by the staging prerequisites above.

A successful disposable replay is not staging acceptance. No merge, staging posting, E6 claim, tenant-isolation release, or production release is authorized by this document.
