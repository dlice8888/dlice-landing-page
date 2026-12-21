# PR inventory manifest #1–#405 — 2026-12-21

Repository: `dlice8888/dlice-landing-page`  
Staging HEAD audited: `f676c085ee0b3c95c0e3f7e0dab5990c629fc356`  
Source: GitHub REST pull-request collection, `state=all`, pages of 100, filtered to PR numbers ≤405.

## Inventory totals

- Actual PR records returned: **384**
- Merged: **238**
- Open: **45**
- Closed-unmerged: **101**
- Missing numeric slots in #1–#405: **21** (absence from PR collection is not evidence that a PR existed).

The CSV is a metadata manifest (title, base/head refs and SHAs, file/change counts, dates, and triage class). It is not proof that every function is connected end-to-end. A complete functional decision still requires changed-file provenance, semantic diff review, dependency mapping, migration/RLS/API/UI/test/runtime trace, and exact-head evidence.

## Disposition rules

- `MERGED_REPLACEMENT_OR_INTEGRATION_REVIEW_REQUIRED`: merged state is recorded, but does not alone certify full workflow E2E.
- `OPEN_KEEP_UNTIL_SEMANTIC_REVIEW`: retain open until dependency and exact-head test review.
- `CLOSED_UNMERGED_SUPERSEDED_CANDIDATE`: prior audit has a proposed replacement; verify replacement commit and tests before treating as final.
- `CLOSED_UNMERGED_REVIEW_REQUIRED`: do not reopen or close without semantic review.

No mass reopen/close is performed. The already verified superseded candidates remain subject to the replacement evidence and detailed disposition in the existing audit addendum.

## Known live release facts

- P01–P09 pass on exact Staging HEAD `f676c085...` (run 50666491964).
- Cross-module O2C/Finance responses HTTP 423 mean release-gate BLOCKED, not role-authorization PASS.
- Cashier POS E6 and Reseller E6 have no authenticated E6 run on this HEAD.
- Production remains audit-only.

## Read-only reconciliation refresh — 2026-12-21

### Migration source/history

- SQL migration source files at Staging HEAD: **174**.
- Hosted Staging applied migration records: **174**.
- Source-only versions: **0**.
- Applied-only versions: **0**.
- Duplicate source prefixes: **0**.
- Duplicate applied versions: **0**.
- First/last versions match: `20261017183506` through `20261220175123`.

This is exact version-prefix parity. It does not substitute for full disposable replay or prove that every migration's behavior is correct.

### Online order payment reconciliation

Three active legacy online bank-transfer payments are persisted as paid, each Rp220.000 (Rp660.000 total). Two earlier attempts (orders #1 and #2) are explicitly marked `superseded` and have no proof; they must not be double-counted. All three active paid records have a stored private proof object and verification metadata. The three objects have identical ETag metadata; file existence is verified, but the image contents and corresponding bank credits have not been independently authenticated.

All three payments lack a linked `payment_settlement_items` row and a payment-sourced or order-sourced Finance journal entry. Their orders have `receipt_version=1` but no `receipt_snapshot`, no confirmed receipt version, no branch assignment, and `fulfillment_status=unassigned`. No order-linked production/Finished Goods chain or POS shift-close relation can be established. Do not synthesize receipt, settlement, production, Finished Goods, or journal records. Keep them as reconciliation exceptions until the bank statement/provider source and proof contents are matched.

### Seven historical POS QA sales

The `POS-QA-DLICE-A` cohort contains 11 sales. Seven incomplete legacy rows are paid at Rp100 each and their shifts are marked closed; each has zero linked tender, immutable receipt, matching Finance journal, Finished Goods movement, cash-reconciliation snapshot, shift-close snapshot, or shift cash movement. Four later rows are also paid at Rp100 and have one tender, receipt, Finance journal, and shift-close snapshot each, but all four still lack Finished Goods movement.

**Disposition: RETAIN all 11 as historical QA/audit evidence; DO NOT hard-delete or treat as full E6.** The seven incomplete rows are incomplete fixtures; the four later rows are partial POS/Finance/shift-close evidence but still fail the Finished Goods leg. The existing E6 fixture cleanup workflow is an Auth-account cleanup procedure, not a POS sale/ledger cleanup procedure. A future cleanup must use an explicit, audited reversal/fixture procedure that preserves the original sale and closed-shift history. No such sale cleanup was run.

There are also 119 separate `POS-QA-RESELLER-E6` sales in the staging QA cohort (96 paid, 23 unpaid). They are outside the seven historical POS-QA-DLICE-A rows and require their own transaction/shift reconciliation before any cleanup decision.

### Approved product and E6 preflight

- Product `A` exists at Rp10.000 but is inactive.
- Staging currently has 5 product rows (3 active), only 1 tenant catalog mapping row (inactive), and 0 customer price policies.
- Product `A` has no active tenant catalog mapping, Owner approval/publish metadata, or customer price policy. The other active products are not published in the tenant catalog either; the reseller catalog currently has no active product/tier to select.

Staging has 5 product rows (3 globally active), only 1 tenant catalog mapping (a QA-only fixture mapping in tenant `dlice-default`, inactive and `pending_approval`), 0 customer price policies, 0 approved tenant recipe scopes, and 0 tenant Finished Goods policies. The Reseller tenant's active `Es Buah Premium` product has no reseller catalog mapping or active quantity tier. The only recipe row is active but has no approved tenant scope.

Therefore the approved product prerequisite is **NOT MET**. Do not activate, publish, or invent a reseller tier through direct SQL. Cashier POS E6 and Reseller E6 remain blocked until the Owner workflow explicitly activates the product and saves the required effective buyer/reseller price policies. Reseller E6 additionally requires its fixture-readiness gate.

The Reseller transaction tables `reseller_sales_orders`, `reseller_sales_order_items`, `reseller_order_events`, `reseller_order_approvals`, `reseller_order_price_snapshots`, and `reseller_order_idempotency` currently contain zero rows; 34 `reseller_payment_instructions` are payment-instruction master records, not sales orders. The separate `POS-QA-RESELLER-E6` POS cohort has 119 sales (96 paid, 23 pending), zero Finished Goods movements, and zero shift-close snapshots.

The workflow named `reseller-e6-staging.yml` verifies reseller channel access but then creates Cashier POS sales and QA-only manual settlements; it does not create a `reseller_sales_orders` record or test the reseller H-2 cutoff. The separate `staging-reseller-sales-order-e2e.yml` script only submits a reseller order and verifies idempotency, immutable price snapshot, and history; its own evidence explicitly leaves payment, stock, production, fulfillment, and Finance E6 separate. Thus neither existing workflow alone constitutes the requested full Reseller E6.

### Cross-module acceptance correction

PR #406 changes the read-only cross-module probe classification so that HTTP 423 while the global release gate is closed is recorded as `BLOCKED`, with `executed=true` and `authorizationEvaluated=false`. It does not relax Edge Function tenant or Finance checks.

Run 50805517111 executed authenticated P01-P09 (9 PASS), then the cross-module probes: P2P branch scope 1 PASS; O2C/Finance and guarded mutation probes 8 BLOCKED; 0 FAIL. The workflow correctly did not report the complete cross-module acceptance as PASS because the release gate remains closed.

### PR disposition rules applied

- Keep #386 closed: its pricing/catalog migration-source work is superseded by merged #385 and the current exact 174/174 source/history parity.
- Keep #396 closed: the reservation-expiry migration provenance is preserved by merged #397, and its canonical source version is present in current Staging; source/history parity is exact. Do not reopen or reapply DDL.
- Keep #382 closed: its manual-only Staging mutation policy is superseded by merged #384; current Staging mutation workflows remain manual-confirmation gated and the updated policy audit passes.
- Keep #379 closed as a historical audit checkpoint; #407 is the refreshed #1–#405 metadata snapshot, not a declaration that all feature functions are integrated.
- Keep #371 and #360 closed as historical/disposable replay evidence; do not replay their old migrations against hosted Staging.
- Existing verified supersession groups remain as listed in `PR_AUDIT_ACCEPTANCE_ADDENDUM_20261221.md`. For every other closed-unmerged PR, retain `REVIEW_REQUIRED` until its unique changed-file delta, canonical replacement, dependencies, and tests are proven.

### Remaining release gates

- Cashier POS E6: NOT RUN — no approved/published product and effective policy available.
- Reseller E6: NOT RUN — no active reseller catalog product/tier; fixture readiness not established.
- Payment/settlement/receipt/journal/production/Finished Goods/shift-close E6 reconciliation: NOT PASSED.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.
- Production remains audit-only.


## Post-merge exact-HEAD revalidation — 2026-12-21

PR #406 was squash-merged as `74d6d9b6799a3705b2dcaa98ea8896672d1dd858`. The current Staging branch HEAD is that exact commit.

- P01–P09: **9 PASS / 0 FAIL / 0 BLOCKED / 0 SKIPPED**, authenticated run 50806447568.
- Cross-module: **1 PASS / 8 BLOCKED / 0 FAIL / 0 SKIPPED**. The P2P branch-scope check passed. O2C, Finance, and guarded mutations remain BLOCKED by HTTP 423 while release gates are closed. The workflow's enforcement step correctly fails the overall run rather than marking the cross-module acceptance as PASS.
- Free quality checks: PASS, run 50806447539.
- Feature acceptance and Midtrans contracts: PASS, run 50806447538.
- Staging workflow mutation policy audit: PASS, run 50806447616.
- Vercel status: success.
- PR #406 changes test/acceptance semantics and policy allowlisting only; no database migration or business-row mutation was introduced.

The exact Staging HEAD therefore has authenticated P01–P09 PASS, but cross-module acceptance and E6 remain blocked. Release flags remain false.

## Manifest completeness limitation

The CSV is a 384-row PR metadata snapshot with title, state, base/head refs and SHAs, dates, URL, and initial disposition class. GitHub's list response did not populate `changed_files`, `additions`, or `deletions`; those columns remain blank. Therefore this artifact is **not yet a complete changed-file manifest**, and no claim is made that every function across PR #1–405 has been traced through DB entities, RLS, RPC/API, UI, tests, and runtime evidence. The 101 closed-unmerged PRs have conservative per-number triage; only the explicitly documented groups have a verified supersession decision. All remaining rows stay closed and `REVIEW_REQUIRED`—not reopened or declared obsolete—until their per-PR file deltas and canonical replacements are checked.
