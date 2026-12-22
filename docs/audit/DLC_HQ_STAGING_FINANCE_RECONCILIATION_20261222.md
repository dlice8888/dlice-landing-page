# DLC-HQ Staging and Legacy Finance Reconciliation

**Date:** 2026-12-22  
**Repository:** `dlice8888/dlice-landing-page`  
**Scope:** Staging project `higoadrzxnhzbbwhdbmh`, branch `feat/dlc-hq-shared-daily-sku-capacity`, PR #452  
**Environment boundary:** Production was not queried for mutation and was not changed. All database statements in this review were read-only.

## 1. DLC-HQ branch configuration

Readback for branch DLC-HQ (`a536c3f4-668d-4877-91a9-e5df2bb7f2ac`) confirmed:

| Setting | Staging value | Disposition |
|---|---|---|
| Branch status | active | verified |
| Online orders | enabled | Owner-authorized activation verified |
| Pickup | enabled | unchanged |
| Delivery | disabled | unchanged |
| Branch-wide daily order capacity | NULL | correct; not a per-SKU quota |
| Branch timezone | Asia/Makassar | verified |
| Per-SKU daily policy | 100 units | verified |
| Policy timezone | Asia/Makassar | verified |

Reseller PO remains outside the regular POS/public-checkout quota and retains its separate H-2/cutoff workflow.

## 2. Shared POS/public checkout capacity

The database function definitions were inspected read-only.

- Public checkout lazily materializes the branch/product/service-date capacity row and locks it with `FOR UPDATE`.
- The POS item trigger uses the same branch/product/service-date capacity row and locks it with `FOR UPDATE`.
- Both paths account for active, held-for-verification and consumed online reservations, plus POS quantities net of processed refunds.
- Public checkout also retains the idempotency advisory lock and rejects mismatched request fingerprints.

This is source-level evidence of a shared serialization point. It is **not** a substitute for a two-session POS-versus-online race test. No such concurrent test is claimed as passed in this report.

Previously executed transaction-scoped Staging probes (rolled back) established serial boundary behavior: 60 online + 40 POS accepted; an additional unit rejected. Reciprocal path, payment-date transition, processed refund release, and idempotent replay were also tested transactionally. These are not authenticated browser/provider E2E or full operational E6.

## 3. Legacy online payment records

Read-only reconciliation found six `payment_records`, all manual bank-transfer records at Rp220,000 each:

| Classification | Rows | Amount | Evidence and disposition |
|---|---:|---:|---|
| Paid | 3 | Rp660,000 | Each has a proof storage path, verifier ID and verification timestamp. No `payment_settlement_items` links. Application-level proof verification exists; bank-statement credit and GL settlement are not independently evidenced. |
| Pending verification | 1 | Rp220,000 | Proof path exists; verifier and verification timestamp are absent. Must not be posted as paid or settled. |
| Superseded | 2 | Rp440,000 | No proof path or verifier. Each points to a paid replacement for the same order and has an admin note identifying the stale no-proof attempt. Not an additional receivable or settlement candidate. |
| **Total rows** | **6** | **Rp1,320,000** | Do not interpret the total as outstanding cash. |

The three paid replacement/active records total Rp660,000. They are not Midtrans/provider-settled records; they are manual bank-transfer proof verifications. The absence of settlement item links remains a Finance reconciliation gap until matching bank statement/deposit evidence and the approved accounting workflow establish the actual receipt and posting.

The pending Rp220,000 remains unverified. The two superseded attempts are dispositioned by their stored replacement pointers and admin notes, not by creating settlement entries.

## 4. Legacy order data linked to these payments

The four orders represented by the six payment rows were checked with their item lines:

- Three orders are marked paid; one is pending verification.
- Each order has three item lines / three units.
- All four have `branch_id = NULL`.
- All four have `fulfillment_status = unassigned` and `operational_status = received`.
- None has complete immutable price-policy snapshot fields on every item.

These are legacy/incomplete records. Do not retrofit branch assignments, price snapshots, settlement items, or journals without authoritative source evidence and an approved correction workflow. They do not qualify as E6.

Staging also contains synthetic QA settlements whose provider reference is `QA-NOT-A-REAL-SETTLEMENT`. These records are test fixtures only and must never be counted as bank/provider receipt evidence for the legacy payments above.

## 5. Exact-head CI and deployment evidence

Candidate head at the time of review: `f40dbc12ac686b9c137762c892be2af7b9615c85`.

| Check | Result | Interpretation |
|---|---|---|
| Disposable local Supabase migration replay, run #51086792199 | success | Full migration replay passed |
| CRM disposable database replay, run #51086792346 | success | Independent disposable DB check passed |
| Free quality checks, run #51086792182 | success | Static/quality checks passed |
| Feature acceptance/Midtrans contracts, run #51086792374 | success | Contract tests only |
| Kitchen KDS offline contracts, run #51086792330 | success | Contract tests only |
| Staging QA Finance Controller workflow, run #51086792267 | workflow success | Actual QA provisioning job was skipped on pull_request; no identity provisioning proof |
| Staging E6 fixture cleanup run #51086778424 | failure, zero jobs returned | Workflow is workflow_dispatch-only with a fail-closed deletion interlock. No evidence that cleanup ran or Auth users were deleted. |
| Vercel preview deployment `dpl_2Vi5DY6S51m4en3BzNcM5EB7fGuA` | READY | Exact candidate SHA cloned, build completed and deployment completed |
| GitHub aggregate Vercel Deployments status | failure | One required project reported failed; this aggregate status remains distinct from the READY preview deployment and needs project-level reconciliation |

Preview URL: https://dlice-landing-page-3c21o89dw-dlice8888-7332.vercel.app

A READY preview deployment is not authenticated browser E2E evidence.

## 6. Acceptance state

| Acceptance item | State |
|---|---|
| DLC-HQ online-order configuration | verified on Staging |
| Shared POS/public checkout implementation | implemented; serial transactional probes passed |
| POS-vs-online two-session concurrency | NOT VERIFIED |
| Authenticated browser checkout/provider callback | NOT VERIFIED |
| Reseller H-2/cutoff E6 | NOT VERIFIED |
| Finance bank-statement → settlement → journal reconciliation | GAP |
| Historical legacy orders: branch/pricing/fulfillment lineage | GAP |
| Owner/Workforce E6 | NOT VERIFIED |
| P01–P09 tenant probes | NOT VERIFIED |
| PR #452 | OPEN / DRAFT / UNMERGED |

Release flags `TENANT_ISOLATION_RELEASED` and `PUBLIC_TENANT_ROUTING_RELEASED` must remain false until their required acceptance evidence is complete. No production mutation or release action is authorized by this report.

## 7. Required closure evidence

1. Run an actual two-session POS-vs-online concurrency test on a disposable database using the exact candidate migration set; assert one winner at the 100-unit boundary and a reconciled final quantity of exactly 100.
2. Provision/use approved existing QA identities through the guarded GitHub Actions workflow; do not synthesize credentials or edit Auth metadata through SQL.
3. Run authenticated browser checkout and provider callback E2E on Staging.
4. Obtain authoritative bank statement/deposit evidence for the three verified manual transfers, then use the approved Finance settlement/journal workflow. Keep the pending payment unposted until verified.
5. Correct legacy order routing/pricing/fulfillment only through an approved, evidence-backed correction path; otherwise preserve as historical GAP.
6. Execute P01–P09 and complete E6 transaction-to-ledger reconciliation before marking the domain DONE or merging/releasing.

