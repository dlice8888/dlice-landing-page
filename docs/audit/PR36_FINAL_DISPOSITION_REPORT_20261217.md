# PR36 file-level provenance — final disposition report

**Repository:** `dlice8888/dlice-landing-page`  
**Target HEAD:** `8931ec43b79d9795eb06ea17a521db3ad12167bc`  
**Audit branch:** `audit/pr36-provenance-20261217`  
**Generated:** 2026-12-17

## Executive disposition

- 36 PR snapshots captured; 36 PR file lists paginated to the GitHub `changed_files` count.
- 3,232 PR-file occurrences, across 1,105 distinct paths.
- 3-way file identity compares each PR base blob, PR head blob and target HEAD blob, with byte sizes where the path exists.
- Target HEAD tree: `52cc2a3bc5e878254a71835bc61ab7c1762f008b`, 902 blobs, recursive tree not truncated.
- Recursive head-tree snapshots for all 36 PRs are stored in nine JSON parts.

| Disposition | Occurrences | Distinct path + head blob |
|---|---:|---:|
| Unique (base == target; head differs) | 303 | 277 |
| Conflicting (base, head and target differ) | 366 | 324 |
| Identical to target | 2555 | — |
| Rename candidates | 8 | — |

**Port gate: BLOCKED.** The 303 unique occurrences are candidates, not approved ports. The 366 conflicting occurrences require patch/semantic resolution. Eight rename dispositions remain provisional. No merge or port was performed.

## File manifest completeness

| Field | Coverage |
|---|---:|
| PR occurrences | 3232 |
| Head blob SHA | 3232/3232 |
| Base blob SHA | 316/3232 |
| Target blob SHA | 2980/3232 |
| Head size bytes | 3232/3232 |
| Base size bytes | 316/3232 |
| Target size bytes | 2980/3232 |
| Patch fingerprints | 3072/3232 |

Patch fingerprints use deterministic FNV-1a 64-bit over the GitHub patch text; they are screening fingerprints, not cryptographic SHA-256. GitHub did not supply patch text for 160 occurrences, so those values remain null. Exact blob SHA remains the content identity for each file.

## Per-PR disposition

| PR | PR files | Unique | Conflicting | Identical | Renamed |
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

## Canonical owner crosswalk

- Canonical domains: 18.
- Unique change keys: 277.
- Unique change keys without exactly one owner: 0.
- 16 domains currently own at least one unique change; Delivery & Fulfillment and Franchise & Expansion have no unique candidate in this 36-PR set.
- Ownership is assigned by file/path scope and explicit overrides for shared platform surfaces. This provides a single owner field, but does not replace semantic review of patches or cross-domain behavior.

## SQL migration audit

- 614 migration-file occurrences across 212 distinct migration paths.
- 223 distinct path/blob pairs.
- 9 migration paths have multiple blob versions.
- 163 baseline path/blob versions match target HEAD exactly.
- 57 non-target distinct SQL blob identities were fetched and analyzed; together with 163 baseline identities, 220 unique SQL blobs have static content analysis.
- Dependency graph: 1773 static table-dependency edges; 69 table names have multiple migration creators; 115 filename timestamp ordering warnings; 2157 references are unresolved against the extracted migration creator set.

SQL dependency extraction is regex-based, not a PostgreSQL AST. Function-call edges, dynamic SQL, DO-block execution, extension dependencies and external/base schema objects are not fully resolved. Therefore the graph is a dependency candidate map, not executable ordering approval. Disposable exact-head migration replay and Staging migration-history reconciliation remain required.

## Disposition rules and blockers

1. `identical_to_target`: do not port again.
2. `unique`: candidate for a canonical owner PR after patch review and workflow tests.
3. `conflicting`: BLOCKED until base/head/target patch is reconciled; do not choose by latest commit or filename.
4. `renamed_*`: BLOCKED pending source/destination equivalence and migration/test reference updates.
5. SQL migrations with multiple blob versions, unresolved dependencies or ordering warnings: BLOCKED pending SQL semantic review and exact-head replay.
6. No Production writes, Staging migration writes, branch merges, or mass ports were performed.

## Audit artifacts

- `PR36_PROVENANCE_METADATA_20261217.json`
- `PR36_FINAL_ENRICHED_FILE_MANIFEST_20261217.json`
- `PR36_TARGET_HEAD_TREE_20261217.json`
- `PR36_TREE_SNAPSHOT_PART01_20261217.json` through `PART09`
- `PR36_BASE_BLOB_ENRICHMENT_PART01_20261217.json` through `PART04`
- `PR36_CANONICAL_OWNER_CROSSWALK_20261217.json`
- `PR36_SQL_MIGRATION_INVENTORY_20261217.json`
- `PR36_SQL_DEPENDENCY_GRAPH_20261217.json`
- `PR36_SQL_CONTENT_ANALYSIS_PART01_20261217.json` through `PART09`
- `PR36_SQL_BASELINE_ANALYSIS_PART01_20261217.json` through `PART24`

## Final status

**PROVENANCE INVENTORY: COMPLETE at Git blob/tree identity level for all 3,232 file occurrences.**  
**PATCH REVIEW: PARTIAL** (160 GitHub patch bodies unavailable).  
**SQL DEPENDENCY VALIDATION: PARTIAL** (static graph only; replay/parser proof outstanding).  
**CANONICAL OWNERSHIP: ASSIGNED** (277 unique change keys; semantic review remains).  
**PORT / MERGE: BLOCKED.**
