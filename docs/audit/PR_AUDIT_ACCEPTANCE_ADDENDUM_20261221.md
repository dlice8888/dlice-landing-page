# PR audit and acceptance addendum — 2026-12-21

## Repository and scope

Repository: `dlice8888/dlice-landing-page`  
Staging HEAD at audit start: `349eb1516fbb0698b4d52f8aeef2f18ce0ebd9f0`  
Supabase Staging: `higoadrzxnhzbbwhdbmh`  
Requested PR range: #1–#379.

The PR inventory snapshot contains 376 actual PR records through #397. In requested range #71–#379 there are 290 actual PRs: 163 merged, 41 open, and 86 closed-unmerged. These are status counts, not proof of functional integration.

All 86 closed-unmerged PRs in #71–#379 had their complete changed-filename manifests retrieved. This establishes the file inventory for that subset, but does not yet constitute semantic review of every changed hunk or prove every feature is connected end-to-end.

## Verified closed-unmerged dispositions

| PR(s) | Canonical replacement / evidence | Disposition |
|---|---|---|
| #109 | Merged #138; live database has same-tenant stock-transfer trigger and branch tenant-reassignment trigger. Applied history versions 20261124121046. | Superseded; do not reopen |
| #112, #139 | Merged #138; live database functions enforce JSON boolean `true` for platform_owner and use `auth.jwt()->>'role'`. Applied history version 20261124121039. | Superseded; do not reopen |
| #303, #305, #315 | Merged #317 Kitchen/Finished Goods bridge and KDS production linkage. | Superseded; do not reopen |
| #304, #307, #308, #309, #316 | Merged #318 Procurement requisition, supplier invoice evidence and receiving. | Superseded; preserve unique validation tests in canonical owner |
| #340, #341 | Merged #342 Finance historical Cash approval port. | Superseded; do not reopen |
| #343, #347 | Merged #348 Admin default ACL port; #349 migration source provenance. | Superseded; do not reopen |
| #344 | Merged #350 Order Management owner port; #351 migration source provenance. | Superseded; do not reopen |
| #377 | Merged #388 Finance POS journal tenant attribution; #389 source-history alignment. | Superseded; do not reopen |
| #291 | Applied canonical tenant display-name migration 20261212192430; source and live history align. | Superseded/applied; do not reopen |
| #292 | Temporary migration-source recovery and disposable replay bridge; current source/history replay now passes. | Historical bridge; do not reopen |
| #297 | Disposable pgTAP/ACL harness repair; current quality and migration replay pass. | Test-harness delta superseded |
| #298 | Historical Inventory/Warehouse ACL candidate; current Inventory v2 contract suite covers warehouse/bin, transfer, replenishment, UOM and Finished Goods boundaries. | Preserve assertions in current suite; do not replay old migrations |
| #293, #294 | Preparation-only Order Management seven-gap contracts. #350 implements a subset; remaining requirements still need feature-level proof. | No runtime completion claim |
| #290 | Broad reusable workflow refactor targeting main; not a safe Staging merge envelope. | Keep closed; port only individually reviewed missing jobs |

The above is a verified tranche, not the final disposition of all 86 closed-unmerged PRs. The remaining PRs must be adjudicated against current canonical files, migration source/history, exact-head tests and runtime evidence before any status change.

## P01–P09 authenticated evidence

Historical workflow run `50440725655` (2026-12-19) on commit `3250d9611b5a60962b3b3c6218d78a592ae200fd` completed successfully. The retained artifact was downloaded and inspected:
- P01–P09: 9 PASS, 0 FAIL, 0 BLOCKED, 0 SKIPPED.
- Every probe has `executed=true`.
- Six Auth identity preflight checks passed.
- Admin/ERP missing and invalid authentication probes passed.

This is valid historical runtime evidence, but the commit is not current Staging HEAD. Current HEAD `349eb1516fbb0698b4d52f8aeef2f18ce0ebd9f0` has no P01–P09 authenticated workflow run. Therefore current-head tenant-isolation acceptance remains NOT VERIFIED.

## Migration history

Read-only query of hosted Staging migration history:
- Applied migrations: 172.
- Unique versions: 172.
- First: `20261017183506`.
- Latest: `20261220161300`.

Current source/history parity was previously verified at 172/172, with zero source-only versions, zero applied-only versions, and zero duplicate active version prefixes. Disposable full migration replay run `50652805056` completed SUCCESS. Free quality checks and feature acceptance/Midtrans contracts on current HEAD also completed SUCCESS.

The `atomic_customer_payment_proof` source filename correction is canonical at `20261220153902_atomic_customer_payment_proof.sql`; the historical filename is preserved in the archive and contract-tested.

## E6 and financial reconciliation

Read-only Staging checks:
- `finance_journal_entries`: 166 rows; 0 with missing `tenant_id`.
- Paid POS sales: 107; exactly 7 are missing all three: tender, receipt and matching `pos_sale_payment` Finance journal.
- Paid `payment_records`: 3; all 3 lack linked `payment_settlement_items`; total Rp660,000.

No financial, inventory, Auth or operational rows were synthesized or repaired. These 10 records remain reconciliation exceptions until authentic provider/bank/transaction evidence is available.

No authenticated cashier POS E6 run on current HEAD is recorded. E6 is NOT PASSED.

## Current status and safety

- Current Staging HEAD: `349eb1516fbb0698b4d52f8aeef2f18ce0ebd9f0`.
- Free quality checks: SUCCESS (run 50652978174).
- Feature acceptance and Midtrans contracts: SUCCESS (run 50652978465).
- Disposable migration replay: SUCCESS (run 50652805056).
- Current-head P01–P09: NOT RUN.
- Current-head authenticated E6: NOT RUN.
- `TENANT_ISOLATION_RELEASED=false`.
- `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- Production remains audit-only.

No PR was reopened, closed, merged or retargeted as part of this addendum. No hosted Staging or Production database mutation was performed.

## Next acceptance gates

1. Finish semantic disposition of all 290 PRs, including merged PRs, not merely the 86 closed-unmerged subset.
2. Execute P01–P09 on current Staging HEAD through the protected manual workflow and Staging Environment.
3. Execute the authenticated cashier POS E6 workflow with `confirm_staging_mutations=true`.
4. Reconcile the resulting sale, tender, receipt, payment journal, production batch, KDS ticket, Finished Goods movement, Inventory v2 ledger, cash reconciliation and shift close.
5. Resolve the 7 POS and 3 online payment exceptions only with source-verified transaction evidence.
6. Keep both release flags false until all current-head acceptance evidence passes.


## Additional semantic dispositions (verified 2026-12-21)

| PR(s) | Evidence / canonical path | Disposition |
|---|---|---|
| #144, #145, #152 | Merged #153 consolidates the eight-domain workflow kernel, transactional orchestration, official migrations and ACL hardening. | Superseded |
| #173, #174 | Duplicate CRM segmentation branches consolidated into merged #176. #176 still records persistence schema/refresh RPC as outstanding at that time; source engine alone is PARTIAL. | Superseded source branches; feature not DONE |
| #165 | Two Executive sales provenance/approval fixes were applied directly to open Draft #164. | Keep #165 closed; #164 remains an open integration gate |
| #175 | Current source has PO approval workflow/adapter/tests; live DB has procurement_purchase_order_approval_policies, procurement_purchase_order_transitions and procurement_transition_purchase_order_atomic(...). | Superseded by current PO owner; authenticated P2P E2E remains required |
| #187, #188 | Merged #194 is the canonical cash reconciliation/shift-close path using pos_cash_reconciliation_snapshots and atomic reconciliation/close RPCs; no E6 runtime claim. | Superseded |
| #190 | Merged #195 carries tenant-scoped recipe BOM consumption and cash preallocated tender forward fix. | Superseded |
| #200 | Merged #201 carries audited membership permission/revocation and stable Reseller E6 changes. | Superseded |
| #223 | Merged #320 ports read-only Midtrans status audit source and contracts. | Superseded |
| #250 | Explicitly superseded by #252. | Superseded |
| #252 | Carries private branch-scoped Delivery proof retrieval; still needs authenticated upload/retrieval and cross-branch runtime proof. | Keep historical/current source; runtime PARTIAL |
| #277 | PR body confirms current Staging is a fast-forward descendant of its head and all relevant reseller files are present. | Superseded by current Staging |
| #303, #305 | Old Inventory Finished Goods bridge and Kitchen production-batch stacks; clean ports #315/#316 and canonical merged #317/#318 carry their deltas. | Superseded |
| #304, #307, #308, #309, #316 | Procurement stack ported through clean staging ports and canonical merged #318; source versions restored by #311/#312. | Superseded; do not reapply candidate migration timestamps |
| #143, #161 | Current POS checkout deliberately fails closed for split/non-cash tender pending provider verification; UI controls for split tender and non-cash methods are disabled. | Not an active split-tender feature; keep blocked until provider acceptance |
| #289 | Canonical 18-domain coordinator Draft; its own evidence states P01–P09 and operational E6 are not accepted. | Tracking/ownership reference, not acceptance evidence |

These additions supplement the first verified tranche. They do not complete semantic review of every PR #1–#379.
