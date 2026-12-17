# PR36 file-level provenance — disposition report (pinned baseline)

**Repository:** `dlice8888/dlice-landing-page`  
**Pinned target HEAD:** `8931ec43b79d9795eb06ea17a521db3ad12167bc`  
**Pinned target tree:** `52cc2a3bc5e878254a71835bc61ab7c1762f008b`  
**Audit branch:** `audit/pr36-provenance-20261217`  
**Staging HEAD at latest check:** `553e0b4e69da60b8de4a4d6d0d90176637a963ec`

## Executive disposition

All 36 PRs are pinned to the base/head metadata captured for the requested target baseline. The complete file manifest contains **3,232 PR-file occurrences** across **1,105 distinct paths**. Recursive tree snapshots exist for all 36 PR heads and the target tree (902 blobs; recursive result not truncated). Across those repeated per-PR tree comparisons, there are 1,358 head/target divergences outside the PR file delta, 323 head-only paths outside the PR delta, and 14,743 target-only paths absent from PR heads. These are classified as branch/tree divergence, not automatically as inherited; base-tree joins for every such path are still required to separate inherited changes from branch baseline drift.

| Disposition | Occurrences | Meaning |
|---|---:|---|
| `unique` | 303 | Base blob equals target; PR head blob differs |
| `conflicting` | 366 | Base, PR head and target blobs differ |
| `identical_to_target` | 2555 | PR head content already equals target |
| Rename candidates | 8 | Path rename; source/destination review still required |

**Port gate: BLOCKED.** The 303 unique occurrences are candidates only; 366 conflicting occurrences require reconciliation. No port, merge, or migration execution was performed.

## File-level evidence coverage

| Evidence | Coverage |
|---|---:|
| File occurrences | 3232 |
| Head blob SHA | 3232/3232 |
| Base blob SHA | 316/3232 (null means path absent in base) |
| Target blob SHA | 2980/3232 (null means path absent in target) |
| Head byte size | 3232/3232 |
| Base byte size | 316/3232 |
| Target byte size | 2980/3232 |
| Patch fingerprint | 3072/3232 |

Patch fingerprints are present for 3,072 occurrences: 89 have SHA-256 fingerprints from the PR-specific presence evidence, and 2,983 have deterministic FNV-1a 64-bit screening fingerprints. GitHub omitted patch bodies for 160 fixed-snapshot occurrences; their patch fingerprints remain null. Exact Git blob SHA remains the content identity.

## Per-PR disposition

| PR | Files at pinned snapshot | Unique | Conflicting | Identical | Renamed |
|---:|---:|---:|---:|---:|---:|
| #71 | 8 | 4 | 4 | 0 | 0 |
| #104 | 4 | 2 | 2 | 0 | 0 |
| #107 | 6 | 4 | 2 | 0 | 0 |
| #111 | 11 | 7 | 4 | 0 | 0 |
| #117 | 180 | 15 | 42 | 121 | 2 |
| #123 | 8 | 2 | 6 | 0 | 0 |
| #127 | 13 | 9 | 4 | 0 | 0 |
| #146 | 22 | 18 | 4 | 0 | 0 |
| #150 | 17 | 13 | 4 | 0 | 0 |
| #160 | 5 | 1 | 4 | 0 | 0 |
| #161 | 6 | 1 | 5 | 0 | 0 |
| #162 | 68 | 58 | 10 | 0 | 0 |
| #163 | 15 | 9 | 6 | 0 | 0 |
| #164 | 210 | 20 | 59 | 131 | 0 |
| #167 | 5 | 3 | 1 | 1 | 0 |
| #177 | 1 | 0 | 1 | 0 | 0 |
| #181 | 68 | 29 | 18 | 21 | 0 |
| #215 | 25 | 10 | 6 | 9 | 0 |
| #216 | 9 | 5 | 4 | 0 | 0 |
| #217 | 657 | 36 | 82 | 537 | 2 |
| #221 | 4 | 4 | 0 | 0 | 0 |
| #222 | 1 | 1 | 0 | 0 | 0 |
| #223 | 3 | 0 | 1 | 2 | 0 |
| #225 | 31 | 5 | 20 | 6 | 0 |
| #238 | 1 | 0 | 1 | 0 | 0 |
| #246 | 892 | 0 | 0 | 890 | 2 |
| #278 | 9 | 8 | 1 | 0 | 0 |
| #279 | 26 | 6 | 5 | 15 | 0 |
| #280 | 2 | 1 | 1 | 0 | 0 |
| #284 | 43 | 8 | 10 | 25 | 0 |
| #285 | 24 | 12 | 6 | 6 | 0 |
| #286 | 27 | 0 | 3 | 24 | 0 |
| #287 | 6 | 3 | 3 | 0 | 0 |
| #288 | 10 | 9 | 1 | 0 | 0 |
| #289 | 48 | 0 | 6 | 42 | 0 |
| #290 | 767 | 0 | 40 | 725 | 2 |

## Canonical owner disposition

The PR-specific owner crosswalk joins exact `PR + path + head blob SHA` and excludes PR #246's later head drift.

- Unique change keys: 277.
- Single-owner candidates: 154.
- Blocked owner conflicts: 123.
- Unmatched PR-specific owner rows: 0.
- The Staging-side path conflict register separately reports 866 paths with multiple owner candidates and 196 paths with multiple new blob versions across its 3,245-occurrence snapshot. Those counts include a later PR #246 head and must not be mixed into the pinned 3,232-occurrence baseline.

**Owner gate:** 123 unique change keys remain BLOCKED because their path/PR lineage has multiple owner candidates or requires `SPLIT_BY_PATH_REQUIRED` / `BLOCKED_RELEASE_TO_MAIN`. They need patch/hunk-level ownership assignment; assigning one owner by filename alone would be unsafe.

## SQL migration disposition

The PR36 SQL inventory contains **614 migration occurrences**, **212 migration paths**, and **223 path/blob pairs**. The source/applied join confirms exact Git blob identity for the 163 applied source versions, while the global path disposition separates:

| SQL classification | Paths |
|---|---:|
| Identical to target source | 157 |
| Conflicting new blob versions | 6 |
| Not present in target source crosswalk | 49 |

Six conflicting migration paths:
- `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql` (PRs 164, 181, 217, 246, 290)
- `supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql` (PRs 164, 181, 217, 246, 290)
- `supabase/migrations/20261129171431_pos_cash_tender_receipt_finance_finalization.sql` (PRs 164, 246, 290)
- `supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql` (PRs 164, 246, 290)
- `supabase/migrations/20261129172109_admin_profile_audited_security_definer_owner_guard.sql` (PRs 164, 246, 290)
- `supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql` (PRs 215, 217, 246, 290)

The static SQL graph covers 220 distinct SQL blob identities across 212 migration paths, with 1773 candidate table-dependency edges, 69 tables with multiple creators, 115 filename-order warnings and 2157 unresolved/external references.

Dependency edges are regex-derived, not PostgreSQL-AST validated. Function-call edges, dynamic SQL, DO blocks, extension dependencies and exact migration replay remain outstanding. The graph is not an execution-order approval.

## Staging drift / snapshot integrity

The pinned PR #246 snapshot uses head `8931ec43b79d9795eb06ea17a521db3ad12167bc` with 892 files. During this audit, PR #246 advanced with Staging; latest observed PR #246 head is `553e0b4e69da60b8de4a4d6d0d90176637a963ec`, with 917 current changed files. Current Staging is 31 commits ahead of the pinned target. The later PR #246 diff and later Staging-side 16-batch manifest must not be substituted for the requested fixed snapshot.

No audit artifact was written to Staging or Production. All artifacts created in this run are on `audit/pr36-provenance-20261217`.

## Required blockers before port

1. Resolve 123 owner-conflicted unique change keys by patch/hunk split and finalize exactly one owner for each.
2. Review all 366 conflicting file occurrences against their full patch semantics; blob differences alone do not establish merge safety.
3. Recover/produce patch fingerprints for the 160 occurrences where GitHub did not return patch text.
4. Resolve six conflicting SQL migration paths, including duplicate-version and source/applied dispositions.
5. Complete SQL parser-based dependency validation and exact-head disposable migration replay; reconcile all 49 migrations absent from the 163-entry applied source crosswalk against live Staging migration history.
6. Resolve rename lineage and rerun tests after any owner-specific split.

## Final state

- **PR changed-file provenance:** COMPLETE for the pinned 36-PR snapshot (3,232 occurrences; base/head/target blob identity and byte-size evidence). **Inherited-change lineage:** PARTIAL (1,358 non-PR-delta head/target divergences still need base-tree classification).
- **Patch provenance:** PARTIAL (160 patch bodies unavailable).
- **Inherited / superseded / deleted disposition:** PARTIAL. No removed-file status appears in the pinned 3,232 occurrences; inherited candidates are retained separately from direct PR deltas. Superseded status is not assigned without semantic patch and migration replacement proof.
- **Canonical owner assignment:** PARTIAL (154 single-owner candidates; 123 blocked).
- **SQL source/applied crosswalk:** COMPLETE at exact blob identity for 163 applied versions; 49 other paths not in that source crosswalk.
- **SQL dependency proof:** PARTIAL (static graph only; parser/replay not executed).
- **Port / merge:** BLOCKED.
