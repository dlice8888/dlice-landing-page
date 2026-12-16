# PR36 reconciliation evidence — 2026-12-13

Repository: dlice8888/dlice-landing-page
Staging baseline: 025072999bc84e23d5fa2509485ab709e45fae9b
Exact changed-path manifests:
- docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART1.json (18 PRs)
- docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART2.json (16 PRs)
- docs/audit/PR36_CHANGED_FILE_MANIFEST_20261213_PART3.json (2 PRs)
Each manifest stores exact GitHub changed-file paths, sorted and deduplicated per PR.

## 1. Per-PR ownership and evidence

| PR | Canonical owner | Disposition | Base → head SHA | Commits | Unique files | Migrations | Workflow files | Test files | PR workflow runs | Review threads |
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| #290 | Quality/workflow governance | BLOCKED | main → 6ede67f7ccd1 | 1587 | 767 | 136 | 30 | 232 | 0 | No CI; omnibus 767-file diff |
| #289 | Quality / Compliance / Security | KEEP | staging → c7f23af35511 | 41 | 28 | 6 | 11 | 7 | 11 | All 11 observed runs success |
| #288 | Procurement & Supplier | KEEP | forward/staging-6abb78ef-finance-procurement-pos-20261211 → ed2dd9901034 | 26 | 10 | 0 | 1 | 3 | 3 | 3 runs; latest success |
| #287 | Inventory & Warehouse | KEEP | staging → bc8d3c84314c | 6 | 6 | 0 | 0 | 4 | 9 | 9 runs; latest success |
| #286 | Menu & Recipe | KEEP | staging → 41f228bd2178 | 12 | 3 | 0 | 0 | 2 | 2 | 2 runs; latest success |
| #285 | Admin & Access Control | KEEP | staging → 26134d17f1e8 | 4 | 3 | 1 | 0 | 1 | 5 | 5 runs; latest success |
| #284 | Order Management | KEEP | staging → 8da245f98307 | 14 | 10 | 0 | 0 | 7 | 9 | 9 runs; latest success |
| #280 | Order Management | ABSORB → #284 | staging → ddc3280d3912 | 2 | 2 | 0 | 0 | 1 | 9 | H-2 policy decision open |
| #279 | Procurement & Supplier | KEEP | staging → 3ebd2c1afadb | 75 | 26 | 6 | 3 | 9 | 10 | 10 runs; latest success |
| #278 | Quality / migration governance | BLOCKED | staging → 23b28236ed42 | 7 | 9 | 6 | 1 | 1 | 5 | Older migration lineage; replay success |
| #246 | Quality / staging lineage | BLOCKED | main → 025072999bc8 | 1582 | 766 | 136 | 29 | 232 | 0 | Staging umbrella; 766-file diff; no PR run |
| #238 | HR & Workforce | ABSORB → HR owner | main → 9c2017b0332c | 1 | 1 | 0 | 1 | 0 | 0 | One workflow file; no PR run |
| #225 | Procurement & Supplier | BLOCKED → compare #279 | staging → 6909a4284549 | 24 | 31 | 4 | 3 | 16 | 0 | 31 files; four older migration files; no PR run |
| #223 | Integrations & Automation | ABSORB → domain 17 | staging → d003089b64a4 | 5 | 3 | 0 | 1 | 1 | 3 | 3 runs; latest success |
| #222 | SaaS Tenant Management | ABSORB → domain 16 | staging → e4f7eaa7e76d | 3 | 1 | 0 | 0 | 1 | 4 | 4 runs; latest success |
| #221 | Quality / Compliance / Security | ABSORB → #289 | staging → 0f09bf8b437f | 8 | 4 | 0 | 0 | 1 | 2 | 2 runs; latest success |
| #217 | Finance & Accounting | BLOCKED | main → 004f644027f9 | 1227 | 657 | 120 | 29 | 198 | 0 | 657-file broad diff; no PR run |
| #216 | Finance & Accounting | KEEP | staging → 56893043df4f | 59 | 9 | 1 | 2 | 5 | 5 | 5 runs; latest success |
| #215 | Finance & Accounting | KEEP | staging → facaa8c56695 | 71 | 18 | 5 | 2 | 8 | 9 | 9 runs; latest success; mutation gated |
| #181 | POS & Checkout | BLOCKED → split/absorb | staging → 29807a503aa8 | 159 | 68 | 34 | 2 | 13 | 9 | 68 files; multi-domain migrations |
| #177 | Quality / Compliance / Security | ABSORB → #289 | main → c2dd03688396 | 1 | 1 | 0 | 0 | 0 | 0 | No PR run |
| #167 | Executive Command Center | ABSORB → domain 1 | main → d4fb2381644b | 9 | 5 | 0 | 2 | 3 | 2 | 2 runs success incl manual staging harness |
| #164 | Multi-domain source reservoir | BLOCKED | staging → 80080ea7c21d | 937 | 210 | 41 | 4 | 82 | 9 | 210-file multi-domain omnibus |
| #163 | Executive Command Center | KEEP | feat/executive-pos-order-workflows-20261128 → 3d471ea92a71 | 105 | 15 | 1 | 1 | 6 | 8 | 8 runs; latest success |
| #162 | Multi-domain source reservoir | BLOCKED | feat/executive-pos-order-workflows-20261128 → 7413af0a9aa5 | 272 | 68 | 0 | 1 | 22 | 7 | 68-file multi-domain overlap |
| #161 | POS & Checkout | ABSORB → POS owner | feat/executive-pos-order-workflows-20261128 → 83d4e1afb767 | 11 | 6 | 0 | 1 | 1 | 0 | No PR run |
| #160 | Quality / Compliance / Security | ABSORB → #289 | staging → 444ebedf3572 | 7 | 5 | 0 | 0 | 3 | 0 | Tracking/evidence artifact; no PR run |
| #150 | Quality / Compliance / Security | KEEP | feat/eight-domain-transactional-workflows-20261125 → 1814db492b21 | 53 | 17 | 0 | 1 | 5 | 0 | No PR run |
| #146 | HR & Workforce / Integrations | BLOCKED | feat/eight-domain-transactional-workflows-20261125 → f0a9678a01cb | 81 | 22 | 0 | 2 | 12 | 0 | Draft payout; no approved enablement evidence |
| #127 | Order Management | ABSORB → #284 | staging → e52ea75a218e | 43 | 13 | 3 | 2 | 4 | 6 | 6 runs; latest success |
| #123 | Order Management | ABSORB → #284 | staging → 9024f2ce6067 | 18 | 8 | 1 | 2 | 2 | 6 | 6 runs; latest success |
| #117 | SaaS Tenant Management | BLOCKED | main → 46a00cb6ce09 | 394 | 180 | 53 | 15 | 37 | 0 | 180-file broad base-main branch |
| #111 | SaaS Tenant Management | ABSORB → tenant owner | staging → 016715bfa00d | 32 | 11 | 1 | 2 | 4 | 3 | 3 runs; latest success |
| #107 | Integrations & Automation | ABSORB → domain 17 | staging → db6c5fe2ab7d | 11 | 6 | 0 | 2 | 1 | 4 | 4 runs; latest success |
| #104 | Quality / Compliance / Security | ABSORB → #289/domain 18 | main → a510f349b29c | 7 | 4 | 0 | 1 | 1 | 1 | 1 run success; production CORS audit-only |
| #71 | SaaS Tenant Management | ABSORB → domain 16 | staging → d8bc78dcb4ff | 44 | 8 | 1 | 2 | 2 | 7 | 7 runs success; fixture isolation |

KEEP means retain as candidate owner, not approved to merge. ABSORB is a proposed receiver and is incomplete until patch/tests are integrated. BLOCKED means no safe merge/closure decision. No PR is SUPERSEDED because replacement patch and migration lineage are not yet proven equivalent.

## 2. Review and test evidence

- Inline GraphQL review threads returned: 0 for all 36 PRs. This does not prove there are no general review submissions or conversation comments.
- Zero PR-head workflow runs were returned for #290, #246, #238, #225, #217, #177, #161, #160, #150, #146, #117.
- PR #289 head c7f23af35511e7e8de4022ac83061fdc43616b8c: all 11 observed runs completed successfully: Feature acceptance/Midtrans; Procurement requisition; server-only deny-policy; REST direct-client deny; 150-branch concurrency; quality checks; disposable migration replay; backup restore drill; procurement receiving; Kitchen KDS offline; CRM disposable DB replay.
- PR #290 head 6ede67f7ccd129a09f07dad64d7a83e939c1824a: no PR workflow run observed. Its 767 unique paths include 30 workflow YAMLs plus broad application, migration, test and audit content. BLOCKED pending decomposition and workflow-contract parity.
- Other nonzero run counts are inventory only. A workflow run is not E6; run details/artifacts must be checked against exact head and acceptance.

## 3. Dependency and overlap map

| Source PR(s) | Receiving owner / dependency | Disposition rule |
|---|---|---|
| #280, #127, #123 | Order Management (#284) | Absorb after patch equivalence and authenticated retry/refund tests. |
| #279, #225, #278 | Procurement (#279) + Finance (#216/#215) | Block until migration version, SQL checksum, applied history, source archive and replay are crosswalked. Never reapply duplicates. |
| #288 | Procurement (#279) | Retain proof-byte validation and tenant-scoped server verification; verify AP integration. |
| #287 | Inventory & Warehouse | Retain Owner-authorized catalog mapping; coordinate shared dlice-orders edits with Order Management. |
| #286 | Menu & Recipe | Retain Owner catalog/recipe mapping and confidential BOM boundary. |
| #285 | Admin & Access Control | Retain ACL hardening and pgTAP; reconcile against migration #289 and effective grants. |
| #223, #107 | Integrations & Automation | Absorb read-only provider audit and runtime config/CORS without treating provider status as settlement authority. |
| #222, #117, #111, #71 | SaaS Tenant Management | Preserve OIDC, membership scoping and negative tenant/branch tests. |
| #221, #177, #160, #104 | Quality / Compliance / Security (#289) | Absorb evidence, acceptance and CORS/security contracts; production gates remain closed. |
| #216, #215, #217 | Finance & Accounting | Preserve Controller approval, period-open, materiality and source evidence. #217 blocked due 657-file diff. |
| #181, #161 | POS & Checkout | Split tender/payment from order, menu, KDS and unrelated migrations. |
| #164, #162, #163, #167 | Executive + relevant owners | #163/#167 Executive candidates; #164/#162 multi-domain reservoirs blocked until isolated. |
| #238 | HR & Workforce | Absorb protected HR E2E only preserving protected environment and manual mutation authorization. |
| #146 | HR / Integrations / Finance | Block payout enablement pending explicit provider approval, webhook security and settlement evidence. |
| #150 | Quality / Compliance / Security | Retain food safety, recall and supplier CAPA; supplier master remains Procurement-owned. |
| #246, #290 | Quality coordination only | Do not merge as domain implementation; extract isolated patches and preserve manifests. |

## 4. Status accounting

- KEEP: #289, #288, #287, #286, #285, #284, #279, #216, #215, #163, #150.
- ABSORB: #280, #238, #223, #222, #221, #177, #167, #161, #160, #127, #123, #111, #107, #104, #71.
- BLOCKED: #290, #278, #246, #225, #217, #181, #164, #162, #146, #117.
- SUPERSEDED: none. No item is closed as superseded before replacement equivalence is demonstrated.

## 5. Release blockers and next acceptance

1. Map every manifest path to one of 18 owners, including cross-domain files in #164/#162/#181/#217/#246/#290.
2. For every migration: map version → SQL checksum → PR source → applied history → dependency → replay. Never reapply existing history.
3. Fetch full PR discussion/review submissions and check-run details/artifacts for every nonzero run.
4. Preserve triggers, workflow_dispatch inputs, protected environments, secret references, permissions, concurrency, artifacts and required-check contexts before workflow consolidation.
5. Protect staging branch. GitHub branch read reported protected=false; this is a release-governance blocker.
6. Do not close/merge until each unique file is in a canonical receiver or formally superseded with exact equivalence evidence.

No PR merged/closed, no workflow removed, and no migration applied as part of this inventory update.

## Superseding exact-head update — PR #289, 2026-12-13

The per-PR table above is the original inventory snapshot, not a continuously refreshed live table. The following facts supersede its #289 row and CI/deployment status:

- PR #289 current head: `29697c22a42fa15fcb639c9583e55353f035ee63`; base branch `staging`, base SHA `025072999bc84e23d5fa2509485ab709e45fae9b`.
- Current PR metadata: open, draft, mergeable=true; 51 commits; 36 changed files; 5,865 additions; 148 deletions. The 36-file count is the current PR-level changed-file count, not a claim of only 36 historical file paths across its commit history.
- Current-head inline review threads: 0. Current-head review submissions: 0. The 17-item PR discussion timeline includes issue comments; it is not a review approval.
- Current-head workflow runs (11 total): 10 completed SUCCESS; one disposable local Supabase migration replay remains IN_PROGRESS:
  - 49003321088 — Free disposable backup restore drill — success
  - 49003321065 — Staging REST direct-client deny runtime — success
  - 49003321085 — Disposable local Supabase migration replay — in progress
  - 49003321110 — Staging Kitchen KDS Offline Contract Tests — success
  - 49003321091 — Feature acceptance and Midtrans contracts — success
  - 49003321120 — Procurement requisition contract — success
  - 49003321139 — Server-only table deny-policy contract — success
  - 49003321254 — Procurement receiving contract — success
  - 49003321172 — Free 150-branch PostgreSQL concurrency probe — success
  - 49003321096 — Free quality checks — success
  - 49003321135 — Free CRM disposable database replay — success
- Exact-head Vercel preview deployment: READY; deployment ID `dpl_3sCpqvmADDYQUTNk7Y1UNbfyjzG2`; URL https://dlice-landing-page-ob42ay6tx-dlice8888-7332.vercel.app; deployed SHA `29697c22a42fa15fcb639c9583e55353f035ee63`. READY is deployment evidence only, not authenticated browser E2E.
- The branch currently contains 31 workflow YAML files: 29 original workflows retained plus 2 reusable workflows. The <=18 target remains unmet.
- No new PR was merged or closed; no source PR is declared SUPERSEDED. The full 18-domain absorption and all three E6 journeys remain incomplete.

The historical PR rows for the other 35 PRs remain the baseline inventory. They must be refreshed against their current head/base, review submissions, review threads, workflow runs and artifact evidence before closure or merge. Their previous KEEP / ABSORB / BLOCKED classifications are provisional and do not establish that their unique paths have already been absorbed. Do not discard any path from the manifests.
