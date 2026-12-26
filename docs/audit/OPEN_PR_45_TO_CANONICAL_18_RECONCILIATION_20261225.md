# Open PR reconciliation — exact live inventory (2026-12-25)

Repository: `dlice8888/dlice-landing-page`  
Target: exactly 18 canonical Issues (#322–#339), 18 accountable domain PRs, and one workflow YAML in `.github/workflows/`.  
Safety: Production untouched; Staging release flags remain closed; no business payloads or migrations applied by this reconciliation.

## Live inventory

Source: GitHub REST `GET /pulls?state=open&per_page=100`, fetched 2026-12-25. Result: **45 open PRs**.

| PR | Base | Draft | Preliminary ownership / disposition |
|---:|---|:---:|---|
| #481 | staging | yes | Quality/Security + master workflow governance; umbrella change, not yet a domain PR |
| #480 | staging | yes | Quality/Security migration gate; migration reconciliation contract to 182 |
| #479 | staging | yes | Quality/Security; expected fail-closed BLOCKED semantics |
| #478 | non-staging branch | yes | Delivery/Fulfillment + Finance dependency; POD-based revenue recognition; not Staging-integrated |
| #474 | non-staging branch | yes | Finance + Quality dependency; settlement migration and reconciliation contract |
| #473 | staging | yes | POS/Order/Reseller + migration replay; broad cross-domain integration |
| #472 | staging | yes | POS/Order/Reseller + HR/workforce + migration provenance; broad integration |
| #470 | staging | yes | Admin & Access Control / HR jobdesk workspaces and separated login |
| #469 | staging | yes | Inventory & Warehouse; Owner-authorized catalog mapping |
| #458 | staging | yes | Quality/Security + POS/Finance branch-scoped authorization probes |
| #455 | staging | no | Executive Command Center; domain 01 candidate |
| #453 | main | no | Historical Staging branch PR carrying broad baseline/workflow files; not a domain PR |
| #452 | staging | yes | POS & Checkout; DLC-HQ shared daily SKU capacity |
| #451 | main | no | Historical Staging role-account/workflow baseline; not a domain PR |
| #393 | staging | yes | POS & Checkout; checkout lifecycle replay |
| #378 | staging | yes | Admin/HR workspace preview; overlaps #470 |
| #374 | staging | yes | Quality/Security + UI + POS/KDS E2E contracts |
| #373 | staging | no | ERP shell/navigation + multiple operational and security contracts; cross-domain |
| #363 | main | no | Historical baseline/workflow import; not a domain PR |
| #357 | staging | yes | Quality/Security audit provenance; PR36 disposition evidence |
| #356 | staging | yes | Quality/Security audit provenance; file manifest reconstruction |
| #355 | staging | yes | Quality/Security audit provenance; SQL occurrence/dependency reconciliation |
| #352 | staging | no | Quality/Security governance; canonical ownership and evidence ledger |
| #321 | staging | no | SaaS Tenant Management; GitHub OIDC tenant session broker |
| #306 | staging | yes | Quality/Security + reseller permission acceptance |
| #287 | staging | no | Inventory & Warehouse; owner tenant catalog mapping |
| #285 | staging | yes | Admin & Access Control; public default ACL hardening |
| #284 | staging | yes | Order Management; queue, routing, idempotency, refund and related security dependencies |
| #279 | staging | yes | Procurement & Supplier + Finance settlement/COA dependencies |
| #278 | staging | yes | Quality/Security migration provenance; includes guarded migration apply workflow proposal |
| #225 | staging | yes | Procurement & Supplier; PO approval, invoice intake, three-way match and settlement |
| #222 | staging | yes | SaaS Tenant Management / Quality; Tenant B profile activation pgTAP |
| #221 | staging | yes | BI/Analytics + Quality; feature evidence and audit ledger |
| #217 | main | yes | Finance historical cash workflows + broad historical workflow baseline |
| #216 | staging | yes | Finance; historical cash approval gate and tests |
| #215 | staging | yes | Finance; historical cash backfill/adjustment workflow and migrations |
| #181 | staging | yes | POS & Checkout; HQ manual payment / Midtrans integration |
| #167 | main | yes | Executive Command Center E6 harness; target branch is main, not Staging |
| #164 | staging | yes | Cross-domain initial ERP implementation (Executive, POS, Order, Kitchen, Menu, Inventory, CRM); must be decomposed by domain before canonicalization |
| #160 | staging | yes | Quality/Security + Order/Kitchen/Stock remediation backlog and probes |
| #150 | non-staging branch | yes | Quality/Compliance workflows; disposable QA base branch |
| #146 | non-staging branch | yes | HR & Workforce payroll payout integration; disposable/feature base branch |
| #127 | staging | yes | POS/Order; atomic customer payment proof and order payment lifecycle |
| #107 | staging | yes | Integrations & Automation; environment-validated runtime config |
| #104 | main | yes | Integrations/Security; Production CORS contract, base main |

## 18-domain canonical PR ownership

The 45-PR inventory does **not** yet establish a safe one-to-one set of 18 PRs. Several PRs overlap the same domain, some contain multiple domains, and some target `main` or feature branches rather than `staging`. The following are the canonical issue owners; the canonical PR number remains unassigned until code, migrations, tests, base ancestry and exact-head evidence are reconciled:

| Issue | Canonical domain | Required PR ownership gate |
|---:|---|---|
| #322 | Executive Command Center | isolate executive UI/RPC/approval/E6 changes from cross-domain #164 |
| #323 | POS & Checkout | reconcile #452, #393, #181, #127 and POS portions of #472/#473 |
| #324 | Order Management | reconcile #284, #127 and order portions of #164/#472/#473 |
| #325 | Kitchen & Production | isolate KDS/production from #164 and #373/#374 |
| #326 | Menu & Recipe | isolate menu/recipe from #164 and verify migration provenance |
| #327 | Inventory & Warehouse | reconcile #287/#469 and inventory portions of #164 |
| #328 | Procurement & Supplier | reconcile #225/#279 and procurement portions of #284 |
| #329 | Branch Operations | isolate branch operations from shared baseline and cross-module probes |
| #330 | Delivery & Fulfillment | reconcile dispatch/POD work in #478 with verified seller branch scope |
| #331 | CRM & Loyalty | isolate CRM work from #164 and disposable DB coverage |
| #332 | Finance & Accounting | reconcile #215/#216/#474 and Finance dependencies in #279/#478 |
| #333 | HR & Workforce | reconcile payroll work in #146 and workforce/jobdesk changes in #470/#472 |
| #334 | Franchise & Expansion | no independently verified canonical PR owner yet |
| #335 | BI & Analytics | isolate analytics/evidence reporting from #221 and executive views |
| #336 | Admin & Access Control | reconcile ACL hardening #285 and role/workspace boundaries #470 |
| #337 | SaaS Tenant Management | reconcile OIDC/session broker #321 and Tenant B tests #222 |
| #338 | Integrations & Automation | reconcile runtime config #107 and payment/payroll/provider adapters |
| #339 | Quality / Compliance / Security | consolidate security contracts, P01–P15, BLOCKED semantics, migration provenance and acceptance orchestration without absorbing domain implementation |

## Safe next sequence

1. Create an exact file-level manifest for every open PR, including patch IDs, base/head ancestry, overlapping paths, migration filenames, tests and workflow triggers. This document is the inventory index, not a merge/closure authorization.
2. Select one canonical PR per issue #322–#339 only after splitting multi-domain PRs and porting unique commits/files with conflict and duplicate-migration checks.
3. Do not close any source PR until its complete unique patch set is present and tested in its canonical PR; preserve links and provenance.
4. Convert the 32 Staging workflow entrypoints to one inline master workflow. Do not use `workflow_call` child YAMLs under `.github/workflows/` if the requirement is literally one YAML file. Preserve every trigger, manual confirmation, environment, permission, concurrency, secret boundary, disposable DB isolation, artifact, and PASS/FAIL/BLOCKED/SKIPPED behavior.
5. Validate the single workflow and all 18 domain PRs on exact candidate SHAs. Keep Staging migrations unapplied until reviewed and backed up; keep Production unchanged and release flags false.

## Known hard blockers retained

- Latest recorded Staging migration count: 180 applied vs 182 source; two migrations remain unapplied. Reconciliation contract PR #480 is not evidence of migration application.
- Authenticated E6 is not PASS on a current candidate SHA.
- Official Staging backup/restore preflight evidence is not yet available.
- Protected P01–P15 evidence at SHA `85ff1fa1006483306746911fd4c22f1d052fa5df` must remain immutable and must not be represented as evidence for a different SHA.
- PR #481 remains a draft orchestration proposal; it is not a completed one-workflow conversion.

## First tranche: live changed-file collision audit

Fetched current changed-file inventories from GitHub for PRs #481, #480, #479, #478, #474, #473, #472, #470, #469 and #458. This is a path/blob audit only; it is not yet a complete 45-PR commit/patch manifest.

| PR pair / group | Verified overlap | Safe disposition |
|---|---|---|
| #481 / #480 | Both modify `.github/workflows/staging-migration-reconciliation.yml` and `tests/contracts/staging-migration-reconciliation-contract.test.mjs`. PR #481 contains the 182-source migration contract changes in its own branch. | #480 is a potential source duplicate, but retain it until #481 is integrated and exact content/ancestry plus test parity are proven. |
| #481 / #479 / #458 | Shared tenant-isolation workflow and/or tenant gate contract paths. #481 inlines P01–P15 in its master workflow; #479 changes BLOCKED semantics and runtime probes; #458 changes broader branch-scoped auth/tenant acceptance. | Do not treat #481's inlining as replacement for #479/#458 until all distinct runtime assertions and test contracts are preserved in the master. |
| #478 / #474 / #481 | Shared migration-reconciliation workflow and contract paths. #478 adds POD revenue-recognition migration `20261224120000...`; #474 changes reseller payment settlement migration `20261223160000...`; #481 expects both versions in its 182-source/remote-history gate. | Distinct business migrations remain domain-owned (Delivery #330 and Finance #332); shared workflow edits must be reconciled without dropping either migration contract. |
| #472 / #473 | Both modify `disposable-migration-replay.yml`, `quality-checks.yml`, `docs/STAGING_RELEASE_CHECKLIST.md`, `erp.html`, `index.html`, `login.html`, `supabase/functions/dlice-orders/index.ts`, shared daily-capacity and reseller-settlement migrations, and several shared contract tests. Several common paths have identical blob SHAs across the two PRs, while the order handler, disposable workflow, and reseller runtime test have different blobs. #473 additionally changes `tenant-permissions.ts` and includes further auth/catalog/workspace contracts. | Strong overlap, but not proven duplicate: retain both until commit ancestry and the differing handler/migration/test hunks are reconciled. #473 is the broader candidate for POS/Order/Reseller integration; do not close #472 based on path overlap alone. |
| #470 / #472 / #473 | ERP shell, separated login, jobdesk workspace and shared order handler overlap. #470 adds dedicated business-language/workspace modules and preview contracts; #472/#473 contain login and operational changes. | Separate UI/workspace ownership (#336) from order/tenant runtime ownership (#323/#324); verify rendered viewport and permission matrix before porting. |
| #469 / #287 | #469 adds inventory adapter and owner-mapping contracts; #287 is the earlier inventory owner-mapping PR (full #287 file inventory not included in this tranche). | #469 remains a likely canonical Inventory (#327) candidate; verify #287 unique migrations/tests before disposition. |

### Manifest completion boundary

The ten PRs above have changed-file lists captured, but only the PR pairs explicitly shown have been compared for path/blob overlap. The remaining 35 open PRs still require changed-file, commit ancestry, migration hash, and test/workflow comparison. No source PR was closed by this audit.

## Second tranche: historical baseline and domain overlap

Fetched current changed-file inventories for PRs #455, #453, #452, #451 and #393.

| PR | Verified changed-file evidence | Reconciliation |
|---:|---|---|
| #455 | `erp.html`, `supabase/functions/dlice-orders/index.ts`, and integration-config redaction contract. | Executive UI candidate (#322) is mixed with order-handler and security changes; split by file/hunk ownership before canonical assignment. |
| #453 | Large historical baseline import: 32 workflow entrypoints plus product/docs/audit assets. | This is a workflow/baseline envelope, not a single domain PR. Its workflow payload overlaps #451. |
| #451 | Large historical baseline import with 35 workflow entrypoints and similar docs/product assets. | #451 and #453 share many exact workflow blobs (including branch concurrency, disposable replay, CRM, backup drill, Midtrans, reusable runners, E6 cleanup, HR, KDS, kitchen, owner repair, P0, procurement, identity provisioning, REST deny, CORS, tenant isolation and stock transfer). Differences remain in workflow inventory and versions (e.g. #451 has cashier, migration-history-repair, POS migration reconciliation and reseller E2E entrypoints). Do not close either until all unique workflow behavior is mapped into the single master and trigger parity is proven. |
| #452 | Adds DLC-HQ daily SKU shared capacity migration, SQL test and concurrency script; modifies disposable replay and KDS/POS E2E. | Strong POS & Checkout (#323) candidate. Migration `20261222144721_dlc_hq_shared_daily_sku_capacity.sql` is the same blob seen in #472/#473; preserve the single canonical migration blob and all replay/concurrency tests. |
| #393 | Adds POS checkout lifecycle replay workflow, SQL lifecycle test and contract test. | Distinct POS lifecycle evidence for #323; its workflow entrypoint must be absorbed into the one master without losing lifecycle replay coverage. |

### Revised consolidation implications

1. #451/#453 are historical workflow envelopes with substantial identical blobs but non-identical inventories. They cannot be counted as two of the final 18 domain PRs.
2. #452 is the clearest currently inspected domain PR candidate for Issue #323, subject to ancestry and exact-head CI.
3. #393 carries separate POS lifecycle tests and must be ported into #323 before any source disposition.
4. #455 must be split into Executive UI and integration/order security hunks; do not assign the entire PR to #322.
5. The audit now has changed-file inventories for 15 of the 45 open PRs. Thirty remain uninspected at file level; no full 18-PR mapping or safe closure authorization is claimed.

## Third tranche: workspace, ERP shell, security and provenance

Changed-file inventories captured for #378, #374, #373, #363 and #357.

| PR | Verified evidence | Reconciliation |
|---:|---|---|
| #378 | Adds PRD change matrix and permission review; modifies ERP shell/login; adds workspace preview and business-language modules. The permission matrix and preview module blobs match #470 for several shared files. | #378/#470 are overlapping Admin & Access Control / HR workspace implementations, not safely countable as separate canonical PRs. #378 has additional PRD/permission review and larger UI/test changes; compare hunks and choose one receiver for Issue #336/#333. |
| #374 | Modifies mutation/tenant/P0 workflow contracts, ERP shell, order handler, KDS offline contract, cashier E6 workflow contract, browser smoke and Finance provisioning tests. | Cross-domain acceptance delta. Route UI/KDS to #325, cashier/POS to #323, security contracts to #339, Finance provisioning to #332/#333 after hunk-level split. |
| #373 | Large ERP shell changes, order-handler changes, POS cash reconciliation SQL, integration-config redaction, tenant probes and audit evidence. | Cross-domain integration envelope; not a single canonical PR. Preserve POS cash idempotency and security probes; split executive/workspace shell from transaction and security changes. |
| #363 | Historical baseline import with 35 workflow entrypoints and extensive documentation/assets. Many exact workflow blobs match #451/#453 (e.g. branch concurrency, branch/CRM disposable replay, backup drill, reusable runners, procurement contracts, P0, tenant isolation, stock transfer). Some workflow versions differ. | Historical baseline/workflow envelope, not a domain PR. Its unique workflow deltas must be included in the one-file parity ledger; do not close until trigger-level parity is verified. |
| #357 | Adds extensive PR36 provenance artifacts: canonical owner/blob ledgers, conflict inventory, disposition records, semantic comparison batches, SQL DAG reconciliation and read-only Staging evidence. | Quality/Compliance/Security (#339) provenance evidence. Preserve these artifacts as source evidence; do not overwrite them with the newer 45-PR audit or infer current live PR closure from historical PR36 adjudication. |

### Updated inspected inventory count

Changed-file inventories are now captured for 20 of 45 open PRs: #481, #480, #479, #478, #474, #473, #472, #470, #469, #458, #455, #453, #452, #451, #393, #378, #374, #373, #363 and #357. Twenty-five remain uninspected at file level. This is still a partial manifest: full commit ancestry, per-hunk semantic comparison and migration content hashes are outstanding for every candidate before final 18-PR assignment.

## Fourth tranche: provenance, tenant broker and reseller permission

Changed-file inventories captured for #356, #355, #352, #321 and #306.

| PR | Verified evidence | Reconciliation |
|---:|---|---|
| #356 | Rebuilt PR36 file manifests, source-blob recovery, patch fingerprints and revalidation records. | Quality/Security provenance (#339). Preserve as historical forensic input; do not treat rebuilt manifests as proof of current live PR disposition without revalidation against current branch heads. |
| #355 | Canonical Staging dependency graph, SQL dependency occurrence classification, normalized fingerprints, equivalence dispositions and DAG validation. | Quality/Security migration provenance (#339). This is unique evidence and must remain traceable when migration source manifests are refreshed. |
| #352 | Canonical 18-domain owner map, PRD feature evidence ledger, exact-head disposition, workflow consolidation evidence and provenance slices. | Quality/Security governance (#339). Reconcile its older 41-to-18 assumptions against current 45-open-PR and 32-workflow inventory; do not carry stale counts forward. |
| #321 | Adds Staging GitHub OIDC tenant session broker Edge Function, claims tests, audit migration, Supabase config and extensive tenant runtime/security contracts. | Strong SaaS Tenant Management (#337) candidate. Its workflow/tenant acceptance edits must be ported to the one master without losing branch/tenant session isolation tests. |
| #306 | Adds reseller permission provisioning script and contracts; modifies reseller pricing workflow, tenant gates and tenant-permissions. Several contract blobs exactly match #458, but provisioning script and reseller workflow change are distinct. | Reseller authorization delta belongs with POS/Reseller (#323) or Admin (#336) by responsibility; the permission provisioning and least-privilege contracts must be retained. #306 is not a duplicate of #458 solely because several shared test blobs match. |

### Updated inspected inventory count

Changed-file inventories are now captured for 25 of 45 open PRs: #481, #480, #479, #478, #474, #473, #472, #470, #469, #458, #455, #453, #452, #451, #393, #378, #374, #373, #363, #357, #356, #355, #352, #321 and #306. Twenty remain uninspected at file level. Full ancestry and hunk-level review remains mandatory; this partial inventory does not authorize source PR closure.

## Fifth tranche: Inventory, Admin ACL, Order, Procurement and migration governance

Changed-file inventories captured for #287, #285, #284, #279 and #278.

| PR | Verified evidence | Reconciliation |
|---:|---|---|
| #287 | Adds inventory catalog adapter and owner-mapping edge tests; changes order handler and auth probes. Its adapter and Supabase adapter test blobs exactly match #469, while one owner-mapping contract differs. | #287/#469 are the clearest Inventory (#327) overlap. #469 appears to be the expanded candidate, but compare contract assertions and order-handler hunks before consolidating. |
| #285 | Adds public default ACL hardening migrations/tests, canonical tenant display names, reseller E6 fixture discovery/role-based runner and related workflow changes. | Admin & Access Control (#336) candidate with unique security migrations and reseller test harness. Must retain every migration/test blob and distinguish fixture discovery from mutating E6. |
| #284 | Adds Order Management contract, order cancellation history, stable keyset cursor, branch failover, atomic online-order idempotency, notification outbox and historical cash/Finance migration tests; also includes procurement migrations and ACL changes. | Major Order Management (#324) candidate, but mixed with Finance (#332), Procurement (#328), Admin/security (#336/#339) dependencies. Split migrations by domain; do not port as one opaque bundle. |
| #279 | Adds Procurement supplier invoice intake, three-way AP, settlement, tenant-scoped COA, owner approver, Finance COA and byte-verification Edge Functions; includes historical cash Finance gate and runtime tenant isolation. | Strong Procurement (#328) candidate with Finance (#332) shared dependencies. Migration blob hashes overlap #284 for supplier intake/AP/settlement and historical cash; choose one canonical migration copy and retain all tests/provenance. |
| #278 | Adds guarded approved-migration workflow plus historical cash and procurement migrations/tests. | Migration-governance source for #339 and Finance/Procurement domain deltas. The workflow must not survive as a second YAML; preserve its typed approval, target pinning, backup/preflight and audit semantics in the single master. Its older migration filenames differ from newer #279/#284 versions, so semantic equivalence and source/history provenance are mandatory before dropping either set. |

### Updated inspected inventory count

Changed-file inventories are now captured for 30 of 45 open PRs. Fifteen remain uninspected at file level. Several high-value domain candidates are now clearer (#284 Order, #279 Procurement, #287/#469 Inventory, #321 Tenant, #452 POS), but no final one-to-one 18 PR assignment is safe until full ancestry and SQL semantic migration reconciliation are complete.

## Sixth tranche: Procurement, Tenant B, BI and Finance

Changed-file inventories captured for #225, #222, #221, #217 and #216.

| PR | Verified evidence | Reconciliation |
|---:|---|---|
| #225 | Adds PO approval workflow, Purchase Order adapter, procurement PO migration/tests, supplier invoice intake and three-way AP migrations/tests; order handler, ERP shell and procurement positive E2E also changed. Several migration blobs exactly match #279/#284. | Procurement (#328) candidate. Unique PO approval is not present in #279's inventory and must be retained; shared AP migration blobs must be represented once with provenance. |
| #222 | Adds Tenant B profile activation pgTAP test only. | SaaS Tenant Management (#337) acceptance evidence. Small file count does not mean low importance; retain the Tenant B isolation/profile activation test with #321. |
| #221 | Updates implementation matrix and PRD evidence ledger plus BI/audit report and feature-matrix contract. | BI & Analytics (#335) evidence candidate; reconcile ledger edits with #352 governance and avoid overwriting newer canonical status. |
| #217 | Historical Finance cash workflow baseline plus broad legacy workflow and audit/documentation import. | Not a canonical Finance PR as-is. Its unique historical cash workflows and any triggers must be compared with #215/#216 and folded into Finance #332 or retained as explicitly blocked. |
| #216 | Adds historical cash tender Finance approval gate workflow, migration, SQL tests, contract tests and staging request/backfill scripts. Migration blob exactly matches #284/#279. | Finance (#332) candidate. Keep the approval gate and test suite; ensure the single master preserves separate manual confirmation and never runs historical backfill from PR context. |

### Updated inspected inventory count

Changed-file inventories are now captured for 35 of 45 open PRs. Ten remain uninspected at file level. Shared migration blobs are increasingly clear across #216/#225/#279/#284; use one canonical migration source blob with exact filename/version provenance and keep every domain's independent tests. Do not infer that historical migration files with different timestamped filenames are duplicates without semantic SQL review.

## Seventh tranche: remaining historical domain and provider PRs

Changed-file inventories captured for #215, #181, #167, #164, #160, #150, #146, #127, #107 and #104. This completes changed-file inventory capture for all 45 currently open PRs in the live inventory.

| PR | Verified evidence | Reconciliation |
|---:|---|---|
| #215 | Historical cash backfill and prior-period adjustment migrations, Finance COA Edge Function, protected submit/backfill workflows and tests; also procurement COA/approver migrations. | Finance (#332) candidate with procurement dependency. Keep all historical adjustment approval, materiality and fail-closed backfill behavior; merge with #216/#284 only after migration identity and version provenance checks. |
| #181 | POS HQ manual payment, Midtrans provider/webhook and extensive POS/order/payment/refund/receipt/KDS migrations and tests; includes archived source migration copies and POS payment adapters. | POS (#323) candidate, but contains historical source-archive evidence for Executive (#322), Order (#324), Menu (#326), Kitchen (#325), Finance (#332) and Admin (#336). Decompose by domain and preserve migration archive hashes. |
| #167 | Main-based Executive Approval E6 workflow, migration-apply workflow, passwordless runtime harness and positive Executive approval test. | Executive (#322) acceptance candidate, but base is `main`, not `staging`; port only after branch ancestry and runtime secret boundary review. Preserve E6 confirmation and do not run mutation from this PR context. |
| #164 | Broad initial ERP implementation: Executive, POS, Order, Kitchen, Menu, Inventory, CRM, adapters, many SQL drafts, feature evidence and migration manifests. | Cross-domain parent, not one canonical PR. Its unique code/migrations must be assigned to #322–#331/#335 by module ownership and replay evidence; no wholesale merge/closure. |
| #160 | Adds NOT_VERIFIED remediation backlog and changes order-handler auth probes plus KDS/POS stock positive E2E. | Quality/Security (#339) and POS/Kitchen (#323/#325) dependency. Preserve its explicit NOT_VERIFIED backlog and runtime probe deltas; do not convert unverified features into PASS. |
| #150 | Adds Quality/Compliance workflows, adapters and SQL/pgTAP draft schemas; base is a disposable QA branch. | Quality/Compliance (#339) candidate, but source is draft/disposable and not verified as applied schema. Port only reviewed code/tests; SQL drafts remain non-production until approved migration lifecycle. |
| #146 | Adds Xendit payroll payout v3, payroll Finance clearing, webhook exception and reconciliation code/tests; includes a disposable payroll DB workflow and non-staging base. | HR & Workforce (#333) candidate with Finance (#332) dependency. Preserve provider idempotency, payout reconciliation and webhook exception tests; port into Staging only after provider secret and tenant scope checks. |
| #127 | Adds atomic customer payment proof upload, order expiry/payment lifecycle and stale payment attempt supersession migrations/tests. | POS (#323) and Order (#324) shared payment lifecycle; assign payment/tender proof to POS and order expiry/state transitions to Order, retaining atomicity and idempotency tests. |
| #107 | Adds runtime-config endpoint and staging smoke test plus exact-origin CORS probe updates. | Integrations & Automation (#338) candidate; preserve secret redaction and origin allowlist. Runtime config must not expose service-role or private provider secrets. |
| #104 | Adds Production CORS contract and modifies `verify-superpowers.yml`; base is `main`. | Integrations/Security dependency (#338/#339), not a Staging domain PR. Production remains untouched; port only generic safe contract logic after ensuring no Production deployment or configuration change. |

### Completed changed-file inventory; outstanding semantic work

All 45 open PRs now have a captured GitHub changed-file inventory. This completes path-level discovery only. It does **not** complete:
- full commit ancestry and merge-base comparison against the current Staging target;
- per-hunk semantic porting and patch-id deduplication;
- migration SQL normalized fingerprints, dependency DAG and hosted applied-state reconciliation;
- workflow trigger/permission/environment/secret/artifact parity;
- canonical 18 PR creation/selection and exact-head domain acceptance.

No PR was closed or merged by this inventory pass. No migration or business transaction was applied.

