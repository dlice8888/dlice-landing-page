# PR inventory baseline — 2026-12-20

## Scope and method

This snapshot enumerates every pull request returned by GitHub REST for `dlice8888/dlice-landing-page` using `state=all`, oldest-first, four pages at 100 per page. It records PR metadata and is an inventory, **not** a completed functional integration audit. The full metadata snapshot is in `PR_INVENTORY_BASELINE_20261220.csv`.

Repository snapshot:
- Latest PR returned: #397.
- PR records returned: 376.
- Status: 233 merged, 42 open, 101 closed-unmerged.
- Missing PR numbers in the sequence through #397: #34, #45, #170, and #322–#339. These are absent from the returned PR collection; do not infer that they were PRs or silently fill gaps.

Requested range #71–#379:
- 290 PR records.
- 163 merged, 41 open, 86 closed-unmerged.
- These are status counts only. They do not establish whether every feature is connected end-to-end.

## Functional audit verdict

**NOT COMPLETE.** No claim is made that all PR #71–#379 functions are connected. A defensible completion requires per-PR file-level provenance, semantic disposition, feature/domain mapping, DB entity and relation mapping, RLS, API/RPC, UI/workspace, test coverage, and runtime evidence. The present CSV captures PR metadata (including changed-file counts), not all changed paths or runtime acceptance.

## Open-PR risk register (initial triage, not final disposition)

- #246: staging branch snapshot proposed against main; do not merge as a broad snapshot. Promote only through an explicitly reviewed release process.
- #278–#280, #284–#288: historical-base migration, Cash/Procurement, Order and Inventory work; compare SQL against the current Staging migration ledger and port only missing unique deltas. Never replay already-applied migrations.
- #306 and #321: tenant acceptance/OIDC work; disposable tests do not replace authenticated P01–P09 runtime probes.
- #345, #352–#357, #361, #372: audit/provenance evidence based on historical commits; refresh evidence against current Staging HEAD before relying on it.
- #373 and #374: overlapping changes to `erp.html`, `supabase/functions/dlice-orders/index.ts`, and staging workflows; resolve ownership and merge only a consolidated current-head result.
- #378: position-based workspace and login separation; validate fixture-only preview and permission matrix; Auth remains a later acceptance gate.
- #393: focused POS checkout lifecycle replay; its recorded PR-head workflows passed, but current-base integration and E6 transaction reconciliation remain separate gates.

## Closed PR policy

Do not reopen all closed-unmerged PRs. For each closed PR:
1. Reopen only if its unique required behavior is absent from current Staging and the branch/patch is still usable.
2. Port the smallest missing delta into a new PR if the old branch is stale or conflicts.
3. Close as superseded only after identifying the replacement PR/commit and verifying the replacement tests.
4. Retain historical audit/provenance PRs as evidence; do not reopen documentation-only work unless its evidence is materially stale and needs a new refresh.

Merged PRs cannot be reopened as the same PR; follow-up work requires a new PR.

## Release and mutation boundaries

- Staging is the integration target. Production remains audit-only.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until authenticated P01–P09 and E6 pass.
- Staging migrations require dependency review, migration-history/source parity, exact-head disposable replay, then controlled Staging application. Do not replay an already-applied migration merely to align filenames.
- No operational financial or stock records may be fabricated to make reconciliation appear complete.

## Outstanding functional acceptance evidence

The latest Staging reconciliation baseline identified seven paid POS sales missing at least one of tender, immutable receipt, or matching Finance journal evidence, and three paid online payment records without settlement items (Rp660,000 total). Resolve only against provider/bank/transaction evidence.

This inventory is a starting artifact for the complete crosswalk. It is not a DONE declaration for any workflow or for the total audit.
