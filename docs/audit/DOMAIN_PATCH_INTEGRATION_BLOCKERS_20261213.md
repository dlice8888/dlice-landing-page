# Domain patch integration register — 2026-12-13

Repository: `dlice8888/dlice-landing-page`
Staging baseline: `025072999bc84e23d5fa2509485ab709e45fae9b`
Coordinator: PR #289, branch `reconcile/canonical-18-domains-20261212`
Current coordinator head at register creation: `5bfcf53a43c76cf545f79c663095448bced799bb`

## Integration rule

No source PR may be closed or marked SUPERSEDED until every unique path and commit is either (a) present in the receiving canonical domain patch, (b) proven semantically equivalent in the receiving implementation, or (c) explicitly retained as a separate domain-owned PR. Every SQL migration must be version-crosswalked against the 142-row live history; already-applied SQL source restorations are not to be replayed. A mergeable=true API field is not an acceptance decision.

The 36-PR file-level source manifests remain authoritative for unique path lists:
- `PR36_CHANGED_FILE_MANIFEST_20261213_PART1.json`
- `PR36_CHANGED_FILE_MANIFEST_20261213_PART2.json`
- `PR36_CHANGED_FILE_MANIFEST_20261213_PART3.json`

## 18 canonical owners and source PR disposition

Status meanings: KEEP = retain as domain-owned candidate PR; ABSORB = port unique changes into the named owner before closing source; SUPERSEDED = only after exact equivalence proof (none assigned); BLOCKED = do not merge/close until dependency, base, exact-head checks or safety gap is resolved.

| Canonical owner | Source PR(s) | Current disposition | Required integration / blocker |
|---|---|---|---|
| Executive Command Center | #167, #163, #162 | ABSORB #163/#162 into #167; #167 KEEP candidate | #162/#163 are stacked on the oversized Executive/POS branch; reconcile unique UI/RPC/migration/test paths before port. Exact-head CI and E6 acceptance required. |
| POS & Checkout | #181, #161, #223 | KEEP #181; ABSORB #161/#223 | Preserve split tender/offline replay, HQ manual transfer/QRIS, Midtrans status audit. Reconcile Finance tender/receipt/journal contracts and source migrations before port. |
| Order Management | #284, #280, #123, #127 | KEEP #284; ABSORB #280/#123/#127 | #284/#280 use stale base `6abb78ef...`; checkout idempotency and proof-upload PRs use older base `78f929da...`. Rebase/port onto staging only after unique patch + migration diff; authenticated order/payment E2E required. |
| Kitchen & Production | #164 (subset), #290 (subset) | BLOCKED umbrella subsets | Extract only kitchen/KDS/production-owned paths from umbrella diffs; keep raw-material consumption restricted to authorized production batches and sales consuming finished goods. |
| Menu & Recipe | #286 | KEEP candidate | Uses existing Owner-only Edge actions; no migration claimed. Verify current action names/ACL and exact-head Edge type-check + Owner browser acceptance. |
| Inventory & Warehouse | #287 | KEEP candidate | Uses existing service-role-only mapping RPC; no migration claimed. Verify exact-head Edge tests, branch/tenant authorization and inventory mapping from Owner UI. |
| Procurement & Supplier | #279, #288, #225 | KEEP #279; ABSORB #225 into #279; BLOCK #288 pending #279 | #279 is not mergeable and later hardening lacks current-head replay. #288 is stacked on #279 and its verification RPC migration is still only a SQL draft; do not deploy the Edge Function or merge before generated migration + pgTAP + byte-verification E2E. |
| Branch Operations | #164 (subset), #290 (subset) | BLOCKED umbrella subsets | Extract branch checklists, assignments, branch capacity and operations persistence as a separate domain patch; preserve tenant/branch scope and audit. |
| Delivery & Fulfillment | #164 (subset), #290 (subset) | BLOCKED umbrella subsets | Extract delivery proof, provider/webhook, atomic fulfillment and private storage paths; verify storage ACL and reconciliation to order/receipt. |
| CRM & Loyalty | #290 (subset) | BLOCKED | Retain CRM disposable DB replay and domain contracts; establish owner PR and source-path manifest before absorption. |
| Finance & Accounting | #216, #217, #215, #223, #225 (Finance subset) | KEEP #216; ABSORB #217/#223/#225 Finance subset; BLOCK #215 | #215 historical cash backfill is mutation-sensitive; only after Finance Controller approval and OPEN period. #216 current head/base stale and non-mergeable; revalidate hardening and migration provenance. |
| HR & Workforce | #238, #146, #164 (subset) | KEEP #238 candidate; BLOCK #146; ABSORB #164 HR subset | #238 targets main and is a workflow exposure change; #146 introduces Xendit payroll adapter and requires provider/Finance sign-off. Owner onboarding and permission proof remain E6 gaps. |
| Franchise & Expansion | #164 (subset), #290 (subset) | BLOCKED umbrella subsets | Isolate franchise tenant/contract/royalty paths and migration/test ownership before domain PR exists. |
| BI & Analytics | #164 (subset), #290 (subset) | BLOCKED umbrella subsets | Isolate BI ingestion, lineage, freshness and publication paths; do not merge umbrella changes as a substitute. |
| Admin & Access Control | #285, #222, #111, #71, #117 (identity subset) | KEEP #285 candidate; ABSORB #222/#111/#71; BLOCK #117 | #285 default ACL migration is draft and requires exact-head replay/pgTAP. #111/#71 fixture/session changes require OIDC and secret contract review. #117 is a large rebase to main and non-mergeable. |
| SaaS Tenant Management | #117, #107 | ABSORB #107; BLOCK #117 | Reconcile OIDC broker history and environment config; #117 is stale/large and non-mergeable. Do not weaken tenant identity vs channel separation. |
| Integrations & Automation | #104, #238 (CI subset), #290 (workflow subset) | ABSORB #104; BLOCK #290 | Production CORS and Edge function source parity must be reviewed against current staging and production audit-only policy. Preserve all workflow security contracts. |
| Quality / Compliance / Security | #289, #221, #177, #160, #150, #222 (security subset) | KEEP #289; ABSORB #221/#177/#160; KEEP #150 candidate | #289 is Draft coordinator, not the product implementation for all 18 owners. #150 is stacked on old eight-domain workflow branch. Keep security release gates closed pending P01-P09/E6. |

## Remaining PRs and infrastructure / staging disposition

| PR | Current head | Base | Commits | Disposition | Reason |
|---|---|---|---:|---|---|
| #290 | `6ede67f7ccd129a09f07dad64d7a83e939c1824a` | main | 1,587 | BLOCKED | 767 files, 30 workflow files, non-mergeable, wrong base for staging; must not replace domain-specific ports. |
| #289 | `5bfcf53a43c76cf545f79c663095448bced799bb` | staging | 52 | KEEP | Coordinator/evidence PR; Draft; latest docs commit has no CI run yet. |
| #288 | `ed2dd99010346373666a3f99ff56af86524a871b` | #279 branch | 26 | BLOCKED | Depends on #279; migration/RPC is draft only; no settlement acceptance. |
| #287 | `bc8d3c84314c74078ca344d1fb4709e82636a0b7` | staging | 6 | KEEP | Dedicated Inventory candidate; current-head acceptance still required. |
| #286 | `41f228bd21786aa91b6b86ba289c69c0104fc501` | staging | 12 | KEEP | Dedicated Menu/Recipe candidate; current-head acceptance still required. |
| #285 | `26134d17f1e8c7959bde11f31829b5c17d8cf668` | staging | 4 | KEEP | Dedicated ACL/default-privilege migration candidate; draft and replay/review required. |
| #284 | `8da245f983073c668f67556151575fa0a0620414` | stale staging base | 14 | KEEP | Dedicated Order candidate; rebase/port and authenticated acceptance required. |
| #280 | `ddc3280d3912af926e90e62b4fb023d682ab48ce` | stale staging base | 2 | ABSORB | Narrow H-2 validation fix into Order owner after rebase and E2E. |
| #279 | `3ebd2c1afadb255a02f813b611a8defbc08d80b4` | stale staging base | 75 | BLOCKED | Not mergeable; later hardening not validated at exact head; settlement evidence and COA controls incomplete. |
| #278 | `23b28236ed42be331c134c5c763e8ff54b13ed36` | stale staging base | 7 | BLOCKED | Controlled migration port requires fresh provenance and dependency reconciliation. |
| #246 | `025072999bc84e23d5fa2509485ab709e45fae9b` | main | 1,582 | BLOCKED | Staging umbrella branch targeting main; non-mergeable. |
| #238 | `9c2017b0332c23467b5d79408eba6f36e90e7076` | main | 1 | ABSORB | HR E2E workflow exposure belongs to HR/Workforce and must retain protected staging Environment. |
| #225 | `6909a4284549701bccd3f01aa3da64914443f5df` | old staging base | 24 | ABSORB | Supplier procure-to-pay source is ported in #279; prove all paths/migrations absorbed before closing. |
| #223 | `d003089b64a4163558ccd0e475c2e0dc2f63545d` | old staging base | 5 | ABSORB | Midtrans status audit belongs to POS/Finance; prove source and tests retained. |
| #222 | `e4f7eaa7e76d56c2caea79f84195b401283e4913` | old staging base | 3 | ABSORB | Tenant B profile activation security tests belong to Admin/Access and quality gates. |
| #221 | `0f09bf8b437f9fdb9217d538cb5c563fe71ca784` | old staging base | 8 | ABSORB | Audit evidence reconciled into coordinator; preserve unique evidence and findings. |
| #217 | `004f644027f99a17f38a744a4db3e3d613dcb980` | main | 1,227 | ABSORB | Historical cash materiality guard into Finance owner; verify exact migration equivalence. |
| #216 | `56893043df4fdf5dcaa625de56bd387c957c0324` | old staging base | 59 | KEEP | Finance approval gate; current head replay and SoD review required. |
| #215 | `facaa8c566958dafb6a379c9ef141f9e8a8295c0` | old staging base | 71 | BLOCKED | Historical cash backfill is manual, approval/OPEN-period gated; do not dispatch. |
| #181 | `29807a503aa8606e81342de96a16b6a0ff2097a8` | old staging base | 159 | KEEP | HQ manual payment channel; port only after tender/receipt/settlement reconciliation. |
| #177 | `c2dd036883963b8320e6745eeaab422ee27af246` | main | 1 | ABSORB | Six-gate evidence contract into Quality owner. |
| #167 | `d4fb2381644b53cabc59b86f9a5dee0d3e42f1e1` | main | 9 | KEEP | Executive approval E6 candidate; workflow must remain manual/protected. |
| #164 | `80080ea7c21dca746915d4d2d3a6dfe08b44fffb` | stale staging base | 937 | BLOCKED | 39-workflow umbrella; distribute each unique file/commit/migration to 18 owners, never merge as one. |
| #163 | `3d471ea92a715387bb1590eab3e63f11e427e654` | #164 branch | 105 | ABSORB | Executive monitor subset into Executive owner; compare against #167. |
| #162 | `7413af0a9aa5dfce22103e4e209fffe61a2f8543` | #164 branch | 272 | ABSORB | Executive/POS foundations; split paths across Executive and POS owners. |
| #161 | `83d4e1afb7672e77b6d59377749e4ec9df8ae217` | #164 branch | 11 | ABSORB | POS split-tender subset into POS owner; retain offline replay semantics. |
| #160 | `444ebedf3572c583f41b869a6ac19c8c6939b882` | old staging base | 7 | ABSORB | Gap register into Quality owner; preserve unique requirement mapping. |
| #150 | `1814db492b21fc9c8eee06d258fedbc4d9a0f8d4` | eight-domain branch | 53 | KEEP | Quality/CAPA candidate; stale base and exact-head review needed. |
| #146 | `f0a9678a01cb619e8e996b8810ba15c60c45b8ab` | eight-domain branch | 81 | BLOCKED | Xendit payroll payout provider adapter; provider, HR, Finance and security sign-off absent. |
| #127 | `e52ea75a218eedecc513ec52311adaee25f241ba` | old staging base | 43 | ABSORB | Payment-proof atomic upload into Order/Payments owner; preserve idempotency and private storage. |
| #123 | `9024f2ce6067fe4252f5110942017e27ac1ed7b5` | old staging base | 18 | ABSORB | Public checkout idempotency into Order owner; preserve request-key and retry semantics. |
| #117 | `46a00cb6ce09c0440db2c82a5cec75ef7bda5423` | main | 394 | BLOCKED | OIDC session broker rebase is large/stale and non-mergeable. |
| #111 | `016715bfa00d6c400d8320cbd0d2001ff3335ee8` | old staging base | 32 | ABSORB | Replace staging test passwords with OIDC sessions; review secret and environment contract. |
| #107 | `db6c5fe2ab7d4539b9e119b172e2f309aec4303e` | old staging base | 11 | ABSORB | Runtime config into Integrations/SaaS platform; verify staging/production URL fail-closed behavior. |
| #104 | `a510f349b29c257942cb0c5ce418c14c64ebbb88` | main | 7 | ABSORB | Production CORS/source parity into Integrations/Security; production remains audit-only. |
| #71 | `d8bc78dcb4ff1c86ca3207cf608d57785a00b765` | old staging base | 44 | ABSORB | Tenant fixture/OIDC changes into Admin/Access owner; preserve secrets and protected environment. |

## Current execution gates

1. Refresh exact per-PR path manifests, migration sets, commit ancestry, review submissions/threads, and exact-head checks for all 36 PRs. The historical manifests are retained but are not by themselves proof of current head status.
2. Build domain receiver patches and prove path-level absorption. Do not close source PRs until path coverage and migration equivalence are machine-checked.
3. Workflow reduction remains incomplete: 31 YAML files (29 original plus 2 reusable) remain. No workflow deletion is authorized until required-check IDs, trigger filters, environments, secrets, permissions, concurrency, artifacts and manual mutation guards are contract-equivalent.
4. Staging migration history is 142 applied; no migration is to be replayed. Any new migration must be generated with Supabase CLI in a repository checkout, reviewed, replayed on disposable Postgres, and applied to staging only through the protected/manual release workflow.
5. Authenticated browser execution is unavailable in the current tool connection; GitHub workflow dispatch and protected staging environment approval are also unavailable. No E6 is claimed.
6. Supabase Auth leaked-password protection remains disabled; branch protection status could not be read with current GitHub App permissions. Both are release blockers.
7. Standard Buyer, Reseller and Owner/Workforce remain NOT E6. Release gates remain false.

Status: PARTIAL. No source PR was closed or merged, no workflow was deleted, no migration was applied, and no staging/production business data was mutated by this register update.
