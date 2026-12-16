# Finance owner-domain port — historical Cash approval-bound adjustment

Date: 2026-12-16

## Port identity
- Target owner domain: 11 — Finance & Accounting (canonical issue #332).
- Target branch: `domain/finance-accounting-owner-20261216`.
- Base: staging commit `41dc101d5217ba6f4c758f031bbd214ac9cc390c`.
- Source PR: #215, branch `fix/staging-historical-cash-backfill-workflow-20261204`, head `dbabbfbb8d126d074737e61923cc5807eadcece5`.
- Source migration: `20261205120000_harden_historical_cash_backfill_source_evidence.sql`.
- Source blob SHA: `096ff7715546cf97e3442e4dfd0def1b259524a8`.
- Ported forward-only migration: `20261216100000_harden_historical_cash_backfill_source_evidence.sql`.
- Tests ported: `finance_prior_period_adjustment_approval_posting.test.sql` and `pos_historical_cash_backfill_fail_closed.test.sql`.

## Dependency and provenance checks
- Staging currently has 157 applied migrations, latest `20261215190335`.
- Prerequisites `20261204171235`, `20261204173137`, and `20261204194610` are already present in staging migration history and source.
- The staging schema contains `finance_prior_period_adjustments` and the prior-period approval RPCs.
- The new migration is assigned a timestamp later than the staging baseline. It is not a rewrite or replay of an applied migration and does not edit `schema_migrations`.
- Source migration versions `20261205100000`, `20261205120000`, `20261205130000`, `20261205165400`, `20261205173000`, and `20261205174500` are not applied in staging at the time of this port. This port includes only the selected historical Cash adjustment source; procurement and default-privilege deltas remain separate domain/security work.

## Conflicting source implementation decision
- PR #216 adds a parallel `pos_backfill_historical_cash_tender_approved_atomic` pathway using a direct Finance Controller approval reference.
- PR #215's selected source adds `pos_backfill_historical_cash_adjustment_atomic`, bound to the existing prior-period adjustment ledger, approval request and decision rows, current Finance Controller role/limit, materiality evidence, all-seven aggregate gate, open adjustment period, idempotency and audit event.
- These are competing posting contracts for the same seven historical Cash sales. The #216 RPC is intentionally not ported into this owner-domain branch to avoid shipping two privileged historical posting pathways. PR #216 remains source evidence until the canonical contract is reviewed; its branch is not mergeable against current staging (59 commits ahead / 618 behind at inspection).

## Staging source-data reconciliation (read-only)
- Paid Cash sales: 37.
- Incomplete historical paid Cash sales: 7.
- The seven incomplete sales exactly match the source allowlist in the selected migration; each is Rp100 (aggregate Rp700).
- Each of the seven has one KDS ticket, two legacy stock movement rows and one sale item; each currently has zero tender, receipt and source Finance journal.
- No tender, receipt, journal, adjustment or approval rows were written during this port.
- No historical sale is eligible for posting until a Finance Controller-approved adjustment, verified decision, approval limit, and OPEN adjustment period are present. No automatic backfill is authorized.

## Acceptance still required
1. Exact-head CI on this branch, including disposable migration replay and both SQL contract tests.
2. Human review of the forward-only migration and privileged RPC.
3. P01–P09 tenant/branch and service-role boundary probes where applicable.
4. Merge to staging only after all required checks and review pass.
5. Apply migration to staging only through approved migration workflow and verify migration-source parity.
6. Authenticated E6 for the approval workflow; do not post the seven historical sales as part of E6 without Finance Controller authorization and an OPEN fiscal period.

## Explicit non-claims
This port is a draft implementation candidate. It is not merged, not applied to staging, does not constitute Finance approval, and does not mark the seven transactions reconciled.
