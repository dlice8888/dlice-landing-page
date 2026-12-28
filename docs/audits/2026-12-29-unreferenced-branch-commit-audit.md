# Unreferenced branch head audit — 2026-12-29

Baseline: `staging` at `5c8208f2a7594cc3374cb4081287bbec07421ddf`.
Scope: the 46 branch refs whose names did not appear as a PR head in the complete 509-PR inventory.
Method: GitHub compare API, base=`staging`, head=<branch>. `ahead_by=0` means the branch head contributes no commits not already reachable from staging; `ahead_by>0` requires preservation/review before ref deletion. This comparison is not a substitute for per-file semantic review.

## Complete compare ledger

| Branch | Ahead | Behind | Result |
|---|---:|---:|---|
| audit/combined-migration-replay-20261121 | 93 | 1706 | diverged |
| audit/current-staging-evidence-20261124 | 1 | 1594 | diverged |
| audit/dependency-ownership-gate-553e0b4e-20261218 | 43 | 239 | diverged |
| audit/live-platform-audit-20261205 | 14 | 876 | diverged |
| audit/pr36-provenance-20261217 | 98 | 270 | diverged |
| audit/pr36-provenance-rebuild-553e0b4 | 0 | 239 | behind |
| audit/unique-pr-file-deltas-20261216 | 7 | 309 | diverged |
| docs/audit-current-fnb-os-delta-20261120 | 30 | 1709 | diverged |
| domain/order-management-clean-20261216 | 30 | 333 | diverged |
| domain/procurement-supplier-20261216 | 0 | 400 | behind |
| feat/pos-edge-actions-staging-20261204 | 0 | 914 | behind |
| feat/pos-owner-price-snapshot-20261219 | 25 | 239 | diverged |
| feat/reseller-cutoff-finalization | 0 | 132 | behind |
| feat/staging-order-receipt-gates | 0 | 1975 | behind |
| feat/staging-owner-branch-manager-provisioning-20261210 | 0 | 671 | behind |
| feat/staging-ux-cx-audit-motion-20261021 | 1 | 1975 | diverged |
| fix/admin-default-acl-service-role-pgtap-20261217 | 0 | 272 | behind |
| fix/pos-split-tender-provider-gate-20261204 | 0 | 904 | behind |
| fix/staging-tenant-write-postcondition-20261121 | 1 | 1699 | diverged |
| ops/hr-cross-tenant-guard | 51 | 239 | diverged |
| ops/hr-head-office-onboarding | 23 | 239 | diverged |
| ops/staging-e6-cleanup-workflow | 56 | 2078 | diverged |
| qa/182-migration-acceptance-20261226 | 21 | 113 | diverged |
| rebase/domain01-executive-center-final-20261228 | 16 | 84 | diverged |
| rebase/domain04-kitchen-acceptance-current-staging-20261228 | 1 | 84 | diverged |
| rebase/domain06-inventory-adapter-current-staging-20261228 | 5 | 84 | diverged |
| rebase/domain06-inventory-catalog-20261228 | 3 | 84 | diverged |
| rebase/domain06-inventory-catalog-final-20261228 | 5 | 80 | diverged |
| rebase/domain07-contract-docs-current-20261228 | 2 | 78 | diverged |
| rebase/domain10-crm-loyalty-20261228 | 1 | 84 | diverged |
| rebase/master-workflow-185-final-20261228 | 7 | 80 | diverged |
| rebase/master-workflow-current-staging-20261228 | 5 | 84 | diverged |
| rebase/master-workflow-final-20261228 | 9 | 78 | diverged |
| rebase/master-workflow-final2-20261228 | 0 | 66 | behind |
| rebase/workflow-185-baseline-latest-staging-20261228 | 6 | 84 | diverged |
| rebase/workflow-43-to-1-evidence-final-20261228 | 0 | 78 | behind |
| revert/main-direct-audit-doc-20261220 | 64 | 2078 | diverged |
| test/codespaces-commit-signing-20261121 | 15 | 2078 | diverged |
| test/codespaces-signing-postrestart-20261121 | 15 | 2078 | diverged |
| test/ssh-commit-signing | 2 | 1699 | diverged |
| test/ssh-signing-verification | 28 | 2078 | diverged |
| test/ssh-signing-verification-2 | 28 | 2078 | diverged |
| test/staging-150-branch-readonly-load | 0 | 1787 | behind |
| test/strict-pos-kds-stock-report-slice | 114 | 1789 | diverged |
| work/cancellation-refund-atomic | 9 | 1136 | diverged |
| work/cancellation-refund-atomic-v2 | 128 | 1038 | diverged |

## Preservation findings

The following branch heads are **not deletion candidates** until their code/test/migration content is reconciled into a canonical domain branch or otherwise preserved:

- `audit/combined-migration-replay-20261121`: 93 commits ahead; contains eight 2026-11-21 migrations covering admin permission/profile/branch audit, tenant invite lifecycle, order idempotency/expiry, payment proof and stale payment attempts; associated SQL tests, Edge Function changes and runtime tests.
- `audit/dependency-ownership-gate-553e0b4e-20261218`: 43 commits ahead; contains large PR36 ownership crosswalk, SQL dependency graph, normalized SQL fingerprints and source/applied crosswalk.
- `audit/pr36-provenance-20261217`: 98 commits ahead; contains PR36 tree/blob/file manifests and SQL analysis/provenance datasets. This is audit evidence and must be archived, not discarded.
- `domain/order-management-clean-20261216`: 30 commits ahead; includes order queue cursor, branch failover, idempotency and notification outbox migrations plus SQL/runtime contracts.
- `feat/pos-owner-price-snapshot-20261219`: 25 commits ahead; includes POS owner price policy snapshot migrations and tests.
- `ops/hr-cross-tenant-guard`: 51 commits ahead; includes HR onboarding and cross-tenant guard migrations plus HR provisioning tests and scripts.
- `ops/hr-head-office-onboarding`: 23 commits ahead; includes HR onboarding/Finance Controller migration and tests.
- `ops/staging-e6-cleanup-workflow`: 56 commits ahead; contains multiple historical E2E workflow files, QA scripts and operational docs. Do not copy old workflows back into the single-workflow branch; preserve source provenance and selectively port required jobs/scripts.
- `qa/182-migration-acceptance-20261226`: 21 commits ahead; contains DLC-HQ shared daily SKU capacity, reseller payment lifecycle and delivery/POD recognition migrations; broad SQL and contract tests; full historic workflow/action assets. High-priority provenance source for the current five pending migrations.
- `revert/main-direct-audit-doc-20261220`: 64 commits ahead; contains historical workflow, scripts, docs and submodule state. Inspect before disposal.
- `test/strict-pos-kds-stock-report-slice`: 114 commits ahead; contains foundational tenant/KDS/POS migrations and runtime/contract tests.
- `work/cancellation-refund-atomic-v2`: 128 commits ahead; contains POS shift cash, menu/recipe, order management and atomic cancellation migrations plus SQL and runtime tests.
- `work/cancellation-refund-atomic`: 9 commits ahead; includes the atomic order-cancellation migration and its SQL/contract tests.

## No-unique-commit candidates (compare only)

11 refs have `ahead_by=0`: 
`audit/pr36-provenance-rebuild-553e0b4`,
`domain/procurement-supplier-20261216`,
`feat/pos-edge-actions-staging-20261204`,
`feat/reseller-cutoff-finalization`,
`feat/staging-order-receipt-gates`,
`feat/staging-owner-branch-manager-provisioning-20261210`,
`fix/admin-default-acl-service-role-pgtap-20261217`,
`fix/pos-split-tender-provider-gate-20261204`,
`rebase/master-workflow-final2-20261228`,
`rebase/workflow-43-to-1-evidence-final-20261228`,
`test/staging-150-branch-readonly-load`.

These 11 refs are technically redundant relative to the current staging commit graph, but deletion still awaits an enabled delete-ref operation and a final check for open PRs, release refs, tags, deployment pins, and external automation dependencies.

## Decision and next gates

1. Do not delete any of the 35 heads with `ahead_by>0` until their unique commits and artifacts are reconciled.
2. Prioritize importing/reconciling migrations and tests from `qa/182-migration-acceptance-20261226`, `work/cancellation-refund-atomic-v2`, `domain/order-management-clean-20261216`, `feat/pos-owner-price-snapshot-20261219`, and `ops/hr-cross-tenant-guard` against the current source tree and migration ledger. Do not apply hosted migrations as part of this review.
3. The 11 `ahead_by=0` refs can enter the deletion-candidate queue after dependency checks; do not delete them using branch force-moves.
4. Existing integration lacks delete-ref and archive-tag operations. No ref deletion was performed.
5. This is a staging-only audit. Production was not modified.
