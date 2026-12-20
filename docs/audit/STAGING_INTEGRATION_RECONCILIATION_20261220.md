# Staging Integration Reconciliation — 2026-12-20 (refresh)

## Scope and safety boundary

Repository: `dlice8888/dlice-landing-page`  
Current Staging HEAD at verification: `e0cfcfaad3b77c560f998aae683bba3ccf73f86f`  
Supabase target: `higoadrzxnhzbbwhdbmh` (`dlice-staging`, PostgreSQL 17, ACTIVE_HEALTHY).

This is a read-only reconciliation refresh. No hosted Staging or Production schema/data was mutated. Production remains audit-only. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## Complete GitHub PR inventory

GitHub REST inventory was paginated across all pull requests in the repository. The repository's actual PR numbers run from #1 to #387, but PR numbers are not contiguous.

| Scope | Actual PR records | Open | Closed | Merged | Closed unmerged |
|---|---:|---:|---:|---:|---:|
| Entire history (#1–#387) | 366 | 48 | 318 | 224 | 94 |
| Requested range (#71–#378) | 289 | 47 | 242 | 162 | 80 |

These are repository-state counts, not a feature-completion score. A merged PR is not proof of runtime integration or E6. A closed-unmerged PR is not automatically safe to reopen. Each PR still requires file-level delta, commit ancestry, dependency, migration, and test disposition.

### Reopen/close policy

- Reopen only a closed, unmerged PR when its unique required delta is still absent from the canonical receiving branch and its branch can be reconciled safely.
- A merged PR cannot be reopened as the same PR. Create a corrective PR if merged functionality is incomplete.
- Close an obsolete PR only after its unique delta is proven absorbed by a better canonical PR/commit, or its disposable/audit-only purpose has been completed and its evidence retained.
- Do not bulk reopen, bulk close, bulk merge, or merge the divergent `main` and `staging` branches wholesale.

### Recent disposition examples

- #385 is merged into current Staging and restores the canonical source files for already-applied pricing/reseller migration versions.
- #386 is closed unmerged and superseded by #385; do not reopen it.
- #379 is this audit checkpoint. It has been refreshed from its stale initial snapshot. Keep it Draft until the complete PR-by-PR file/commit disposition and remaining acceptance gates are complete.
- #371 and #360 remain closed as disposable/superseded test work respectively; their historical evidence should remain traceable.
- #377 remains a Draft Finance tenant-attribution change; its exact-head migration replay, tenant-negative tests, and historical reconciliation must be completed before merge.
- #372 remains an audit/provenance candidate; rely only on its refreshed evidence at the current Staging HEAD.
- #373/#374/#378 remain UI/workspace integration candidates; overlapping paths and base commits must be reconciled before merge.
- #246 is a broad Staging promotion envelope and must not be merged wholesale.

## Branch and release controls

- Current `staging` HEAD: `e0cfcfaad3b77c560f998aae683bba3ccf73f86f`.
- Current compare: `main` and `staging` are diverged; Staging is 1,870 commits ahead and 66 behind main.
- Do not merge the branches wholesale. Reconcile owner PRs and unique file deltas against current Staging.
- Branch protection metadata reports protection disabled; required checks and review protections must be addressed before release.
- Current Staging push workflows on the exact HEAD:
  - Free quality checks — SUCCESS (run 50626023773).
  - Free CRM disposable database replay — SUCCESS (50626023809).
  - Disposable local Supabase migration replay — SUCCESS (50626023749).
  - Staging Kitchen KDS Offline Contract Tests — SUCCESS (50626023819).
  - Feature acceptance and Midtrans contracts — SUCCESS (50626023765).
  - Staging E6 fixture-cleanup workflow — FAILURE (50626022677); Actions API returned zero jobs. Treat as unresolved workflow-level evidence, not a passing cleanup test and not proof of a failing assertion.
- These runs do not establish authenticated Staging E6 or P01–P09 on this exact HEAD.

## Migration source/history reconciliation

Current exact-head inventory:
- 168 SQL files under `supabase/migrations/`.
- 168 applied migration-history records in hosted Staging.
- 168 exact version-prefix matches.
- 0 source-only versions.
- 0 applied-history versions without source.
- 0 duplicate migration version prefixes.

This supersedes the earlier stale finding of 167 source files, 168 history rows, two source-only versions, and three applied-only versions.

### Provenance correction by PR #385

PR #385 merged at current Staging HEAD `e0cfcfa...`. It:
- Restored canonical source files for the three already-applied versions:
  - `20261219190557_pos_owner_price_policy_snapshot.sql`
  - `20261219190606_reseller_catalog_owner_mapping.sql`
  - `20261219190649_reseller_catalog_owner_mapping.sql`
- Archived the two later-timestamped candidate files under `docs/migration-source-archive/20261220/`.
- Added migration alias/source parity contracts.
- Ran six exact-head workflows successfully: quality, CRM disposable replay, Finance Controller provisioning, Feature acceptance/Midtrans, Kitchen KDS/Offline, and disposable migration replay.

The two reseller history entries have different version prefixes but the same history name. This is not a duplicate version; still verify their distinct version-to-body provenance and intended idempotent alias semantics in the migration contract. The archived candidate SQL files are not active migrations and must not be applied.

Migration source/history version parity is now clear. It does not by itself prove every migration's business semantics, RLS/ACL correctness, runtime use, or E6 acceptance.

## Supabase Staging — read-only operational reconciliation

Project `higoadrzxnhzbbwhdbmh` is ACTIVE_HEALTHY. All 253 public tables returned by the current table inventory report RLS enabled. RLS enabled does not prove that policies, grants, views, SECURITY DEFINER functions, Edge routes, or tenant predicates are correct.

### Payments, POS, and Finance

Read-only SQL on current Staging returned:

| Check | Result |
|---|---:|
| `payment_records` | 6 |
| Paid payment records without settlement item | 3 |
| Amount of those paid/unsettled records | Rp660,000 |
| `pos_sales` | 130 |
| Paid POS sales without tender | 7 |
| Paid POS sales without receipt | 7 |
| Paid POS sales without matching `pos_sale_payment` journal | 7 |
| `finance_journal_entries` | 166 |
| Journal rows with `tenant_id IS NULL` | 166 |

A separate read-only source mapping check found:
- 100/100 `pos_sale_payment` journal rows map to POS sales whose branch has a tenant.
- 66/66 `pos_manual_settlement` journal rows map to settlements whose tenant is populated.
- No other journal source types were present in the 166-row set.

This gives a deterministic source-side candidate mapping for all 166 Finance rows. It is not permission to mutate historical rows. No tenant backfill, POS backfill, settlement repair, or synthetic transaction was performed. Before any repair, produce row-level dry-run output, assert branch/tenant consistency, define reversibility and audit logging, and obtain explicit Staging mutation approval.


### Finance source mapping — row-level negative checks
A second read-only query checked source presence, branch attribution, and tenant consistency for all 166 journal rows:
- 0 POS payment journals with a missing source sale/tenant.
- 0 POS journal branch mismatches against the source sale.
- 0 settlement journals with a missing source settlement/tenant.
- 0 settlement-item tenant mismatches against the settlement tenant.
- 0 settlement journal branch mismatches against linked sales.

This strengthens the deterministic dry-run candidate for tenant attribution but does not authorize or perform an UPDATE. The historical `tenant_id` values remain NULL until a separately approved, audited, reversible Staging repair is run.

### Business lifecycle evidence

The following live row counts are zero:
- `reseller_sales_orders`
- `inventory_stock_ledger`
- `finished_goods_movements`
- `production_batches`
- `purchase_requisitions`
- `purchase_orders`
- `purchase_receipts`
- `order_notification_outbox`

Other schema objects exist, but these zero-row lifecycles are not proven operationally. Required authenticated positive workflows include Reseller order/approval/settlement; Raw Material → WIP → Finished Goods; KDS production batch linkage; Finished Goods inventory posting and POS consumption; procurement requisition → approval → PO → receiving → invoice match → supplier settlement; and order notification outbox delivery.

### Security and Edge Function checks

Supabase issue checks currently report:
- Leaked-password protection disabled.
- `public.pos_resolve_tenant_account_type(uuid)` is SECURITY DEFINER and executable by `authenticated`. This is an **intentional, documented ACL**: migration `20261215190335_pin_tenant_account_resolver_execute_acl.sql` revokes PUBLIC/anon and grants authenticated only; the function checks `auth.uid()`, active tenant membership or platform-owner metadata, and uses an empty search_path. The pgTAP ACL test explicitly asserts authenticated allowed, anon denied, and service_role denied. Do not revoke authenticated EXECUTE blindly. The remaining evidence gap is authenticated cross-tenant negative runtime testing, not an unknown intended ACL.

Live `dlice-orders` is ACTIVE v120 with `verify_jwt=false`. Handler-level authentication and action authorization must be verified for every route; do not infer safety from CORS or the global JWT setting. Other active webhook functions with `verify_jwt=false` require provider-signature verification and route-specific review.

## Domain acceptance status

No domain is certified DONE solely from schema presence, migration parity, static contracts, or green disposable CI. The following remain unaccepted until authenticated runtime evidence and reconciliation exist:

- POS/Payment/Finance: resolve 7 paid sales without tender/receipt/journal and 3 paid payment records without settlement item; reconcile sale totals, tender allocation, immutable receipt, settlement, cash drawer, refund, stock movement, and balanced Finance journal.
- Owner pricing/Reseller: verify Owner publication, effective date/scope, immutable order price snapshot, quantity tiers, reseller catalog mapping, H-2/cutoff, approval, payment, and a complete authenticated reseller E6.
- Inventory/Kitchen: prove Raw Material → WIP → Finished Goods, stock ledger, KDS production-batch linkage, and POS consumption of Finished Goods only.
- Procurement: prove requisition → approval → PO → receiving → invoice three-way match → supplier settlement → Inventory/Finance posting.
- Order Management: prove routing, capacity, idempotency, state transitions, cancellation/refund, notification outbox and delivery.
- HR/Workforce: prove employee lifecycle, position-based workspace access, branch assignment, and action-level allow/deny.
- SaaS tenant/security: execute authenticated P01–P09 and required expanded probes; no skipped/blocked probe may be represented as PASS.
- Executive/BI/CRM/Franchise/Delivery/Quality: map each feature to UI, DB entity/relation, RLS/ACL, API/RPC, test, runtime event, and reconciliation evidence.

## Required next sequence

1. Complete the 366-PR file-level inventory: all 48 open PRs and 94 closed-unmerged PRs; map each unique delta to one of 18 canonical domains, current Staging commits, migration files, and tests. Keep merged PRs as provenance; corrective work uses new PRs.
2. Refresh each candidate against current Staging HEAD; identify stale bases, cross-PR path overlaps, stacked dependencies, and already-absorbed changes. No bulk merge.
3. Produce and review a row-level dry-run Finance tenant attribution mapping for all 166 rows; separately reconcile the 7 POS and 3 payment/settlement exceptions. Do not invent or overwrite historical transaction evidence.
4. Complete authenticated P01–P09; run POS, Reseller, Kitchen/Finished Goods, Procurement, and Finance positive E2E workflows with exact-head DB reconciliation.
5. Resolve Supabase security warnings and verify all Edge Function route authorization and webhook signatures.
6. Merge canonical domain PRs sequentially only after exact-head quality, disposable migration replay, pgTAP/RLS/ACL, runtime E2E, and dependency checks pass.
7. Apply migrations to shared Staging only after source parity, full replay, dependency review, rollback plan, and explicit Staging mutation approval. Production remains audit-only.

## Acceptance rule

A feature is DONE only when its UI, API/RPC, database entity/relations, RLS/ACL, tests, and runtime evidence are linked and verified. E6 requires an authenticated business transaction plus matching database reconciliation. A successful disposable replay, static contract, preview deployment, or workflow with skipped/unavailable jobs is not a substitute for E6.


---

## Execution addendum — 2026-12-20 (after explicit Staging mutation approval)

The user explicitly authorized Staging mutations with `confirm_staging_mutations=true`. Production remains audit-only.

### Current Staging baseline recheck

- Project `higoadrzxnhzbbwhdbmh` is `ACTIVE_HEALTHY`, PostgreSQL 17.11.
- Hosted migration history contains **168 applied migrations**, latest version `20261219190649`.
- Current catalog has **256 public tables** and **313 public functions**. This replaces the older table count in the original checkpoint; it is a fresh catalog count, not a functional-completion score.
- The migration history and PR #379's 168-file source-parity report agree on 168 versions. No new migration was applied in this execution because no pending, reviewed migration was established as safe to apply.
- `main` and `staging` remain diverged: Staging 1,870 commits ahead and 66 behind main. No branch promotion or bulk merge was performed.

### Completed Staging data repair — Finance tenant attribution

A source-backed, idempotent attribution repair was executed on `finance_journal_entries`:

- 100 `pos_sale_payment` journal rows received `tenant_id` from the source POS sale's branch tenant.
- 66 `pos_manual_settlement` journal rows received `tenant_id` from the source `payment_settlements.tenant_id`.
- The update was constrained to rows with NULL tenant attribution and matched source records. For POS sales, the journal branch had to equal the source sale branch.
- The subsequent independent verification query returned:
  - 166 total journal rows.
  - 0 rows with NULL `tenant_id`.
  - 100 attributed POS-sale journal rows.
  - 66 attributed settlement journal rows.
  - 0 POS-sale tenant mismatches.
  - 0 settlement tenant mismatches.

No journal amount, debit/credit account, date, source type, source ID, status, or business transaction was changed. The existing journal-period guard permits this tenant-only correction; all 166 rows were posted with no linked fiscal period. This is a Staging data repair, not a migration-history change.

### Remaining reconciliation exceptions — not fabricated

Fresh Staging checks after the Finance repair still identify:

- **3 paid online bank-transfer payment records without settlement items**, total Rp660,000. They are legacy order records 1–3; each has a payment proof and verified timestamp, but no branch assignment. There is no trustworthy provider settlement batch/item mapping to create settlement rows without inventing financial evidence.
- **7 paid POS sales without tender, receipt, or matching Finance journal.** These are QA transactions of Rp100 each, cash, each with one sale item. They must be resolved through the canonical POS finalize/repair workflow or explicitly classified as disposable fixtures with retained evidence. No synthetic tender, receipt, or journal was inserted.
- Zero live rows remain in reseller orders, inventory stock ledger, Finished Goods movements, production batches, purchase requisitions, purchase orders, purchase receipts, and order notification outbox. The schema is present, but these business lifecycles still lack live positive transaction evidence.

### Security warning disposition

- Leaked-password protection remains disabled at the Supabase Auth platform level.
- `public.pos_resolve_tenant_account_type(uuid)` is SECURITY DEFINER and executable by `authenticated` by design. The Staging migration and pgTAP contract explicitly require this ACL and deny PUBLIC/anon/service_role; the function checks `auth.uid()` plus active tenant membership or platform-owner metadata and sets an empty search_path. No ACL change was made. Authenticated cross-tenant negative runtime tests remain required.
- No release flags were changed. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain mandatory.

### Tests and changes in this execution

- Finance tenant attribution: post-update SQL verification **PASS** (166/166 attributed, 0 nulls, 0 mismatches).
- Migration application: **not run**; hosted history is already at 168 applied versions and no reviewed pending migration was selected.
- P01–P09 authenticated acceptance and business E6: **not run / not proven** on this execution.
- No PR was merged, reopened, or closed. No Edge Function was deployed. No Production resource was changed.

### Updated next actions

1. Reconcile the 7 QA POS sales through a controlled test-fixture cleanup or canonical transaction-finalization path; preserve the transaction evidence and avoid synthetic financial postings.
2. Resolve the 3 legacy online payments using their payment-proof and bank-settlement evidence; do not create settlement items without matching bank/provider evidence.
3. Complete the per-PR inventory and delta mapping for all PRs #1–#379; this execution does not certify that audit complete.
4. Run authenticated P01–P09 and domain E6 workflows, then merge only exact-head, dependency-ordered canonical PRs with successful replay and reconciliation.


---

## PR file-manifest sweep — 2026-12-20

The changed-file manifest retrieval has now been run for every integer PR number in #1–#379. The result is **358 actual PR manifests retrieved**; the 21 non-existent numbers were #34, #45, #170, and #322–#339.

| Scope | Actual PRs with changed-file manifests | Non-existent numbers |
|---|---:|---:|
| #1–#70 | 68 | 2 |
| #71–#379 | 290 | 19 |
| #1–#379 | **358** | **21** |

Current status inventory for the requested range #71–#379: 290 actual PRs, 48 Open, 162 Merged, and 80 Closed-unmerged. For #1–#379: 358 actual PRs, 48 Open, 218 Merged, and 92 Closed-unmerged. These status counts are inventory only.

### What this sweep establishes

- A changed-file list is now available for every actual PR in #1–#379.
- It identifies exact path overlap, migration-file collisions, repeated workflow snapshots, and broad stacked branches.
- It does **not** yet establish semantic equivalence, whether each function is present on current Staging, correct runtime call paths, test pass status on exact HEAD, or business E6. The functional trace and disposition remain incomplete.

### High-risk overlap / consolidation clusters identified from manifests

- Early foundation and timestamp-alias snapshots: #1–#2, #4/#9, #11/#12, #14/#15, #16/#17, #19/#20, and #21/#22.
- Branch operations, Owner bootstrap, Command Center, worker identity and RPC ACL: #76/#103, #77/#105, #78/#102, #86/#90/#98, and #99/#106.
- Large Staging/QA workflow snapshots: #115/#116/#117; #217; #246; #277; #290; #361; and #363. These contain broad overlapping workflow, migration, docs, and application snapshots and must not be merged wholesale.
- Domain implementation snapshots and later ports: #138/#141; #143; #144/#145/#152/#153/#164/#171; #179/#180/#181; #194/#195; #198–#201; #224/#225; #284/#344/#350.
- Inventory / Finished Goods / Procurement / Kitchen overlap: #286, #295, #298–#305, and #307–#318. These must be reconciled as one dependency graph (Inventory v2 → UOM/bin/transfer/replenishment → Finished Goods bridge → Kitchen batch linkage → Procurement receiving/AP), not merged as independent snapshots.
- Order Management ports and forward migrations: #284/#344/#350/#351.
- Pricing/reseller owner mapping: #362 and its successor/source-provenance work #385; do not reapply already-applied historical versions.
- Current workspace and tenant acceptance overlap: #373/#374/#378. These share ERP UI and authorization surfaces; reconcile by canonical workspace/permission model before merge.

### PR-number gaps

The following numbers are not PRs in this repository and should not be reopened or treated as missing work: #34, #45, #170, and #322–#339.

### Next audit layer

The remaining work is semantic and runtime verification for all 358 PRs:
1. Fetch each PR's title, state, head/base SHA, merge result, commit ancestry, reviews, and exact-head checks.
2. Compare each unique file delta with current Staging and map it to the canonical owner among 18 domains.
3. Read the actual changed SQL, Edge Function, adapter, UI, and test bodies for each functional delta; identify absorbed, superseded, conflicting, or still-missing behavior.
4. Validate migration version/body provenance and dependencies, not merely filename-prefix equality.
5. Run or verify exact-head tests and authenticated positive/negative E2E. Only then decide keep, integrate, reopen, or close.

No PR was bulk reopened/closed/merged in this sweep. The 358-manifest coverage is a completed inventory layer, **not** a completed end-to-end audit.


### Additional tenant-resolver claim-context probe — 2026-12-20

A read-only PL/pgSQL probe set transaction-local JWT claim context for an active tenant member and exercised the live resolver:
- Positive path: the user's own active tenant resolved to an account type.
- Negative path: a different active tenant with no membership for that user raised the expected insufficient-privilege error.
- Result: **PASS** for the function's membership-boundary logic under transaction-local JWT claim context.
- ACL independently verified: authenticated EXECUTE = true; anon = false; service_role = false.

This is a database claim-context contract probe, **not** a signed-token HTTP request or authenticated browser E2E. P01–P09 and full tenant runtime acceptance remain outstanding.


---

## Verified implementation follow-up — PR #388 / Finance tenant attribution

- PR #388 merged into Staging: merge commit `66b26d77303c3fd094af5cd7f2dc5e11bf06a054`.
- Exact-head CI at `46dde5d8c8cf09fd8197ffef9fb92e9d6f0578a2`: disposable local Supabase migration replay **PASS**; pgTAP executed within that replay **PASS**; Free CRM disposable replay **PASS**; Free quality checks **PASS**; Feature acceptance/Midtrans contracts **PASS**; Kitchen KDS offline contracts **PASS**.
- Finance Controller provisioning workflow contract passed, but actual provisioning job was **SKIPPED**; it is not counted as an executed provisioning test.
- Migration applied to Staging under version `20261220145758` (`finance_pos_journal_tenant_attribution`).
- Post-migration Staging verification: trigger installed; helper direct EXECUTE denied to anon/authenticated/service_role; Finance journals 166; NULL tenant journals 0.
- Rollback-only Staging trigger probe: all seven paid POS QA sales without existing journal inherited the authoritative branch tenant; an attempted foreign-tenant journal insert was rejected; post-rollback QA probe rows = 0.
- Existing 166 journal rows were not rewritten by the migration. Historical repair was already separately performed and rechecked.
- PR #377 closed as superseded by #388; provenance and unique functional delta retained. The older workflow edit from #377 was intentionally not carried because it removed safer startup diagnostics.
- Production was not changed.

This closes the narrow POS journal tenant-attribution defect and its prevention control. It does not close the broader seven POS sales' tender/receipt/finalization workflow, three paid online payment settlement-item gaps, P01–P09, or E6.


## Semantic / migration trace — initial PR cohort #1–#20

This is a focused first cohort, not yet the full 358-PR semantic audit.

| PR | Change class | Staging evidence / disposition |
|---|---|---|
| #1–#3 | Early ordering backend, catalog, Indonesian operational copy | Closed as incorporated into staging history; PR bodies say their heads are ancestors of the staging integration branch. Do not reopen absent a unique delta. Current `admin.html`, `index.html`, and `dlice-orders` exist on Staging. |
| #4 | Free hardening, rate limit, privacy-safe funnel, payment verification and atomic operational status | Merged. All four source migrations are represented in Staging applied history: `20261019183939`, `20261019184047`, `20261019185240`, `20261019185629`. Current `dlice-orders` and quality workflow exist. |
| #5 | Internal-table RLS / service-role policy | Merged. Canonical Staging migration `20261020160307_lock_internal_table_rls` is present in applied history and source file exists on Staging. |
| #6 | 23-item readiness documentation | Merged documentation-only. It does not represent implementation of all 23 items. |
| #7 | Staging release contract tests | Merged. `scripts/staging-release-contract-tests.mjs` and quality workflow exist on Staging. These are source contracts, not authenticated E2E. |
| #8 | PRD master documentation sync | Merged documentation-only; current `docs/PRD_MASTER.md` exists. |
| #9 | Duplicate free-hardening integration branch | Closed after 13/14 files were identical to Staging and the remaining workflow was older. No need to reopen; preserve newer Staging workflow. |
| #10 | Release contract / Edge Function source overlap | Changed-file manifest exists; current test script and `dlice-orders` source exist. Exact PR state and unique semantic delta need a separate issue-level check before formal closure. |
| #11 | Safe operational retention and RPC ACL | Merged. Canonical applied migration `20261020171825_safe_operational_retention_and_rpc_acl` exists. |
| #12 | Merged; retention migration source-history alignment | Reconciles source filename to the applied Staging version `20261020171825` and updates the release contract test. Filename/test-only parity; no SQL reapplication. |
| #13 | Staging implementation audit | Merged documentation-only; not runtime acceptance. |
| #14 | Responsive Staging experience and catalog | Merged. Canonical catalog migration `20261020185740_align_product_copy_and_prices` exists in applied history; current `index.html` exists. |
| #15 | Catalog migration-history alignment | Merged; reconciles source filename to already-applied Staging version `20261020185740`. No SQL reapplication. |
| #16 | Multi-branch POS/ERP foundation | Merged. Canonical applied migration `20261020193327_multi_branch_pos_erp_foundation`; current `erp.html` (353 KB) and `dlice-orders` exist. The PR body itself limits the claim: 150 branches are planned placeholders, not active branches; routing, BOM consumption, supplier receipt automation, payroll/tax, refunds and full settlement remain gated. |
| #17 | Multi-branch foundation migration-history alignment | Merged; source migration renamed to already-applied version `20261020193327`. No second application. |
| #18 | ERP branch isolation and job-based permissions | Merged follow-up. Current `erp.html` and `dlice-orders` exist. This establishes code presence, not P01–P09 or authenticated browser acceptance. |
| #19 | ERP foreign-key supporting indexes | Merged. Canonical applied migration `20261020193920_index_erp_foreign_keys` exists. |
| #20 | ERP index migration-history alignment | Merged; reconciles source to already-applied version `20261020193920`. No reapplication. |

### Cohort #1–#20 conclusions

- No reason to reopen #1–#9 or #13–#20 solely because they are Closed: their source deltas are represented by current Staging files or canonical applied migration history, with the caveats above for #10/#12.
- Do not infer 150 operational branches from the #16 planned placeholders.
- Migrations #14/#15, #16/#17 and #19/#20 are examples of implementation plus history-alignment PR pairs; apply only the canonical version already recorded in Supabase.
- #10 and #12 are merged. #12 is a filename/test parity PR for the already-applied #11 migration; no reapplication. No bulk close/reopen action taken.
- Presence of code/migrations does not prove all functions are connected to UI, that authenticated authorization is correct at runtime, or that E6 transaction reconciliation passed.


## Semantic / dependency trace — PR cohort #21–#40

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #21 | Closed-unmerged; order/fulfillment/production/Finance schema foundation | Its head is behind current Staging with 0 unique commits ahead. The two core migrations `20261020194817` and `20261020195004` are in Staging history. Do not reopen; its original body correctly warned that receiving/production RPCs were not yet wired at that time. Later workflow slices must be independently accepted. |
| #22 | Closed-unmerged; broad UI/API wiring for checkout, fulfillment, production, settlement, refunds and fiscal controls | Head compare shows one commit ahead but 1,728 behind; the only compare paths are an audit document and `index.html`. The audit document is byte-identical to current Staging; its `index.html` is an older 47,969-byte version versus current 49,424-byte version. Core migrations and Edge Function are present on Staging. No reason to reopen wholesale; the old UI snapshot is not a safe integration source. Preserve the explicit outstanding browser/E2E and provider-refund limitations from its PR body. |
| #23 | Responsive UX and motion | Merged. Treat as UI refinement, not operational workflow acceptance. |
| #24 | CORS, branch assignment, permissions and timezone hardening | Merged. PR body records applied Staging migrations `20261021150339`, `20261021151246`, `20261021151524`; at its checkpoint it reported 27/27 internal tables with restrictive deny policies and 0 direct client SELECT grants. Current exact-head negative/runtime checks still need revalidation; historical checkpoint is not current acceptance. |
| #25 | 18-domain evidence audit | Merged documentation-only; its own body says coverage estimates are not completion claims. |
| #26 | Branch opening/closing checklists | Merged. Body reports migration `20261021182634`, active Edge Function v35, CORS and unauthenticated/direct-Data-API denials. Historical evidence is not proof current exact-head behavior. |
| #27 | Stock transfer and cycle count | Merged. Body reports migration `20261022124132`, Edge Function v37, restrictive RLS/ACL and idempotent terminal transitions. Still requires current authenticated transfer/count E2E and ledger reconciliation. |
| #28 | Exact-origin CORS contract | Merged source/contract change. Its body explicitly requires secret configuration and authenticated browser E2E; do not treat source checks alone as release acceptance. |
| #29 | Superpowers submodule and engineering workflow | Merged tooling-only. The submodule verification run passed; it does not implement FnB business workflows. |
| #30 | P0 security + P1 stock integration | Merged to Staging at `ac7035ebb770a6c43ed2d5fa938669d8f4a14186`. PR body records 30 security PASS, browser smoke PASS, quality/contracts PASS, Vercel Preview READY, deployed Edge Function v48 and role/branch negative checks. This is a useful historical vertical-slice acceptance checkpoint, not current 150-branch or all-domain E6. |
| #31 | Next workflow acceptance gate | Closed-unmerged; its two unique paths are not present on current Staging. It recorded 21 PASS/0 FAIL using QA identities and impossible-UUID mutation probes, but it was a test gate rather than a business implementation. Keep closed pending review of whether later P01–P09 and domain E2E supersede its coverage; do not reopen merely to merge an old test harness. |
| #32 | CORS exact secret allowlist | Merged. Runtime secret value and current deployed endpoint must be verified independently; PR body said secret confirmation/runtime probes were still required. |
| #33 | 18-domain staging evidence map | Merged documentation-only; estimates are not acceptance. |
| #35 | PO receiving line-ID/API/UI contract and positive E2E harness | Merged. It identifies a real API-to-form contract defect and adds an explicit Staging mutation-gated positive P2P test. Retain its E2E as a required workflow check; do not infer it ran successfully merely from merge. |
| #36 | Purchase requisition → approval → draft PO | Merged source implementation and contracts. PR body says shared Staging migration/deploy and authenticated positive/negative E2E were still required at its checkpoint. |
| #37 | Runtime CORS workflow gate | Merged; historical gate targeted Edge Function v52. Current exact-head workflow must be verified before release. |
| #38 | Older requisition-to-stock harness | Closed-unmerged explicitly because the harness changed; #39 is its replacement. Its test file differs from the current Staging file; do not reopen the stale harness. |
| #39 | Updated requisition-to-stock harness | Merged; adds Owner-only reconciliation and lifecycle audit assertions. It is the successor to #38. |
| #40 | Kitchen/KDS, offline POS and SaaS branch-platform vertical slice | Merged. Strong historical E2E evidence on commit `27f50b513ed6b8348baf76f333c25460f21d2d81`: POS → payment → KDS served, idempotent/offline replay, recipe stock movements and sales/KDS/stock/audit reconciliation. It explicitly did not certify tenant onboarding, browser fault injection, backup/restore, or 1/10/50/150 branch load/recovery. |

### Cohort #21–#40 conclusions

- #21 is fully behind current Staging; #22's remaining UI snapshot is older than current Staging and its audit doc is identical. Neither warrants mass reopening.
- #38 is explicitly superseded by #39. #31's old harness is not present on Staging; decide on its test coverage through the current acceptance matrix, not by reviving the old workflow.
- #35/#36 are the important Procurement source/API/UI path; their historical PR merge status does not replace current authenticated PO receiving and requisition E2E.
- #40 provides valuable historical E6-like reconciliation for one POS/KDS/stock slice, but does not close current tenant isolation, 150-branch readiness, Finished Goods separation, or all 18 domains.
- No PR in this cohort was reopened or newly closed during this review.


## Semantic / security trace — PR cohort #41–#70

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #41 | Merged; exposes staging-only E2E workflows from default branch | Workflow entry-point change only; body explicitly says no workflow was dispatched by this PR. Keep as CI plumbing, not business E2E evidence. |
| #42 | Merged; explicit deny-all policies for server-only tables | Migration is represented in Staging history as `20261027112330_explicit_deny_policies_server_only_tables`; later source/history reconciliation #59 aligns its canonical filename. |
| #43 | Closed-unmerged; scheduled Procurement E2E | Explicitly superseded by merged #44 because the repository default branch is `main`, not `staging`. Do not reopen. |
| #44 | Merged; guarded daily staging Procurement and KDS/POS E2E schedules | Correct default-branch scheduling and fixed Staging target. Its own body says positive E2E artifacts still require review; a schedule is not a PASS. |
| #46–#56 | Merged; POS/KDS/stock E2E reliability, Owner-only fixture, digest fix, reusable QA recipe, scope, contracts and staging trigger | This is a coherent test-hardening sequence. #51 fixes the real `extensions.digest()` search-path runtime defect; #55 aligns its applied migration version; #56 ensures Staging pushes trigger the positive E2E. Preserve the final canonical implementation and test artifact, not stale intermediate harness versions. |
| #57 | Merged; clarifies Owner credential preflight | Workflow messaging/fail-closed behavior only; not a credential or runtime success claim. |
| #58 | Merged; fail-closed unscoped refund guard | Security boundary hardening. It intentionally blocks legacy actions while tenant isolation is uncertified; keep release flags closed until expanded tenant probes pass. |
| #59 | Merged; deny-policy migration-history alignment | Source filename aligned to already-applied Staging version `20261027112330`; no DDL reapplication. |
| #60 | Merged; migration drift and no-mutation evidence | Documentation-only historical snapshot. It explicitly does not certify full JWT/PostgREST tenant isolation. |
| #61 | Merged; migration provenance plus 68 direct REST denial probes | Historical evidence reports 68/68 direct anon CRUD denials and unchanged before/after counts across 17 server-only tables. This is useful API denial evidence, but not the full authenticated two-tenant positive/negative proof. Its body also reported 26 FK coverage gaps at that time, subsequently handled by later index PRs. |
| #62 | Closed-unmerged; trigger-only RPC EXECUTE revokes | Unique SQL change was already applied to Staging as `20261027140145`; merged #67 later synchronizes the source file. Do not reopen or reapply. |
| #63 | Closed-unmerged; production `dlice-orders` CORS hardening, base `main` | Production is audit-only under the current release boundary. Runtime probes were not proven in its body; do not reopen or merge this into the Staging ERP work. Keep production review separate. |
| #64 | Closed-unmerged; early same-tenant stock-transfer guard proposal | Its migration was not applied as written. Staging now has stronger forward-only migration `20261124121046_enforce_same_tenant_stock_transfers`: deterministic branch-row locks, same-tenant transfer enforcement, and a guard against changing a branch tenant after transfer history exists. This is a stronger successor; do not reopen the stale proposal. |
| #65 | Merged; staff password minimum adjustment | Source validation only at its checkpoint; the PR body says Supabase Auth provider settings and deployed runtime still needed verification. Do not equate source merge with Auth policy acceptance. |
| #66 | Merged; public P0 checks independent of Owner login | Adds non-mutating CORS, anonymous-auth denial and direct REST RLS checks. Authenticated Owner/branch tests remain separate and are not covered by this public-only workflow. |
| #67 | Merged; canonical source for already-applied trigger ACL migration | Restores source parity for version `20261027140145`; no DDL reapplication. |
| #68 | Merged; authenticated two-tenant runtime isolation workflow | The PR initially used legacy Owner/Branch secret names and the trusted job is separate from PR static checks. |
| #69 | Merged; maps tenant runtime workflow to A/B secret names | Corrects secret-name mapping, but body says actual two-tenant authentication and read-only checks run after merge; this PR alone does not prove they passed. |
| #70 | Merged; per-tenant login and JWT fallback | Improves per-tenant credential fallback. It is a test harness correction, not evidence that both identities successfully authenticated or that every P01–P09 probe passed. |

### Cohort #41–#70 conclusions

- #43 is explicitly superseded by #44; #62's applied DDL is source-synced by #67; #64's guard was superseded by the stronger #20261124121046 implementation. None should be reopened as-is.
- #63 is a production-branch change and remains outside the current Staging implementation scope.
- #68–#70 improve the two-tenant test harness but do not, by themselves, prove the protected workflow actually passed with valid A/B credentials.
- #61's 68/68 direct anon denial probes do not substitute for authenticated cross-tenant positive/negative probes.
- No PR in this cohort was reopened or newly closed during this review.


## PR #71 — open stale branch, not safe to merge wholesale

Current PR metadata: open; head `d8bc78dcb4ff1c86ca3207cf608d57785a00b765`; compare to current Staging: 44 commits ahead / 1,564 behind; eight changed paths.

- Its tenant-isolation workflow/fixture paths overlap later merged #72, #75, #81, #89, #97/#100 and #110. The later fixture-discovery and tenant-permission model must remain canonical; do not restore legacy hard-coded user/tenant/branch fallback behavior.
- Its migration `20261108090000_atomic_tenant_audit_operations.sql` is not in Staging applied history and is not present as a current source migration.
- Live catalog confirms these legacy RPCs are absent: `platform_bootstrap_tenant_owner`, `erp_create_warehouse_with_audit`, `erp_transition_purchase_order_with_audit`, `erp_create_purchase_order_with_audit`.
- The tenant-B-specific bootstrap RPC in #71 hardcodes the QA Tenant B/branch IDs and is superseded by the generic atomic bootstrap path (#78/#102).
- The old purchase-order create/transition RPCs are superseded by the current Procurement approval/transition/receiving RPC family.
- **One residual functional gap needs explicit disposition:** current `erp-create-warehouse` Edge action still inserts directly into `warehouses` after authorization checks and does not write an atomic `admin_audit_logs` event. The #71 warehouse-audit RPC was never applied. Port this one narrow audited-create behavior onto current Staging (with tests) or explicitly accept/document the current audit limitation before closing #71.
- Do not merge #71 as-is. Keep it open/blocked until the warehouse audit delta is ported or formally rejected; all other legacy deltas are superseded by newer paths.


## Semantic / release-gate trace — PR cohort #111–#130

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #111 | Open; GitHub OIDC tenant-session broker | Introduces an alternative to long-lived A/B passwords for P01–P09, with exact OIDC subject/ref/workflow/environment/run validation, one-time session issuance and replay audit. Keep separate from #117 until branch ancestry, trust policy and exact-head security tests are reconciled. Do not merge either OIDC snapshot wholesale. |
| #112 | Closed-unmerged; strict boolean platform-owner metadata | Its proposed migration is a forward-only correction for bootstrap RPCs. Current Staging has later canonical hardening `20261124121039_harden_owner_metadata_boolean`; do not reopen or replay the older timestamp. Verify exact body parity and test coverage at the later canonical source before marking absorbed. |
| #113 | Closed-unmerged; scheduled staging mutation bypass correction | Superseded by merged #118 and #119. Staging KDS/Procurement mutation workflows must require manual dispatch and explicit `confirm_staging_mutations=true`; schedule-only policy audit must remain read-only. Do not reopen. |
| #114 | Closed-unmerged; carry-forward of PR #31 cross-module tenant acceptance | The historical #31 21-PASS harness was known to rely on legacy credentials and hard-coded Branch B fixture. Later P01–P09 and supplemental P2P/O2C/Finance probes are the canonical acceptance path; preserve the specific probe requirements, not the stale harness. |
| #115 | Closed-unmerged; 636-file Staging snapshot to main | Broad branch snapshot, not a reviewable owner-domain change. Never merge or reopen wholesale. |
| #116 | Closed-unmerged; backup OIDC stack | Explicitly superseded by #117; its unique ACL migration is byte-identical to the later canonical source. No reopen. |
| #117 | Open; OIDC/session broker rebase | Broad rebase candidate with no exact-head workflow result in the earlier check. It overlaps #111 and tenant fixture-discovery changes. Keep HOLD until a narrow clean-base compare and trusted OIDC negative tests pass. |
| #118 | Merged; explicit confirmation for Staging mutation workflows | Removes push/schedule triggers from KDS/POS/Stock and requires manual Staging dispatch with explicit confirmation. Retain as the policy baseline. |
| #119 | Merged; disables automatic Staging mutations and adds scheduled policy audit | Applies the safe manual-only rule on `main` and makes the scheduled audit read-only with no secrets, OIDC token, or Staging Environment. |
| #120 | Merged; atomic staff permissions, invites and branch assignment | Source merge is not live acceptance. Its own report says no migration was applied and no Edge Function deployed; P01/P02 PASS, P03 FAIL, P04–P09 BLOCKED at its checkpoint. Keep the P03 failure visible; later #128/#129 correct probe behavior but do not retroactively convert #120's run into a pass. |
| #121 | Merged; 189-feature/18-domain evidence matrix | Documentation-only. Corrected arithmetic to 92 PARTIAL + 91 NOT VERIFIED + 6 BLOCKED + 0 DONE. It is a traceability baseline, not code acceptance. |
| #122 | Closed-unmerged; 24 covering indexes for 26 FK findings | Later clean-base PR #136 carries the reviewed index remediation onto current Staging. Do not reopen the stale branch; retain the index-coverage and non-redundancy assertions. |
| #123 | Open; public online checkout idempotency | Local disposable tests are not shared Staging E2E. Require exact-head replay, concurrent/retry fault injection, stable reservation count, and authenticated customer checkout before merge. Keep `PUBLIC_TENANT_ROUTING_RELEASED=false`. |
| #124 | Closed-unmerged; application-layer breached-password check | This is not a replacement for Supabase-native leaked-password protection and only covers the three official password flows. Preserve the documented residual gap; verify whether the code was ported into the current Edge Function before closing its functional disposition. |
| #125 | Closed-unmerged; unpaid-order expiry/payment-attempt compensation | Identified real stale reservations and payment-attempt inconsistencies. Do not assume merged or repaired from its closed state. Verify current expiry worker, cron, compensation logic and source-level tests; historical paid/proof-bearing orders must not be expired blindly. |
| #126 | Closed-unmerged; direct-client tenant RLS contract tests | Provides useful pgTAP/denylist/tenant-scope work, but later P03 relation fixes and current tenant acceptance probes must be checked for complete coverage. Do not reopen without identifying a unique test or policy gap. |
| #127 | Open; atomic payment-proof submission and expiry/compensation | Keep HOLD until exact-head disposable migration replay is PASS, payment-proof retry/fault-injection tests pass, and payment attempt/sibling proof handling is reconciled. No shared Staging migration/deploy is authorized by this PR alone. |
| #128 | Merged; fixes P03 membership lookup relation failure | Removes an invalid PostgREST embed where no FK exists and uses the authenticated actor profile. This fixes the specific HTTP 503 path, not all P01–P09. |
| #129 | Merged; aligns bootstrap-owner auth probe status | Correctly expects HTTP 403 for a missing bootstrap secret rather than weakening the endpoint to 401. Its body records 228/230 probes on a preceding run and P01–P09 plus six supplemental probes passing on a later commit; verify exact current-head evidence before release. |
| #130 | Merged; passwordless positive-path E2E using existing Auth identities | Removes dependency on unavailable stored passwords by using one-time magic links and requires manual Staging mutation confirmation. It explicitly does not close the underlying positive E2E issue until business transaction artifacts and reconciliation are reviewed. |

### Cohort #111–#130 conclusions

- Keep #111/#117 and #127 out of merge until their exact-head security and runtime evidence is complete. #123 is closed as source-superseded by #350/#351; retain its browser retry/concurrency E2E requirement.
- #113/#116/#122 are superseded by #118/#119, #117 and #136 respectively; no bulk reopen.
- #120's merge must not be confused with successful tenant acceptance: its own P03 failure and P04–P09 blocked results remain part of the evidence chain.
- #123/#127 concern distinct lifecycle boundaries (public order idempotency versus payment-proof/attempt compensation); they must not be collapsed into one PR or assumed to cover each other.
- #124/#125/#126 require a later source/runtime cross-check before their unique deltas can be marked fully absorbed. No PR in this cohort was reopened or closed during this review.


## Semantic / release-gate trace — PR cohort #131–#150

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #131 | Merged; migration parity and 189-feature audit correction | Historical snapshot: 56 source files / 49 applied / 7 source-only at that checkpoint. It is superseded by later exact-head migration parity; do not use its counts as current. |
| #132 | Merged; P01–P09 acceptance trigger coverage | Ensures trusted Staging acceptance reruns on Auth, Edge Function and migration changes. Trigger coverage is CI wiring, not a probe result. |
| #133 | Merged; current-head P01–P09/230-action evidence matrix | Records a historical checkpoint with P01–P09 9/9, supplemental RLS/RPC 6/6, and 230/230 action auth probes PASS on SHA `666f2a432e236f15161cef8d2d9905279d0f5144`. This is valuable historical proof, not current-head acceptance. |
| #134 | Merged; provisional tenant-isolation rescore | Raises provisional tenant/member isolation to 58% based on #133's historical evidence. The same body lists remaining Storage/cache/background-job and full mutation-route gaps. Do not carry the score forward without current evidence. |
| #135 | Merged; live PR inventory and file overlap | Documentation-only snapshot; counts and SHAs are historical. |
| #136 | Merged; clean-base FK covering-index remediation | Replaces stale #122 with a current-Staging-based candidate. It adds 24 non-redundant indexes covering 26 FK constraints and tests two proposed index removals against composite unique-index coverage. Keep the non-redundancy reasoning; do not merge/reopen #122. |
| #137 | Merged; PR inventory after tenant supersession/FK rebase | Documentation-only. Records #126 superseded by #128 and #136 as replacement for #122. |
| #138 | Merged; same-tenant stock transfer + Owner metadata + service-role guards | PR body reports exact-head validation, 11 migrations applied one-by-one, migration history reconciled by #141, 12/12 legacy RPC role guards replaced, and P01–P09 9/9 plus supplemental 6/6 and 230/230 action probes PASS at its 24-Nov checkpoint. This is a strong historical security acceptance point; it does not certify current post-December feature routes. |
| #139 | Closed-unmerged; Owner metadata boolean/JWT hardening | Explicitly superseded by #138, which integrated its migration/tests/workflow/docs with stock-transfer boundary hardening. No reopen. |
| #140 | Closed-unmerged; 189-feature audit refresh | Explicitly superseded by #142; no audit content discarded. |
| #141 | Merged; reconcile generated migration versions and checklist FK index | Aligns 11 source migration filenames to actual Supabase-generated versions and adds the checklist updated_by FK index. Source/history parity only; no reapplication. |
| #142 | Merged; finalizes historical P0/189-feature audit | Documentation-only. Its historical baseline says 95 PARTIAL + 88 NOT VERIFIED + 6 BLOCKED + 0 DONE. It does not certify the present-day 18-domain implementation. |
| #143 | Closed-unmerged; POS split tender, hold/resume and immutable receipts | Candidate branch contains a substantial POS vertical slice. Do not assume closed means integrated; trace its unique RPC/UI/test deltas to later canonical POS workflow PRs and exact Staging source before disposition. |
| #144 | Closed-unmerged; eight-domain workflow kernel | Explicitly superseded by merged #153, which consolidated tested kernel and descendant changes. Do not reopen. |
| #145 | Closed-unmerged; transactional orchestration across eight domains | Its branch was stacked on #144; trace individual modules to merged #153 and subsequent domain PRs. Do not merge this stale stacked branch wholesale. |
| #146 | Open Draft; Xendit payroll payout adapter | Provider integration candidate only. No executed provider contract or onboarded merchant account is assumed. Keep gated on provider credentials/contract, idempotency, signed callbacks, Finance reconciliation and sandbox evidence; do not treat as operational payroll payout. |
| #147 | Closed-unmerged; 189-feature matrix refresh | Documentation-only historical rescore. Its body explicitly says the 46 moved features are only implementation-start coverage, not E2E acceptance. |
| #148 | Merged; disposable PostgreSQL backup/restore drill | Provides a local PostgreSQL restore rehearsal with checksums, schema/RLS/grants and tenant isolation. It does not prove Supabase managed backups, PITR, Auth/Storage backup, Production RPO/RTO or real restore. |
| #149 | Merged; 150-branch tenant isolation concurrency probe | Synthetic disposable PostgreSQL test with 150 Tenant A branches, one Tenant B branch and 50 concurrent clients. It does not certify 150 real branches, application/API load, write contention, Edge Function/network performance or Production SLO. |
| #150 | Open; food safety, recall and supplier CAPA | Quality-domain implementation candidate. Keep unmerged until tenant/branch policy approval, lot traceability, quarantine/recall and CAPA workflows have exact-head tests and auditable end-to-end evidence. |

### Cohort #131–#150 conclusions

- #138/#139/#141 form a clear integration/supersession chain. #139 is not reopened; #141 is migration filename reconciliation only.
- #144/#145 are stacked implementation candidates superseded by #153; their individual unique domain behavior still needs receiver-path verification, not wholesale remerge.
- #148/#149 are useful local QA capabilities but do not prove managed recovery or real 150-branch application readiness.
- #146 and #150 remain open capability candidates with external-provider and quality/traceability acceptance gates.
- #143 remains a closed-unmerged candidate requiring a later source-level delta check against current POS lifecycle implementations before final closure classification.


## Semantic / integration trace — PR cohort #151–#170

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #151 | Closed-unmerged; CRM financial-close SQL syntax correction | Explicitly carried byte-identically into merged #153. Do not reopen. |
| #152 | Closed-unmerged; official eight-domain migrations and ACL hardening | Its 17-table/1,547-assertion disposable replay passed, but this stacked branch was consolidated through #153. Do not merge separately or reapply its migration set. |
| #153 | Merged; consolidation of #144 → #145 → #152 plus Branch Operations persistence | Main integration PR for eight domain schema slices and Branch Operations persistence/API/UI. It carries #151's SQL fix and adds audited service-role RPCs, private evidence storage and tenant/branch guards. This is source integration, not proof all eight workflows have live business transactions. |
| #154 | Merged; migration source/history parity after #153 | Aligns ten source filenames with generated Staging history after nine migrations were applied. Source parity only; no reapplication. |
| #155 | Merged; canonical 189-feature matrix rollups | Documentation/test integrity change; useful for keeping aggregate counts derived from stable feature IDs. |
| #156 | Merged; revoke service-role EXECUTE on immutable receipt trigger | Security correction: trigger binding remains intact while direct EXECUTE is denied to API roles, including service_role. Retain its pgTAP ACL assertion. |
| #157 | Merged; 28-Nov live evidence reconciliation | Documentation-only historical snapshot; preserve its PARTIAL/NOT VERIFIED/BLOCKED distinctions and do not treat it as current. |
| #158 | Merged; guarded staging Owner Auth Admin repair | Provides an explicit, staging-only Auth Admin API repair path with existing-Owner UUID verification, metadata preservation and independent GET verification. It is not permission to edit Auth metadata via SQL or to change Production. |
| #159 | Merged; exact-head acceptance blockers | Documentation-only. It distinguishes parent-commit P01–P09 evidence from missing exact-head acceptance. |
| #160 | Open; remediation backlog for 65 NOT VERIFIED features | Documentation-only planning artifact. Keep it aligned to current stable Feature IDs; it does not itself implement the tickets. |
| #161 | Open; split tender POS UI and offline replay | Source-only candidate based on an older feature branch. Read-only prerequisite checks report the RPC and ACL exist, but UI integration, exact-head CI and live split-tender E2E remain required. Do not merge until based on current Staging and reconciled with POS lifecycle successors. |
| #162 | Open; Executive sales monitor and POS foundations | Stacked on #164. Keep as a dependent feature branch, not an independent merge candidate. |
| #163 | Open; Executive sales monitor and approval contracts | Also stacked on #164. Require current-base migration replay, read-model reconciliation and authenticated Owner E6 before acceptance. |
| #164 | Open Draft; 39-ticket Executive/POS/Order/Kitchen/Menu/Inventory source implementation | Broad source candidate with many domain modules, adapters, UI integration points and SQL drafts. It is not a deployable/mergeable monolith until migrations, UI/API wiring, exact-head tests, branch isolation and E6 are separated by canonical domain owners. #167's migration/E6 jobs were skipped at its audit checkpoint; do not claim its schema or Executive approval workflow is live. |
| #165 | Closed-unmerged; Executive sales provenance/approval migration replay fixes | Explicitly applied to #164 branch; no separate merge needed. |
| #166 | Merged; guarded staging Owner Auth repair workflow | CI-only/manual staging workflow. Does not change tenant release flags or Production. |
| #167 | Open; manual PR #164 migration apply and Executive Approval E6 harness | Keep gated. Its migration apply and Executive Approval E6 jobs were SKIPPED in the referenced audit checkpoint; no shared Staging migration or approval transaction is proven by that run. |
| #168 | Closed-unmerged; 29-Nov live FnB OS audit | Historical evidence snapshot; do not treat source-level PR #164 CI as proof of Staging migration/E6 because the #167 jobs were skipped. |
| #169 | Merged; stable 189 Feature ID crosswalk | Canonical historical matrix at 4-Dec: 139 PARTIAL / 49 NOT VERIFIED / 1 BLOCKED / 0 DONE. This is a snapshot, not the current Dec-20 score. |
| #170 | No PR exists in this repository. | Do not reopen or count it as missing implementation. |

### Cohort #151–#170 conclusions

- #153 is the canonical consolidation for #144/#145/#152 and #151; do not merge stacked parents separately.
- #154 is migration filename alignment only. Verify exact applied versions before any later migration work.
- #164/#167 remain a high-risk broad implementation/E6 pair. Split by domain and require migration replay plus actual E6 artifacts; skipped workflow jobs are not PASS.
- #161/#162/#163 are stacked POS/Executive candidates and need current-Staging rebase/ownership reconciliation before merge.
- #169 is the stable historical Feature ID crosswalk; current feature status must be refreshed from current evidence, not copied forward.


## Semantic / domain trace — PR cohort #171–#190

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #171 | Merged; POS cash workflow replay and exact-head contract corrections | Exact-head historical checks: 635/635 contracts and 19 SQL test files / 1,692 assertions PASS. This repairs migration syntax and contract signatures from #164; do not reopen. |
| #172 | Closed-unmerged; POS receipt contract correction | Explicitly committed directly to #171; redundant. No reopen. |
| #173 | Closed-unmerged; CRM segmentation duplicate | Moved to #174 then clean-base #176. No reopen. |
| #174 | Closed-unmerged; CRM segmentation staging port | Superseded by merged #176. No reopen. |
| #175 | Closed-unmerged; Procurement PO approval policy | Stacked on #164. Trace the current Procurement policy RPCs and tests before disposition; do not merge the stale stack. |
| #176 | Merged; tenant-scoped CRM customer segmentation | First clean-base CRM segmentation slice. It relies on atomic RPC for complete membership snapshot and audit; verify current RPC body and runtime use before claiming CRM E6. |
| #177 | Open; six-gate feature evidence matrix | Documentation-only on `main`; reconcile source ledger Feature IDs against current canonical Staging ledger before merging. It does not promote any feature to DONE. |
| #178 | Merged; Midtrans sandbox adapter and six-gate CI | Adapter/provider contracts passed, but its own body says no Staging migration or Edge Function deployment, and no full payment workflow was yet accepted. Treat as provider adapter foundation, not payment E6. |
| #179 | Merged; reseller-only manual payment methods | Implements the reseller payment policy at its checkpoint. Later #180/#181 propose HQ-centralized instructions for both Standard and Reseller; reconcile current canonical policy before retaining the reseller-only restriction. |
| #180 | Closed-unmerged; HQ centralized manual bank transfer/QRIS | Source/contract-only; explicitly superseded by #181. No reopen. |
| #181 | Open; HQ-controlled bank transfer/static QRIS | Keep HOLD until exact-head migration/ACL replay, tenant/Owner/HQ Finance authorization, proof review, immutable tender/receipt/Finance posting, and authenticated reconciliation pass. Do not assume #179 plus #181 are compatible without one canonical policy. |
| #182 | Closed-unmerged; read-only Midtrans SQL reconciliation | Duplicate predecessor to #183. No reopen. |
| #183 | Closed-unmerged; read-only Midtrans status audit | Preserves useful provider-status evidence, but is read-only and fixed to 18 legacy QA orders. It is not a payment repair or settlement write path. Current Owner audit tool/runtime must be verified before closing its capability gap. |
| #184 | Merged; disambiguates KDS ticket item PostgREST relationship | Fixes PGRST201/HTTP 300 by pinning the composite branch+ticket FK. Historical evidence reports deployed Edge Function v101. This is a concrete API relation fix, not broad Kitchen acceptance. |
| #185 | Merged; Owner staff account creation/password reset UI | Adds Cashier/POS membership transition with exact active branch assignment and atomic permission/profile/audit updates. It remains behind tenant-scope release gate. |
| #186 | Closed-unmerged; cash drawer reconciliation snapshot in POS E2E | Adds useful acceptance assertions but must be traced to the canonical cash reconciliation workflow and current automated harness. Do not reopen without proving the snapshot/zero-variance assertions are missing. |
| #187 | Closed-unmerged; database-enforced cash reconciliation before shift close | Adds immutable snapshot, close trigger, and service-role RPC; disposable replay and 214 pgTAP assertions passed, but its body says no Staging migration or runtime E2E was applied. Keep the underlying requirement open until a later canonical PR is proven to carry and deploy the guard. |
| #188 | Closed-unmerged; authenticated cash reconciliation E2E carry-forward | Clean-base test harness for reconciliation before shift close, but no shared Staging migration/deploy acceptance is claimed. Verify whether later #194/#195 or subsequent POS cash work carried the exact unique acceptance. |
| #189 | Closed-unmerged; migration provenance audit | Historical snapshot of 82 source/111 applied records and archive-only SQL recovery. It is superseded by later exact-head migration provenance work; do not replay archived SQL or copy it into active migrations. |
| #190 | Closed-unmerged; tenant-scoped recipe BOM consumption | Explicitly superseded by consolidated #195 on current Staging. No reopen. |

### Cohort #171–#190 conclusions

- #171 and #176 are merged implementation slices; #172–#174 are duplicate/superseded branches.
- #181 remains the active manual-payment policy candidate; reconcile it against #179 before any deployment or real payment flow.
- #187/#188 identify a material POS cash reconciliation requirement. Their local pgTAP success is not proof the migration or authenticated E2E is active on current Staging.
- #183 is a read-only diagnostic, not a settlement completion path.
- #190 is explicitly carried by #195; no stale recipe-BOM branch merge.


## Semantic / runtime-acceptance trace — PR cohort #191–#210

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #191 | Merged; 3-Dec migration provenance snapshot | Historical inventory of 83 source/111 applied versions. Superseded by later December source/history reconciliation; do not use its counts as current. |
| #192 | Merged; register Cashier acceptance workflow on main | Workflow definition only; it does not dispatch or mutate Staging. |
| #193 | Merged; Cashier Auth harness contract fix | Test harness only; requires a later manual protected run to prove acceptance. |
| #194 | Merged; consolidated POS cash reconciliation E6 on current Staging | Canonical successor to #186/#187/#188. Adds immutable/idempotent reconciliation snapshots, shift-close guard, forward-only cash tender allocation repair and authenticated E2E evidence. The PR body separates earlier #188 PASS from current run evidence; verify current latest E2E artifacts and actual migration ledger before claiming POS cash E6. |
| #195 | Merged; tenant-scoped recipe BOM consumption | Canonical successor to #190. Adds tenant-scoped BOM snapshot/consumption, recipe publication/change approvals, and avoids duplicate cash tender finalization. Requires current stock ledger reconciliation to prove Finished Goods consumption and no raw-material direct deduction. |
| #196 | Merged; fixes Cashier acceptance ref to trusted Staging | Workflow branch gate correction; no business mutation itself. |
| #197 | Merged; isolates Tenant B acceptance identity | Removes ambiguous multi-tenant fixture user in favor of dedicated secret-bound identity. This is required for fail-closed permission tests; it does not prove the workflow ran. |
| #198 | Merged; stable Reseller E6 fixtures and manual-only policy | Establishes stable Reseller cashier/approver fixture inputs and disables mutation until protected readiness variable is explicitly enabled. No automatic user creation; still requires a manually dispatched authenticated Reseller E6. |
| #199 | Closed-unmerged; audited membership permissions/revocation | Ported as clean-base #201. Do not reopen. |
| #200 | Closed-unmerged; Reseller E6 carry-forward snapshot | Explicitly superseded by #201 after #198. No reopen. |
| #201 | Merged; audited tenant membership permissions | Canonical permission grant/revoke RPCs, strict Owner JSON boolean metadata, tenant-scoped assignment retirement, last-admin protection and audit. It integrates Finance-only permission for Reseller approver while Cashier remains POS-only. |
| #202 | Merged; protects absorbed checkout lifecycle security contract | Catalog/ACL regression contract for checkout idempotency, held orders, immutable receipts, tender and fulfillment RPCs. No business transaction. |
| #203 | Merged; wires branch-scoped hold/resume/split tender/receipt actions | Adds authenticated Edge Function routes and actor/branch checks over existing atomic RPCs. It explicitly excludes the modifier-list route due to insufficient tenant scope; no split-tender UI activation is implied unless later UI PRs do so. |
| #204 | Merged; P0 QA provisioning manual-only | Removes automatic push provisioning and requires explicit manual confirmation. Workflow safety only. |
| #205 | Merged; Cashier hold/resume and immutable receipt controls | Adds UI for actor-scoped holds/resume and server receipt retrieval. Its body explicitly leaves split tender disabled pending provider/payment-state verification. |
| #206 | Merged; carries PR #114 cross-module tenant isolation probes to current Staging | Adds dynamic A/B branch-scoped P2P/O2C read tests, Finance least-privilege denials and impossible-ID write no-op probes. It does not dispatch the trusted runtime workflow. |
| #207 | Merged; exposes persisted tender and reconciliation evidence | Read-only report now shows actual tender allocations, immutable receipt, shift/cash snapshots, KDS, stock and audit evidence; missing tender rows are surfaced rather than inferred from sale.payment_method. This is an important reconciliation tool, not a repair. |
| #208 | Merged; hold/resume and immutable receipt replay E2E | Adds authenticated E2E for idempotent hold, changed-payload rejection, resume stability and byte-identical receipt retrieval. Explicitly excludes split-tender E2E/UI activation. |
| #209 | Merged; protected POS E2E as existing Cashier | Uses existing least-privilege Cashier fixture and preflight; no new Auth identity. The workflow must run manually and leave persisted tender, KDS, stock, cash and audit evidence before E6 is accepted. |
| #210 | Merged; protected one-shot Cashier POS E6 workflow | Orchestrates Cashier access acceptance before POS/KDS/stock/cash E2E, manual-only on Staging with explicit confirmation. Workflow merge is not itself proof that the one-shot workflow ran successfully on current HEAD. |

### Cohort #191–#210 conclusions

- #194 is the canonical POS cash reconciliation successor; #195 is the canonical recipe-BOM successor. Do not reopen #187/#188/#190 or reapply their stale branches.
- #198/#201 establish the Reseller fixture and permission model, but the Reseller E6 workflow remains separately gated and must be manually executed.
- #203/#205/#208 provide hold/resume/receipt functionality; split-tender UI and E2E remain explicitly excluded in those PRs.
- #207 is a read-only reconciliation surface; it must report missing tender/receipt/journal rows rather than synthesizing them.
- #209/#210 are the protected Cashier E6 path. A workflow definition or historical run on a parent SHA is not current exact-head E6.


## December 20 follow-up — migration provenance and warehouse audit

- PR #388 merged as `66b26d77303c3fd094af5cd7f2dc5e11bf06a054`; Finance tenant-attribution trigger was applied to Staging.
- PR #389 merged as `2edf37c0d882efef55c48b66569068f2b8e35f33`. It aligns source filename `20261220145758_finance_pos_journal_tenant_attribution.sql` with the one applied Staging history row `20261220145758 / finance_pos_journal_tenant_attribution`. Free quality checks, disposable migration replay and CRM disposable replay passed on exact PR head. Vercel Preview was blocked by build-rate limit; no app deploy was required for this source-only parity PR.
- PR #390 is the narrow implementation candidate for the missing atomic warehouse-create audit event found while reviewing #71. Its exact-head Free quality, Procurement contracts, Midtrans/feature contracts, KDS offline contracts, runtime CORS, same-tenant transfer boundary and disposable migration replay are being checked. It is not yet merged or applied to Staging.


## Semantic / payment, procurement and tenant trace — PR cohort #211–#230

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #211 | Merged; restore two applied Order Management/refund migration sources | Exact source restoration only for versions already applied; no DDL reapplication. |
| #212 | Merged; guarded historical cash tender repair RPC | Adds an allowlisted service-role-only atomic repair for seven legacy cash-paid POS sales, original business date/cashier/branch, Finance period and zero-partial-state checks. Merge does not prove the seven sales were repaired; a separately gated Finance approval and runner are required. |
| #213 | Merged; align historical cash migration source version | Reconciles the applied migration to version `20261204151154`; source parity only. |
| #214 | Merged; reconstruct historical cash shift snapshots | Adds an exact-allowlist, idempotent RPC that verifies closed shift facts, tender, receipt, posted Finance journal, KDS, stock, no pending payments and zero cash variance before snapshot creation. It must run after the historical tender repair and still requires separate execution evidence. |
| #215 | Open; guarded seven-sale historical cash backfill workflow | Keep HOLD. Exact-head test results reported in the body are partial; do not execute until Finance Controller approval gate, open period, original business date, and independent pre/post reconciliation are verified. |
| #216 | Open; Finance Controller approval gate for historical cash repair | Required safety layer for #212/#215. Keep HOLD until approval inbox, distinct Controller identity, open period and explicit manual confirmation all pass; cashier access must not trigger Finance posting. |
| #217 | Open; historical cash materiality SQL guard | Based on `main`; no merge. Reconcile its SQL with #215/#216 and the current staging baseline before use. |
| #218 | Merged; prevent global release flag from unlocking uncertified ERP routes | Important fail-closed authorization rule: each tenant-sensitive action needs individual certification; global release flag alone cannot enable all routes. Keep this control. |
| #219 | Merged; audited Tenant B acceptance/repair path | Adds manual-only fixture repair, fixed staging deployment and P01–P09 probes. Its body explicitly says runtime deployment and probes are not proven by the PR's contract-only validation. |
| #220 | Merged; audited Tenant B profile activation | Narrow Owner-audited activation of existing QA Tenant B identity; changes only profile role/is_active and preserves global permissions. A merged helper is not proof it was executed against the real fixture. |
| #221 | Open; 5-Dec live 189-feature evidence audit | Documentation-only; preserve its explicit orphaned cash and empty lifecycle evidence. Counts are historical and need refresh against current Staging. |
| #222 | Open; pgTAP for Tenant B profile activation | Tests the RPC introduced by #220. It is a useful test-only follow-up; verify exact-head disposable replay and then merge if it remains the canonical test. |
| #223 | Closed-unmerged; restore read-only Midtrans status audit source | Restores a deployed v12 source absent from Git and removes 18 hard-coded order IDs. Verify whether this source was later carried into Staging; no payment state or settlement is changed by a read-only status audit. |
| #224 | Merged; Procurement PO approval workflow | Local disposable replay and local tenant/Finance acceptance passed, but its body explicitly says Staging promotion and real-identity acceptance have not run. Keep PO workflow release status below DONE until two distinct active Owners approve the policy and authorized requester/Finance identities complete Staging E2E. |
| #225 | Open; integrated supplier procure-to-pay and PO approval | Local exact-head replay and 31 pgTAP files / 1,925 assertions passed according to its body; supplier invoice → three-way match → AP → payment → settlement workflow still needs shared Staging deployment and authenticated end-to-end evidence. Vercel build-rate limit is an external Preview blocker, not a database replay failure. |
| #226 | Merged; reseller H-2 cutoff and quantity-tier pricing core | Implements server-side, effective-dated pricing and H-2 domain rules. Verify Owner UI writes, immutable order-item snapshots, cutoff timezone and actual reseller checkout E2E before accepting the full feature. |
| #227 | Merged; restore exact applied historical cash migration sources | Source restoration only for already-applied versions; no DDL reapplication. |
| #228 | Merged; tenant-scoped outbound Reseller sales orders | Distinct from supplier Procurement POs. Adds separate order tables, forced RLS, immutable price snapshots, H-2 cutoff and tenant-scoped server-side pricing. Requires authenticated Reseller E2E, HQ approval, transfer proof and Finance settlement reconciliation. |
| #229 | Merged; Owner pricing for public Standard checkout | Public checkout now resolves Standard price server-side and snapshots policy version; browser price/tenant fields are not trusted. Still requires authenticated checkout/payment/capacity/fulfillment/Finance E2E. |
| #230 | Closed-unmerged; atomic HR employee onboarding | Source candidate for existing Auth identity, branch-worker profile, tenant membership, job-position-derived assignment, employee record and audit. It was not applied to Staging; verify whether later HR PRs absorbed it before any reopen. |

### Cohort #211–#230 conclusions

- #212/#214 provide a controlled repair mechanism, not proof the seven historical cash sales were actually repaired. #215/#216 are the required execution/approval chain and remain gated.
- #224/#225 are distinct: #224 establishes PO approval; #225 adds supplier invoice/AP/payment/settlement. Neither can be declared operational solely from local replay.
- #226/#228/#229 establish the Standard/Reseller pricing and sales-order foundation, but the user-facing workflows and Finance settlement still need authenticated E2E.
- #218 must remain in place; no global release toggle may bypass per-action tenant certification.
- #230 remains in the HR audit queue until a later canonical onboarding workflow is verified.


### PR #390 implementation result — warehouse audit

- PR #390 merged to Staging as `e214a5d0b5164c22f91db8eb200b9ab122b50e86`.
- Exact-head checks: Free quality, disposable migration replay (including pgTAP), Procurement receiving/requisition contracts, Feature/Midtrans contracts, Kitchen KDS offline contracts, Staging runtime CORS, and stock-transfer same-tenant boundary all **PASS**.
- Finance Controller provisioning workflow contract passed, but the actual provisioning job was **SKIPPED**. Vercel Preview was blocked by the account build-rate limit; no web frontend changed in this PR.
- Migration applied to Staging as `20261220151259 / atomic_warehouse_create_audit`.
- Live ACL: function exists; anon EXECUTE=false, authenticated EXECUTE=false, service_role EXECUTE=true.
- Rollback-only Staging probe: active Tenant Owner create+audit PASS; Branch Manager denied; missing branch denied; after rollback, zero QA warehouse rows remain.
- `dlice-orders` deployed ACTIVE v121 with `verify_jwt=false` preserved (function performs its own authentication). Retrieved deployed source contains the audited RPC call and no longer directly inserts into `warehouses`.
- PR #71 closed as superseded after its remaining warehouse audit delta was carried by #390; other legacy bootstrap/PO/fixture deltas are replaced by #78/#102, #224/#225 and #75/#110/#132 respectively.
- PR #391 is now aligning the warehouse migration source filename to the actual applied version; no DDL reapplication is intended.


## Semantic / domain trace — PR cohort #231–#250

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #231 | Closed-unmerged; POS fulfillment lifecycle/E6 candidate | Carried forward with HR onboarding in merged #234. Do not reopen. |
| #232 | Merged; expose protected Cashier POS E6 workflow on main | Workflow registration only; dispatch remains manual, staging-only and explicitly confirmed. |
| #233 | Closed-unmerged; Procurement migration filename alignment | Superseded by clean-base #235. No reopen. |
| #234 | Merged; HR onboarding + POS fulfillment on current Staging | Canonical port of #230 and #231. It adds atomic HR onboarding and versioned POS fulfillment transitions with action-auth probe coverage. It still requires authenticated HR E2E and POS E6 artifacts. |
| #235 | Merged; align Procurement PO approval migration source | Reconciles to applied version `20261206063012`; source parity only. |
| #236 | Merged; align HR and POS fulfillment migration sources | Reconciles to applied versions `20261206070554` and `20261206070601`; source parity only. |
| #237 | Merged; authenticated Staging HR onboarding E2E workflow | Provides the manual-only existing Owner session workflow and persisted Auth/profile/membership/assignment/employee/audit assertions. It still needs actual protected dispatch evidence. |
| #238 | Open; expose HR E2E workflow on main | Workflow registration only; keep open until default-branch discovery is verified and workflow remains manual-only with explicit Staging confirmation. |
| #239 | Merged; separate Raw Materials from Finished Goods | Establishes Raw Material → Production Batch → Finished Goods → POS, removes POS direct raw-material/BOM consumption, and adds append-only Finished Goods ledger/tenant policy. Its own body says full acceptance is not certified until tracking is activated and reconciliation is run. Verify actual output batch, FG reservations, POS consumption and refund/void release before marking operational. |
| #240 | Merged; remove duplicate source migration files | Keeps one canonical executable migration per logical change and archives byte-identical duplicates. Do not restore archived copies under active migrations. |
| #241 | Merged; reconcile source versions to applied history | Source-only reconciliation after approved Staging applications; archived superseded candidates remain non-executable. |
| #242 | Merged; public menu gated by Owner-published catalog | Public listing uses seller tenant and active Owner-approved catalog mappings; no fallback to global product price. Requires live catalog publication and public customer checkout tests. |
| #243 | Merged; reconcile all applied source versions with Staging history | Canonical source/history cleanup for the 8-Dec checkpoint. It preserves exact applied SQL bodies and archive-only divergent candidates; do not replay archived SQL. |
| #244 | Merged; Owner-controlled public catalog publishing workspace | Adds approval evidence, active non-QA branch restrictions and audited publication RPC. Its body says no catalog mapping/branch/order mutation was executed by the PR. |
| #245 | Merged; audited tenant catalog publishing UI | Connects the Owner UI to the publish action and removes legacy global unit price from the customer policy selector. Its 8-Dec evidence says only four branches active, 150 planned, and online ordering disabled on all four. Do not infer 150 active branches. |
| #246 | Open; `staging` snapshot PR targeting `main` | Broad promotion shortcut with large overlapping tree. Never merge wholesale or use it to bypass Production audit-only policy. |
| #247 | Merged; role-based Staging account identifiers and P01–P09 | Replaces ambiguous Tenant A/B assumptions with six role identities (Owner, Reseller, Branch Manager, Cashier, Finance, IT) and a manual-only acceptance workflow. The PR body reports the role matrix and static wiring, not a current exact-head P01–P09 run. |
| #248 | Merged; create private Delivery proof bucket | Fixes a real handler-to-Storage dependency: deployed Edge action expected `delivery-proof`, but bucket was absent. Adds private bucket with 5 MiB/MIME restrictions and pgTAP. |
| #249 | Merged; align Delivery proof migration source version | Source-only alignment to applied Staging version `20261209182140`; no reapplication. |
| #250 | Closed-unmerged; audited branch-scoped private proof retrieval | Explicitly superseded by rebased #252, which carries the implementation and fixes action inventory from 270 to 271. No reopen. |

### Cohort #231–#250 conclusions

- #234/#235/#236 are the canonical HR + POS fulfillment integration and migration parity chain; #231/#233 are stale source branches.
- #239 is a foundational inventory control: POS must consume Finished Goods only. Require persisted production output and Finished Goods ledger reconciliation, not just schema presence.
- #242/#244/#245 provide catalog publication/pricing guardrails but do not establish active online-order branches or public checkout E2E.
- #246 is a non-mergeable Staging-to-main snapshot; #247's role matrix is not itself proof that all role identities passed P01–P09.
- #248/#249 are a concrete example of an API-to-Storage runtime gap closed by adding the missing private bucket and aligning source history.


## Semantic / release-control trace — PR cohort #251–#270

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #251 | Merged; reconcile migration-repair baseline after Delivery bucket | Updates the protected history-only repair workflow baseline after #248/#249. It does not execute migrations or DDL. |
| #252 | Closed-unmerged; audited private Delivery proof retrieval | Stale rebase; its unique implementation was ported to merged #268. No reopen. |
| #253 | Merged; remove Finance permission from Branch Manager default | Narrow migration removes Finance from exactly one active job-position default, without rewriting memberships/profiles/Auth/assignments. |
| #254 | Merged; align Branch Manager migration source history | Reconciles source filename to applied version `20261210132610`; no DDL reapplication. |
| #255 | Merged; dynamic action-auth inventory | Removes brittle hard-coded 270 count and tests every discovered action. Important because Edge action count changes over time; keep inventory dynamically discovered. |
| #256 | Merged; align Owner-audited Branch Manager provisioning migration | Source-only parity to applied version `20261210140511`. |
| #257 | Merged; accept fail-closed 401 for unprovisioned IT inventory access | Corrects P07's expected status to accept either 401 or 403 while still rejecting all 2xx access. A denial must remain denial; do not weaken the endpoint. |
| #258 | Merged; correct migration-history repair baseline | Reconciles metadata-only remote history repair to the verified 132 applied + 2 pending + 0 remote-only state at that checkpoint. It intentionally does not apply the two pending migrations. |
| #259 | Merged; P01–P09 summary count correction | Counts only P01–P09; six PREFLIGHT rows remain informational. Its historical run 9/9 PASS must not be mistaken for current Dec-20 exact-head evidence. |
| #260 | Merged; expose migration history repair workflow on main | Workflow discoverability only; repair remains manual, staging-only, explicit-confirmation, metadata-only. |
| #261 | Merged; use remote migration list in repair workflow | Corrects workflow to inspect the remote project, not a nonexistent local database. |
| #262 | Merged; port remote migration list fix to Staging workflow | Workflow-only correction on the branch where dispatch actually executes. |
| #263 | Merged; target remote migration history repair | Adds `--remote` so the approved metadata-only repair targets the linked Staging project. No SQL migration is executed. |
| #264 | Merged; non-interactive migration repair confirmation | Adds CLI `--yes` while retaining exact branch/project/version allowlists and manual confirmation. |
| #265 | Merged; parse migration-list separators and make repair idempotent | Prevents repeat repair after the five remote-only versions have already been retired. Keeps exact 132/2/0 assertions. |
| #266 | Merged; HR Head Office onboarding and label provenance | Adds DLC-HQ-specific assignment constraints and Finance Controller role mapping; also retires a superseded pending source. Verify current employee onboarding E2E separately. |
| #267 | Merged; align HR migration source version | Source-only alignment to applied version `20261211002331`; no HR employee identity or record is created by the migration. |
| #268 | Merged; current-base audited Delivery proof retrieval | Canonical successor to #252. Adds permission/evidence/bucket/tenant/branch/dispatch validation, 60-second signed URL and audit persistence before URL return. Its body says no deployment was performed by the PR; verify current deployed version and authenticated cross-branch denial separately. |
| #269 | Merged; keep raw-material consumption in Production only | Corrects the intentionally pending POS cash-tender source so POS does not decrement raw materials; POS consumes Finished Goods through the ledger trigger. Source remained pending pending migration review. |
| #270 | Merged; preserve chronological POS replay and Finished Goods state | Adds a fail-closed guard so replay of the historical pending POS migration does not downgrade the active Finished Goods-only trigger. No Supabase mutation. |

### Cohort #251–#270 conclusions

- #252 is superseded by #268; do not reopen.
- #255 and #257 are key test-integrity controls: dynamic action inventory and strict denial semantics.
- #258–#265 are metadata-only migration-history repair workflow corrections, not schema migrations; they must never be counted as DDL applied.
- #269/#270 concern the one pending POS cash-tender source and Finished Goods-only invariant. Do not apply that pending migration without exact dependency replay and a proof that the guard preserves the live Finished Goods trigger.
- #268's signed-URL implementation still requires a current authenticated retrieval/denial test and deployment evidence; merged source alone is not runtime acceptance.


## Semantic / domain trace — PR cohort #271–#290

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #271 | Merged; canonical POS migration history repair | Metadata-only repair after #270's DDL was already applied; target was 135 applied / 0 pending / 0 remote-only. Do not count it as a schema migration. |
| #272 | Merged; expose POS migration repair workflow on main | Workflow discoverability only; manual Staging dispatch, exact project and confirmation required. |
| #273 | Merged; precise Cashier access failure evidence | Read-only artifact improvement; does not change identities or permissions. |
| #274 | Merged; reseller quantity-tier-only semantics | Confirms per-SKU-line quantity tier, no pooled SKU quantities and no customer/reseller-level override. Regression contract only; no order or price data mutation. |
| #275 | Merged; quantity-tier/effective-date boundary tests | Adds rollback-only pgTAP for inclusive tier boundaries and missing/future/expired policy fail-closed behavior. Does not seed real pricing or create orders. |
| #276 | Merged; authenticated Reseller sales-order E2E workflow | Manual-only, stable existing Reseller fixture, idempotent retry and order/price snapshot/history reconciliation. It is order-only and explicitly excludes payment/settlement completion. |
| #277 | Closed-unmerged; Reseller authenticated order E2E snapshot | Explicitly superseded by current Staging descendant; source/test/migration/workflow changes are already present. No reopen. |
| #278 | Open; controlled port of pending Cash/Procurement migrations | Source-only controlled port; not permission to apply. Keep HOLD until full dependency replay, exact source/body parity, and Finance approval gate are verified. |
| #279 | Open; integrated Procurement supplier invoice/three-way/AP/payment/settlement | Candidate carries #216 Finance approval and #225 supplier workflow migrations. Keep HOLD until current-base exact-head replay, tenant isolation, proof-byte verification, SoD and authenticated AP/settlement E2E pass. |
| #280 | Open; reseller H-2 fulfillment-date Edge validation | Fixes a double-escaped regex before DB H-2 cutoff. No deployment or authenticated reseller E2E claimed. Require exact-head tests and live cutoff/idempotency probe before merge. |
| #281 | Closed-unmerged; supplier invoice byte verification and tenant-scoped COA/AP controls | Stacked on #279. Verify whether its exact code/tests were absorbed by later #284/#288 or current canonical Procurement branch before disposition; do not merge the stale stack. |
| #282 | Closed-unmerged; tenant Owner AP mapping approval | Stacked follow-up on #279; migration is already applied as `20261212120000_procurement_ap_owner_mapping_approver`. Source/test provenance must be checked in the canonical branch; do not reapply. |
| #283 | Merged; restore historical Cash Finance approval gate source | Source restoration only for applied Staging version `20261212063333`; do not execute again. |
| #284 | Open; seven Order Management baseline gaps | Candidate owner for queue, cutoff/capacity, failover, numbering, timeline, cancellation/refund and notification outbox. Keep HOLD until narrow current-base ownership, migration replay, API/UI path tests and order lifecycle E2E/reconciliation pass. |
| #285 | Open; Admin default table/sequence ACL hardening | Draft forward-only migration. Require exact-head disposable replay, pgTAP, default privilege owner verification and review of service-role inheritance before merge. |
| #286 | Merged; Menu/Recipe Owner catalog adapter | Selectively ports safe Owner publication and recipe-scope mapping through existing authenticated Edge actions; no new migration. It deliberately avoids copying the broad #164 adapter. |
| #287 | Open; Owner-authorized tenant inventory catalog mapping | Candidate uses existing service-role-only RPC through authenticated Edge action and Owner guard. Keep HOLD until exact-head tests and current UI/branch mapping integration are verified. |
| #288 | Open; server-verified supplier settlement proof | Stacked Procurement follow-up on #279; requires signed-in Finance membership, private proof byte validation, tenant/branch/idempotency binding and audited settlement RPC. Do not merge independently before #279's current-base consolidation. |
| #289 | Closed-unmerged; broad canonical 18-domain ownership/E6 consolidation | Large consolidation snapshot with reusable workflow refactor and multi-domain acceptance. Do not merge wholesale; preserve its ownership matrix and extract only unique tested deltas to current domain-owner PRs. |
| #290 | Closed-unmerged; reusable contract job refactor snapshot | Stale broad CI refactor; use the current reusable workflows on Staging, and do not restore this branch wholesale. |

### Cohort #271–#290 conclusions

- #271/#272 are migration-history workflow changes, not DDL.
- #274/#275 define the reseller price-tier semantics; #276 is order-only E2E and does not close reseller payment/Finance.
- #278/#279/#281/#282/#288 form one Procurement/Finance dependency chain. Do not merge the stacked candidates separately or execute pending migrations before exact-head replay and Finance approval controls.
- #284 is the canonical Order Management owner candidate; #285 is an independent Admin ACL candidate.
- #289/#290 are broad consolidation snapshots; no wholesale merge.


## Semantic / Inventory, Kitchen and Procurement trace — PR cohort #291–#310

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #291 | Closed-unmerged; canonical role naming and dynamic Reseller fixture discovery | Candidate replaces fixed-ID/password assumptions with existing Auth UUIDs and runtime discovery. Check later #306/#310 and current tenant acceptance workflows for carried behavior; do not merge stale branch wholesale. |
| #292 | Closed-unmerged; restore applied migration sources and repair security replay | Temporary exact-head replay bridge; seven restored SQL sources belong to their originating domain owners. Do not keep this as a separate domain merge; verify source files are retained under canonical domain ownership and applied versions. |
| #293/#294 | Closed-unmerged; Order Management seven-gap readiness contracts | Documentation/preparation only; both preserve #284 as domain owner. They explicitly say no runtime implementation or migration. Keep #284 as the active Order owner candidate. |
| #295 | Merged; POS Finished Goods consumption boundary tests | Adds pgTAP assertions that POS consumes Finished Goods, not raw materials; production batch completion creates Finished Goods outputs and ledger rows are immutable. Retain as critical Inventory/Kitchen invariant. |
| #296 | Merged; Menu/Recipe Owner-only catalog/BOM ACL tests | 25 pgTAP assertions for forced RLS, direct client denial and service-role-only RPCs. It is a security test, not proof of Owner UI workflow E2E. |
| #297 | Closed-unmerged; repair pgTAP ACL/replay contracts | Fixes malformed procedural tests and distinguishes trigger-returning functions from callable RPCs; authenticated tenant resolver is the intentional exception. Verify its fixes were carried into the current replay harness before closing the unique test disposition. |
| #298 | Closed-unmerged; Inventory/Warehouse ACL acceptance | Defines 29 assertions across forced RLS, direct client deny, service-role-only Inventory APIs. The body's live baseline had 155 warehouses but zero UOM conversions, stock counts, transfers or waste events; this is a schema/security baseline, not operational Inventory acceptance. |
| #299 | Closed-unmerged; authenticated Inventory v2 stocktake API | Adds bin/warehouse stocktake, UOM-aware count, independent approval and replenishment policy APIs. It is stacked on #298 and later Inventory owner PRs; do not merge alone. |
| #300 | Closed-unmerged; UOM conversion approval lifecycle | Adds tenant/item/effective-date scoped request/approval with maker-checker and append-only events. Keep as dependency in the Inventory v2 stack; require current-base integration and real stocktake E2E. |
| #301 | Closed-unmerged; cross-branch bin transfer lifecycle | Adds tenant-scoped bin transfers with reservation/in-transit/receipt ledger transitions and maker-checker. This is distinct from the older inter-branch stock transfer flow; require exact ledger reconciliation. |
| #302 | Closed-unmerged; audited replenishment requests | Adds idempotent tenant-scoped request snapshots from server-side suggestions. It is not a PO/requisition; downstream Procurement conversion remains a separate step. |
| #303 | Closed-unmerged; Kitchen Finished Goods → Inventory v2 bridge | Large 71-ahead/271-behind candidate with tenant/branch/product mapping, independent approval and transactional outbox. Do not merge wholesale; reconcile its unique bridge semantics with current Inventory/Kitchen successors (#315–#318). |
| #304 | Closed-unmerged; tenant-scoped Procurement requisition ACL | Adds tenant_id/backfill/composite FKs, forced RLS, no direct DML, service-role RPCs and maker/checker. Stacked after #305 and carried into integration candidate #307 and later Procurement ports. Do not merge the stale stack independently. |
| #305 | Closed-unmerged; link KDS ticket items to production batches | Adds immutable tenant/branch/product-validated batch linkage and append-only link events. Stacked after #303; reconcile against the current Kitchen domain owner (#315) before any reactivation. |
| #306 | Open; expand role-based tenant isolation from P01–P09 to P01–P15 | Keep HOLD until all 15 probes execute and pass with unambiguous Owner, Reseller, Branch Manager, Cashier, Finance and IT fixtures. Missing fixtures are BLOCKED, never PASS. |
| #307 | Closed-unmerged; two-parent Kitchen/Procurement integration candidate | GitHub-generated merge of #305/#304 for exact replay, but no reason to merge this stale candidate if current Staging has a newer canonical port. Use it as provenance only. |
| #308 | Closed-unmerged; verified Platform Owner requisition scope | Forward-only Owner guard; must be included in the canonical Procurement branch if still required. Do not merge its stacked base separately. |
| #309 | Closed-unmerged; PO receiving to Inventory v2 posting | Adds warehouse/bin provenance and idempotent receipt-to-ledger posting; body describes deployed Staging v116 and no legacy branch_inventory/stock_movements writes. Later #316 and #318 are the newer Procurement owner/receiving stack; compare unique ledger behavior before final close. |
| #310 | Merged; manual QA Finance Controller provisioning workflow | Provides a guarded Staging-only existing-identity onboarding path through audited HR RPC and exact Finance/Reports/Audit scope. Workflow merge is not proof the Finance identity was provisioned; its actual job may be skipped until manually confirmed. |

### Cohort #291–#310 conclusions

- #295/#296 are important persistent security/inventory invariants; preserve their tests.
- #299–#302 are interdependent Inventory v2 capabilities, not separate mergeable snapshots; they require the canonical sequence UOM → bin transfer → stocktake/replenishment → Finished Goods bridge.
- #303–#309 are stacked Kitchen/Inventory/Procurement candidates and must be reconciled together with #315–#318, not merged individually.
- #306 is the current expanded role-based acceptance candidate; P01–P15 must be executed, not just present in source.
- #310 is an operational provisioning workflow, but actual provisioning remains a separately gated action and is not inferred from the merged workflow file.


## Semantic / domain consolidation trace — PR cohort #311–#320

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #311 | Merged; canonical source recovery for applied Inventory/Kitchen/Procurement migrations | Sole canonical source owner for eleven already-applied domain migrations plus ACL correction; removes duplicate migration paths from #298–#309. Source restoration, not DDL rollout. |
| #312 | Merged; align tenant-account resolver ACL source version | Reconciles to applied version `20261215190335`. Authenticated EXECUTE is intentional for the guarded resolver; anon and service_role are denied. Do not blindly revoke authenticated. |
| #313 | Merged; restore five applied Procurement/AP migration sources | Source restoration only for versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063335`, `20261212070155`; includes regression tests and release note. No reapplication. |
| #314 | Closed-unmerged; Inventory & Warehouse authenticated operations | Broad candidate based on #298; its unique Edge API, release notes, pgTAP and Node contracts were ported to merged #317 (and its exact current Inventory base). Do not reopen. |
| #315 | Closed-unmerged; Kitchen Finished Goods bridge and KDS production-batch linkage | Intermediate domain port from #303/#305, later superseded by clean-base #317. Do not merge the stacked branch. |
| #316 | Closed-unmerged; Procurement requisition, invoice evidence and receiving | Intermediate stacked port from #307–#309, later superseded by clean-base #318. Do not merge separately. |
| #317 | Merged; canonical Kitchen & Production owner | Clean-base port of Finished Goods bridge, POS Finished Goods boundary, KDS production-batch linkage, updated Edge Function/tenant permissions, tests, release notes and CI. No new migration; canonical applied sources are from #311. Requires live mapping approval, outbox processing and stock-ledger reconciliation before operational acceptance. |
| #318 | Merged; canonical Procurement & Supplier owner | Clean-base port of requisitions, supplier invoice byte verification, AP/receiving contracts and authenticated P2P acceptance. No new migration; source versions restored by #311/#313. The PR body still requires protected Staging positive receiving E2E; merge alone is not E6. |
| #319 | Merged; current 18-domain governance and migration provenance | Clean-base port of unique #289 governance paths and current replay/security contracts. Historical feature statuses remain conservative; do not treat the 18-domain ledger as live acceptance. |
| #320 | Merged; read-only Midtrans status audit | Canonical source for #223's read-only sandbox GET lookup with authenticated Platform Owner, explicit read-only confirmation and bounded IDs. It does not mutate Midtrans or D’Lice payment state; no settlement is created. |

### Cohort #311–#320 conclusions

- #311/#312/#313 are source-provenance and ACL-history reconciliation; do not replay applied SQL.
- #314/#315/#316 are superseded by canonical domain owners #317/#318; no wholesale reactivation.
- #317/#318 are the correct Inventory/Kitchen/Procurement integration owners after the dependency chain. Their live acceptance still depends on mapping approval, transactional outbox processing, P2P receiving and ledger reconciliation.
- #319 is the canonical governance/crosswalk port from #289, not evidence that all 189 features are complete.
- #320 is a read-only Midtrans diagnostic; it must not be counted as payment settlement or Finance reconciliation.


## Semantic / canonical-owner trace — PR cohort #321–#350

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #321 | Open; clean Staging OIDC tenant-session broker and P01–P09 | Keep HOLD until GitHub OIDC subject/ref/environment/run claims, JTI replay protection, session expiry, one-time use and all P01–P09 probes pass on exact head. It must not create Auth users or mutate memberships/roles/assignments. |
| #322–#339 | No PRs exist for these numbers in this repository. | Do not reopen or treat as missing implementation. |
| #340/#341 | Closed-unmerged; Finance historical Cash source evidence hardening | Intermediate Domain 11 ports. #342 is the canonical merged successor; do not merge the duplicates. |
| #342 | Merged; canonical Finance historical Cash adjustment approval | Ports the source-evidence hardening migration once, adds Finance prior-period approval/posting and fail-closed tests, and resolves the #215/#216 conflict by excluding the competing direct privileged posting path. The applied source version is aligned by #346. It still requires actual seven-sale Finance approval/posting and reconciliation; schema presence is not execution. |
| #343 | Closed-unmerged; Admin default table/sequence ACL | Explicitly superseded by clean current-Staging #348. Its source is one of three normalized-identical SQL candidates; no separate merge. |
| #344 | Closed-unmerged; Order Management seven-gap implementation | Explicitly superseded by #350, which ports its 24 audited source paths onto newer Staging and reconciles four migrations. #284 remains open for residual/inherited paths; #350 does not automatically close #284. |
| #345 | Open; exact-head Staging disposition checkpoint | Documentation-only interim audit of #342–#344. Preserve it as a checkpoint, not as the final PR crosswalk. |
| #346 | Merged; align Finance source filename with applied Staging version | Source-only alignment to applied version `20261216191513`; no DDL reapplication. |
| #347 | Closed-unmerged; Admin ACL owner port | Explicitly superseded by #348 after newer Staging base; no reopen. |
| #348 | Merged; canonical Admin default ACL owner port | Retains one forward-only default table/sequence ACL migration after comparing #215/#285/#343 sources; preserves service_role default access and adds four pgTAP assertions. |
| #349 | Merged; align Admin ACL source filename | Source-only alignment to applied version `20261216193020`; no DDL reapplication. |
| #350 | Merged; canonical current-Staging Order Management owner port | Clean-base successor to #344; ports queue, branch preference/failover, idempotency, notification outbox and cancellation/refund lifecycle with four canonical migrations. This is source integration; require authenticated customer/Owner/Finance lifecycle E2E and notification outbox delivery/reconciliation before DONE. |

### Cohort #321–#350 conclusions

- #321 remains an OIDC acceptance candidate, not a release-ready workflow until actual trusted identity probes execute.
- #342 resolves a competing Finance historical-cash implementation path; keep only the approval-gated, source-evidence version. Seven legacy cash sales still require explicit posting and ledger/snapshot reconciliation.
- #348/#349 are the canonical Admin default ACL implementation and source parity; #343/#347 are superseded.
- #350 is the canonical Order Management port from #344, but #284 still carries residual inherited paths and must not be closed until those are dispositioned.
- #345 is an interim audit document, not the complete #1–#379 audit.


## Semantic / exact-head trace — PR cohort #351–#379

| PR | Status / change | Evidence and disposition |
|---|---|---|
| #351 | Merged; align Order source files with applied versions | Source-only parity for four Order migrations `20261216194403`, `20261216194408`, `20261216194411`, `20261216194413`; no DDL reapplication. |
| #352 | Open; Order migration parity and canonical owner evidence | Documentation/evidence checkpoint after #350/#351. Keep as a living audit, not merge authorization or release acceptance. |
| #353 | Open; PR36 exact-head provenance refresh | Audit-only; at its stated checkpoint 165 missing file patches, 33 missing SQL patches, nine conflicting migration paths and semantic dependency parsing remained. Do not merge or apply any PR36 REPLACE candidates from this partial checkpoint. |
| #354 | Closed-unmerged; first SQL occurrence classification | Invalid stale baseline targeting old SHA `8931ec43`, not requested `553e0b4e`. Explicitly withdrawn; do not use its ledger. |
| #355 | Open; rebuilt 614 SQL occurrences against `553e0b4e` | Audit-only; records patch fingerprints and source/history crosswalk but not a unified normalized SQL equivalence for all occurrences. It explicitly leaves 66 occurrences without applied-version matches. Keep blocked pending semantic/dependency classification. |
| #356 | Open; rebuilt 36-PR file manifests against `553e0b4e` | Audit-only; 3,257 occurrences/36 PRs/1,130 paths, but file occurrence presence is not canonical owner integration. Keep separate from the complete PR #1–#379 manifest inventory. |
| #357 | Open; 36-PR file-level disposition at `553e0b4e` | Audit-only; 63 KEEP, 22 ABSORB, 3,172 BLOCKED, with only 63 rows finalized. It explicitly does not claim all unique deltas are present on canonical owner branches. Keep blocked; do not bulk merge PR36. |
| #358 | Merged; restore applied ACL source and scope employee permissions | Restores applied ACL migration source and makes global profile permissions empty while job-position permissions remain on tenant membership/branch assignment. Exact-head disposable replay and HR runtime fixture preflight are reported. |
| #359 | Merged; role-based Staging identities and guarded E2E | Historical exact role-based P01–P09 PASS 9/9, 0 fail/blocked/skipped, plus guarded HR/Reseller workflows and POS E6 prerequisites. This is a valuable checkpoint, not current Dec-20 exact-head P01–P09/E6. |
| #360 | Closed-unmerged; PR36 replacement replay/rollback gate | Explicitly superseded by #367; replay harness/workflow path already present on Staging. No reopen. |
| #361 | Open; PR36 29 semantic adjudication | Broad audit branch targeting `main`; do not merge as executable work. Require current-Staging baseline and source-level proof for each disposition. |
| #362 | Merged; Owner pricing snapshots and Reseller catalog mapping | Replaces POS legacy global price fallback with server-side Owner policy snapshot and receipt snapshot; adds Owner central/regional/branch pricing controls and Reseller catalog mapping. Migration sources #385 later reconciled. Requires live Standard/Reseller checkout and Finance E2E. |
| #363 | Open; broad Staging ACL hardening snapshot to main | Broad snapshot on `main`, overlaps #358 and #348. Never merge wholesale; preserve only unique, proven ACL deltas through canonical Admin/Security owner. |
| #364 | Closed-unmerged; refresh PR36 replay on stale exact head | Replaced by later current-base PR36 evidence; do not use it to claim latest Staging acceptance. |
| #365 | Merged; align HR migration source with applied history | Source-only alignment to applied version `20261219034616`; no employee/permission mutation. |
| #366 | Merged; correct Reseller H-2 date regex | Narrow Edge validation fix; cutoff semantics unchanged. This is the clean current-base successor to #280. Requires actual Reseller E2E for full acceptance. |
| #367 | Merged; PR36 ownership ledger addendum | Ports canonical 18-domain ownership and 29-occurrence disposition onto current Staging; explicitly no migration/data mutation and no bulk merge authority. |
| #368 | Closed-unmerged; broad P01–P09 push trigger | Correctly rejected by mutation-policy audit. Existing guarded exact QA candidate branch is the approved execution route; no broad trigger. No reopen. |
| #369 | Merged; harden disposable Edge runtime readiness | Fixes false readiness on HTTP 502 and emits sanitized Edge diagnostics. It does not weaken tests or convert errors to PASS. |
| #370 | Merged; expose guarded Reseller E2E on main | Workflow discoverability only; manual Staging dispatch, explicit mutation confirmation, protected environment. No Reseller order was created by merging this PR. |
| #371 | Closed-unmerged; disposable replay of two Owner pricing/Reseller catalog migrations | Explicit test-only PR; intentionally not to be merged. It records replay evidence only; do not merge. |
| #372 | Open; migration provenance and PR36 rebuild | Audit-only; no Staging/Production mutation. Keep separate from feature implementation and require exact-head SQL/manifest completeness before disposition. |
| #373 | Open; enterprise ERP shell and 18-domain navigation | UI candidate. It shares `erp.html`, Edge Function and workflow surfaces with #374/#378. Keep HOLD until single canonical workspace/permission model, source overlap and exact-head UI/access tests are reconciled. |
| #374 | Open; responsive ERP layout and navigation hardening | Overlaps #373/#378 on ERP UI and authorization surfaces. Do not merge independently until current shell, role-based workspace and route guards are reconciled. |
| #375 | Merged; QA Finance Controller scoped permissions fix | Corrects provisioning preflight to keep `admin_profiles.permissions=[]` and scope Finance/Reports/Audit only to tenant membership. No Supabase data mutation occurred in this PR. |
| #376 | Merged; expose guarded Finance provisioning workflow on main | Workflow discoverability only; provisioning remains manual, Staging-only, exact-project and explicit-confirmation gated. |
| #377 | Closed-unmerged; POS journal tenant attribution | Unique delta ported to #388 and merged; old workflow regression intentionally excluded. No reopen. |
| #378 | Open; HR-aligned position workspace previews | Preview-only architecture: no Supabase client/Auth/operational API in preview mode, 17 canonical job positions and synthetic workspace fixtures. Overlaps #373/#374 ERP shell. Keep HOLD until unified shell integration and UI acceptance; do not merge a second ERP application. |
| #379 | Open; Staging integration/migration audit | Living audit document. This ledger has been extended with #1–#379 cohorts and the Dec-20 implementation follow-ups. It remains an audit artifact, not a functional acceptance claim. |

### Cohort #351–#379 conclusions

- #351/#365 are migration filename parity only; #352/#353/#355–#357/#361/#372 are audit/provenance artifacts, not feature merges.
- #362 is the canonical pricing integration; #366 is the clean date-validation correction; #375/#376 are Finance provisioning scope and dispatch safeguards.
- #373/#374/#378 share UI/API authorization surfaces. Merge them only as one canonical ERP shell with workspaces by job position, not separate ERP applications.
- #368 and #371 were correctly closed without merge; #360 is superseded by #367; #377 is superseded by #388.
- PR #1–#379 now has complete changed-file manifests, but its semantic/runtime audit is still not complete. The PR36 sub-ledger's 3,172 BLOCKED rows are a warning against claiming that file presence equals full integration.


### PR #391 migration source parity completion

- PR #391 merged as `c50498e7008abc99f4cfaba36f5a0a166e616cba`.
- Exact-head Free quality, disposable migration replay and CRM disposable replay all **PASS**.
- Canonical active source is now `20261220151259_atomic_warehouse_create_audit.sql`, byte length 2,727, source blob `7f9dd7a647ee950c0635ea3cef89536094a84841`.
- Supabase Staging history has exactly `20261220151259 / atomic_warehouse_create_audit`; old `20261220160000` path is absent. No DDL was reapplied.


### Fresh Staging transaction exception check — 2026-12-20

Read-only queries after PR #388–#390:
- Finance journal rows: 166; rows with NULL tenant_id: **0**.
- Paid POS sales missing at least one of tender, immutable receipt, or POS Finance journal: **7**, total **Rp700** (QA-sized fixtures).
- Paid bank-transfer payment records missing a settlement item: **3**, total **Rp660,000**.
- Active Finance Controller tenant memberships: **0**.
- HR employee records: 2; employee records linked to an active Finance Controller membership: 0.

Disposition:
- Do not synthesize settlement items for the three paid bank transfers; first reconcile provider/bank evidence and the original payment record.
- Do not execute the seven historical cash tender/Finance backfill until the existing guarded Finance approval workflow has a valid Finance Controller identity and approved posting evidence. A generic Staging mutation confirmation does not replace Finance separation-of-duties.
- The rollback-only POS tender simulation and warehouse trigger probes left no persistent rows.


### PR #127 current-base split — PR #392

The atomic proof-submission delta from stale #127 is being ported in fresh-base PR #392 (current Staging base, 7 commits ahead / 0 behind). It includes the atomic DB RPC, 19 pgTAP assertions, current Edge Function and browser request UUID reuse. #392 deliberately excludes #127's separate unpaid-order expiry worker and payment-attempt supersession migrations pending current-schema dependency review. Do not merge #127 wholesale. Browser response-drop/concurrency and global Storage orphan-sweeper E2E remain NOT RUN.


### Fresh Order/payment lifecycle check — 2026-12-20

Read-only Staging catalog review found:
- No public expiry RPC is installed.
- No active pg_cron job expires online-order reservations; the only current cron job is operational data retention.
- `order_reservations.status` supports `expired`, and `order_status_history.status_type` supports `reservation`.
- `orders.payment_status` does **not** support `expired`; do not add that status casually. Current accepted values are unpaid, pending_verification, paid, partially_refunded, rejected and refunded.
- Current `admin_apply_payment_verification` locks the order and payment record but does not reject a payment decision solely because fulfillment/operational status is already failed/cancelled. This must be hardened before automated expiry is enabled.
- The proposed #127 expiry migration also replaces `admin_apply_payment_verification`; do not apply it wholesale. A current-base follow-up must split the expiry worker from the verification RPC, preserve the existing payment decision semantics, and add a negative test proving cancelled/expired reservations cannot later be marked paid.


### Expiry backlog measurement — 2026-12-20

Read-only current Staging counts:
- 9 active reservations are past expires_at.
- 3 unpaid orders meet the stale-reservation expiry candidate criteria (no proof-bearing pending payment).
- 0 pending-verification orders with expired held reservations and no proof.
- 2 pending no-proof payment attempts remain attached to orders already marked paid.

These rows were not mutated. The future expiry worker must process in bounded batches, lock order before reservations, preserve proof-bearing pending orders for manual review, and close stale no-proof attempts on already-paid orders. A rollback-only dry run and source-to-ledger verification must precede scheduling the cron job.


## PR audit continuation — batches #131–#150 and current payment/order remediation

### #131–#142 — migration parity, tenant security, and audit records

- #131, #133–#135, #137, #140, #142 and #147 are audit/matrix documentation updates; they do not implement business workflows.
- #132 merged a workflow trigger change so tenant acceptance reruns for Auth, Edge Function and migration changes. Its historical exact-head evidence recorded P01–P09 9/9 and 230 auth probes PASS on the November staging head; this is historical evidence, not a current-head release authorization.
- #136 merged the FK covering-index remediation; #141 merged the exact migration-ledger filename reconciliation and checklist FK index. The November 24 checkpoint recorded 61 applied migrations and 0 unindexed foreign keys.
- #138 merged same-tenant stock-transfer guards, Owner metadata boolean hardening and service-role RPC boundary changes. #139 was closed as superseded by #138; its seven file blobs were carried into the merged tree.
- #140's audit refresh was carried by #142. The November 24 feature register remained 189 features: 95 PARTIAL, 88 NOT VERIFIED, 6 BLOCKED, 0 DONE.

### #143–#150 — POS, eight-domain orchestration, recovery, scale and Quality

- #143 was closed unmerged after its Staging POS E2E was blocked by missing Owner `app_metadata.platform_owner`; its split-tender/hold-resume/receipt functions were subsequently integrated through merged #203, #205, #207 and #208, with protected Cashier E2E/workflow work in #209/#210. Do not reopen #143 without a unique-delta comparison.
- #144 and #145 were closed as superseded by merged #153. #145's CRM/HR/Finance/Delivery/Franchise/BI/SaaS SQL remained draft-only at its close; #153 is the consolidated descendant, not proof every domain is E6 accepted.
- #146 remains open Draft. Its payroll/Xendit adapter has quality-contract evidence, but exact-head database replay/pgTAP, provider webhook acceptance and bank payout reconciliation were not proven in the recorded review. No live payout or merchant contract is assumed.
- #147 is documentation-only; its feature matrix moved to 134 PARTIAL, 49 NOT VERIFIED, 6 BLOCKED, 0 DONE.
- #148 and #149 merged as disposable PostgreSQL restore and 150-branch tenant-isolation drills. They do not prove managed Supabase PITR, Auth/Storage recovery, 150 live branches, API/write contention or production SLOs.
- #150 remains open. Quality/food-safety/recall/CAPA SQL is still draft-only; workflow UI, scheduled worker, procurement/inventory/order integration, disposable DB replay and Staging reconciliation remain gaps.

### Payment proof implementation — PR #392

- PR #392 merged to `staging` on 2026-12-20.
- The `atomic_customer_payment_proof` migration is present in the Staging migration ledger (database-generated version `20261220153902`).
- Live catalog check confirms `submit_customer_payment_proof_atomic(uuid,uuid,text,integer,text,integer,jsonb)` exists as SECURITY INVOKER with empty search_path; EXECUTE is denied to anon/authenticated and granted to service_role.
- Deployed `dlice-orders` v123 `index.ts` is byte-identical to the current Staging source (473,349 bytes); the atomic proof handler and ambiguous-RPC-commit lookup are deployed.
- Safe invalid-input smoke call returned `{ok:false,code:'invalid_input'}` without touching an order.
- PR #392 exact-head quality and disposable migration replay workflows passed. QA Finance Controller provisioning was skipped; no authenticated browser payment-proof E2E or transaction reconciliation is claimed.

### Current Order Management follow-up — PR #394

- PR #394 is an open Draft based on current Staging; it adds bounded reservation expiry, one-minute pg_cron scheduling, routed-capacity release, reservation history/audit and late-payment approval guards.
- Exact-head Free quality checks passed, including all repository Node source contracts. KDS offline contract and feature/Midtrans contract workflows passed.
- The Staging QA provisioning workflow's contract job passed, but the provisioning job was skipped.
- Exact-head disposable local Supabase migration replay remains in progress at the time of this update. Therefore the 31 pgTAP assertions, migration replay and merge gate are NOT YET PASS.
- No PR #394 migration has been applied to hosted Staging; no cron job has been installed by this PR. Production remains audit-only.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. Authenticated E2E and persisted transaction reconciliation remain mandatory before E6.



### #151–#160 — eight-domain consolidation and QA evidence

- #151's one-line CRM financial-close SQL correction was carried into #153; the standalone PR was closed as no longer needed.
- #152 converted the eight domain SQL drafts to official migration candidates and passed its recorded disposable replay/pgTAP (17 files, 1,547 assertions), but it was not merged independently. Its schema/test work was consolidated by #153.
- #153 merged the dependency chain #144 → #145 → #152 → #153. It carries eight domain migrations (CRM/Loyalty, HR/Payroll/Finance, Delivery, Franchise, Procurement, BI, SaaS Billing, Executive Command Center) and Branch Operations persistence/API/UI. Do not interpret its merge as E6 acceptance for every feature.
- #154 merged the migration filename/ledger reconciliation after #153. Its recorded Staging checkpoint: 72 applied versions, source filenames aligned, 146/146 public tables with RLS, seven Branch Operations tables, private evidence bucket, service-role-only RPC ACL and three deployed Edge Function versions.
- #155 is a documentation/test-only correction deriving matrix rollups from the canonical 189-feature ledger.
- #156 merged a forward-only ACL migration revoking direct EXECUTE on the immutable POS receipt trigger function from all API roles, including service_role; the trigger binding remains.
- #157 and #159 are documentation-only live-Staging evidence refreshes; neither adds business functionality.
- #158 merged a guarded, staging-only Auth Admin repair script/workflow for the existing Platform Owner claim. The workflow is manually gated; merge alone does not prove the workflow was executed or that both Auth metadata and Edge Function allowlist match.
- #160 remains open and is a 65-feature remediation backlog document, not an implementation PR. It does not upgrade feature status or close E6 gaps.



### #161–#169 — 39-ticket candidate, Executive/Order/POS, and audit crosswalk

- #161 is closed unmerged and adds split-tender checkout UI/offline replay using an existing service-role-only RPC. Its unique offline replay/UI delta must be checked against later checkout restoration work (#393); do not reopen or discard it based only on the existing RPC.
- #162 remains open Draft with broad Executive sales monitor and POS/Order/Kitchen/Menu/Inventory foundations. #163 remains open with Executive sales/approval persistence and migrations. Both overlap #164 in `erp.html`, `dlice-orders`, Executive workflows and shared domain modules.
- #164 remains the main open Draft candidate for 39 tickets across Executive, POS, Order, Kitchen, Menu and Inventory. It has source modules/adapters/UI and some official migrations, but Order/Kitchen/Menu gaps remained partly draft-only in its recorded evidence. It explicitly marks all 39 tickets PARTIAL and does not claim Staging E2E/E6. Do not merge the large branch wholesale; reconcile #162/#163 and later descendants by file/function/RPC lineage first.
- #165's two Executive replay/provenance fixes were applied directly to #164; #165 was closed as superseded, not independently merged.
- #166 merged a guarded Staging-only Owner Auth Admin repair workflow. This is tooling, not evidence the workflow was dispatched or that the Auth claim and Edge allowlist were both verified on current Staging.
- #167 remains open with manual migration-apply and Executive approval E6 workflows. Its existence does not mean the migrations were applied or E6 passed; workflow status must be checked at exact current head.
- #168 is a docs-only cross-platform audit. #169 merged a stable Feature ID reconciliation and canonical 4-Dec feature rollup (139 PARTIAL, 49 NOT VERIFIED, 1 BLOCKED, 0 DONE).
- #170 is not an actual PR number in the repository inventory.



### #171–#180 — PR164 descendants, CRM segmentation and payment policy

- #171 merged targeted corrections and 133/210 changed paths shared with #164. Its exact-head validation recorded 635/635 repository contracts PASS, 19 SQL test files / 1,692 assertions PASS, CRM disposable replay PASS, plus KDS/CORS/Procurement/stock-transfer checks. #171 is a validated integration descendant, not proof all 39 #164 features are E6 complete.
- #172 was closed as redundant; its POS receipt contract fix was committed directly to #171.
- #173 and #174 were closed as duplicates after the CRM segmentation work was moved to #176.
- #175 (tenant-scoped PO approval policy) was closed unmerged. It adds a source adapter and contracts, but its own body says the database must own the atomic PO transition RPC; do not call it implemented until that RPC, migration, ACL and runtime evidence are matched to a later accepted PR.
- #176 merged CRM customer segmentation. The source, adapter, SQL migration and pgTAP test blobs from #164's unique CRM delta are byte-identical on current Staging.
- #177 is documentation-only and adds six-gate feature acceptance metadata; it does not upgrade any feature status.
- #178 merged Midtrans sandbox/provider contracts and six-gate CI enforcement. It explicitly did not apply a Staging migration or deploy an Edge Function; eight atomic payment/refund/settlement RPCs, authenticated payment intent, webhook persistence, Finance posting, secrets and E6 reconciliation remained open at its recorded checkpoint.
- #179 merged reseller-specific manual payment policy and associated POS/payment migrations. It does not imply Standard tenants may use the same HQ manual methods.
- #180 was closed unmerged; its proposed expansion of HQ bank transfer/static QRIS to Standard tenants was source/contract-only. Do not reopen unless the current business policy explicitly requires this expansion and the code is revalidated against later payment-policy work.

### #162–#164 unique Executive delta remains unresolved

File-level overlap shows #171 shares 46/68 paths with #162 and 8/15 paths with #163; #162 still has Executive service/UI acceptance files not carried by #171, and #163 still has an Executive persistence migration/repository not present under those source paths on current Staging. #164 is 370 commits ahead and 803 behind current Staging, while #162/#163 target a stale feature base. Keep these open as extraction/reconciliation candidates; do not merge any of these stale branches wholesale and do not close them solely because #171 merged.



### #181–#190 — HQ payment, Midtrans audits, Cashier access and POS cash E6

- #181 remains open and is the active HQ manual bank-transfer/static-QRIS candidate across Standard and Reseller tenants. It includes cross-tenant HQ authority checks and three migration candidates; keep it separate from merged #179's reseller-only policy. Exact Staging migration/application and authenticated payment E6 must be verified before merge.
- #182 and #183 are closed read-only Midtrans reconciliation/audit PRs. They document unresolved pending intents and provide a fixed-ID, read-only status lookup; they do not confirm provider settlement, persist payment state or repair orphan sales.
- #184 merged the KDS ticket item relation disambiguation, resolving PostgREST PGRST201/HTTP 300 while retaining the composite branch+ticket join. Its body records Staging Edge versions 99/101 and a targeted workflow success.
- #185 merged Platform Owner-controlled Cashier/POS-only membership narrowing with an atomic RPC, audit events, pgTAP and a guarded Staging acceptance workflow. The merge alone does not prove the manual Staging workflow was dispatched.
- #186 is a staging E2E test-only change requiring explicit staging credentials and mutation confirmation; no run is claimed from its body.
- #187 and #188 are closed unmerged cash-reconciliation/shift-close candidates. #187 recorded disposable replay, 214 pgTAP assertions and static checks PASS, but no hosted Staging migration/E2E. #188 ports the work to current Staging and adds idempotency/close gates; check the later merged descendant and live ledger before declaring the feature accepted.
- #189 is documentation-only migration provenance: it preserves recovered applied SQL under `docs/audits/`, not executable migrations, and documents 82 source vs 111 applied records at that historical checkpoint.
- #190 was closed as superseded by merged #195; its tenant-scoped recipe BOM/stock-consumption delta was explicitly carried to #195. Do not merge #190's stale base or duplicate cash/KDS changes.



## Current checkpoint — 2026-12-20 16:15 UTC

### PR inventory and coverage boundary
- The audited inventory query for PR numbers #1–#379 returned 358 actual PRs; #71–#379 returned 290 actual PRs (19 missing numbers in that range).
- After the verified supersession closures (#71, #123, #377, #379) and refresh of the repository inventory: #1–#379 has 42 Open, 218 Merged, 98 Closed-unmerged; #71–#379 has 42 Open, 162 Merged, 86 Closed-unmerged. There are 21 missing PR numbers in #1–#379 and 19 missing numbers in #71–#379.
- These are status counts, not proof that every feature in every PR is integrated. Full per-PR feature→DB→RLS→RPC→UI→test→runtime reconciliation is still incomplete, especially #1–#70 and the later ranges not yet reviewed.

### PR #392 payment proof — merged and deployed
- Merged commit `6e5ca2dc45f18ee2202163fd096c9a082e868f10` (PR merge commit on Staging: `c50498...` was the pre-follow-up base).
- Staging migration ledger records `20261220153902_atomic_customer_payment_proof`.
- Live `submit_customer_payment_proof_atomic` is SECURITY INVOKER with empty search_path; anon/authenticated EXECUTE=false; service_role EXECUTE=true.
- Staging `dlice-orders` v123 source was byte-identical to the current Staging Edge source, including the atomic proof path and ambiguous-RPC-commit lookup.
- Safe invalid-input smoke returned `invalid_input`; no order mutation.
- Exact-head quality and disposable migration replay passed. QA Finance Controller provisioning was skipped; authenticated browser proof E2E and Finance reconciliation remain open.

### PR #394 reservation expiry / late-payment guard — merged, migrated and verified
- PR #394 merged as `82a1cfed0c129783f59c5d4612e833cd148acb13`.
- Staging migration applied as `20261220161300_order_reservation_expiry_and_late_payment_guard`.
- Live expiry worker is SECURITY DEFINER with empty search_path; anon/authenticated EXECUTE=false; service_role EXECUTE=true.
- pg_cron job `dlice-expire-online-order-reservations` is active every minute. Recorded run at 16:15 UTC succeeded.
- Pre-apply scan found 3 unpaid eligible orders / 9 expired active reservations with no pending proof. Controlled worker execution expired all 9 across 3 orders; payment, operational and fulfillment states were preserved. It wrote 3 reservation history events and 3 audit events; 0 eligible overdue reservations remain.
- Rollback-only Staging negative probes for a cancelled order and an expired reservation both rejected late payment approval; payment/order statuses and state_version remained unchanged; all synthetic rows were rolled back.
- Exact PR-head quality, 31-assertion payment/expiry pgTAP suite, disposable migration replay (including a successful retry after a transient unrelated Procurement 502), post-merge disposable replay, CRM disposable replay, KDS offline contract and Feature/Midtrans contracts passed.
- Staging QA Finance Controller contract tests passed, but the separate provisioning job was skipped. Authenticated browser E2E, live payment-provider callback, Finance journal reconciliation and full E6 remain open.

### Release posture
- Production remained audit-only; no Production migration or data mutation occurred.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain closed.
- PR #379's documentation branch diverged from current Staging (36 ahead / 10 behind), so it was closed unmerged as superseded by fresh-base PR #395. This report is based on the post-#394 Staging commit.


### #191–#200 — migration provenance, cash E6 and tenant fixture governance

- #191 merged the 3-Dec migration provenance audit (83 source files / 111 applied records at that historical checkpoint). It is documentation-only and preserves recovered SQL under `docs/audits/`, not the executable migration directory.
- #192 and #193 merged the guarded Cashier staging acceptance workflow and its Auth harness correction. They register tooling; merge does not prove the manual workflow was dispatched.
- #194 merged the current-Staging cash reconciliation/shift-close integration from #186/#188, with forward-only cash tender repair, immutable/idempotent snapshots, close gate and expanded disposable concurrency/E2E tests. Its own body states no shared Staging or Production migration was applied at that checkpoint.
- #195 merged the unique tenant-scoped recipe BOM consumption delta from #190 on current Staging, plus the cash preallocation forward fix and Edge wiring. Enforcement remains disabled by default until rollout gates are met.
- #196 corrected the Cashier acceptance workflow to run against trusted `staging` with explicit `confirm_staging_mutations=true`.
- #197 replaced the ambiguous Tenant B Auth identity with a protected secret input; the prior cross-membership empty-permission behavior is fail-closed and must not be weakened.
- #198 made Reseller E6 manual-only with stable cashier/approver fixture identities and explicit protected readiness variable. It prevents per-run Auth user creation.
- #199 merged audited tenant permission grant/revoke RPCs and hardening of audited branch assignment, with tenant scoping, Owner claim checks, allowlists, idempotency and audit.
- #200 was closed as superseded by clean staging-based PR #201; its five-file permission/RPC delta was carried forward. Do not reopen #200.



### #201–#210 — audited tenancy permissions and protected POS acceptance

- #201 merged the clean Staging-based tenant permission grant/revoke RPC delta from #199, with active Owner + JSON boolean claim checks, strict allowlist, tenant-scoped assignment retirement, last-admin protection, atomic audit and idempotency. Its PR body still required a separate Staging migration apply and manual E6 dispatch; merge alone is not that acceptance.
- #202 merged pgTAP catalog/security assertions for the existing POS checkout lifecycle (RLS, SECURITY INVOKER and service_role-only EXECUTE).
- #203 merged branch-scoped Edge routes for hold/resume, split tender and immutable receipt retrieval. It deliberately excluded an unsafe global modifier route; authenticated staging E2E remained separate.
- #204 merged the change making staging P0 HTTP provisioning manual-only with explicit `confirm_staging_mutations=true`; the earlier automatic workflow failed closed before any account creation.
- #205 merged Cashier UI hold/resume and immutable receipt controls. Split tender remained disabled pending payment/receipt/Finance verification.
- #206 merged additional Tenant A/B cross-module read and impossible-ID negative probes; the protected workflow was not dispatched by that PR.
- #207 merged read-only POS reconciliation evidence, including persisted tender, immutable receipt, shift/cash snapshot, KDS, stock and Finance evidence. It explicitly did not dispatch staging E2E or claim POS E6.
- #208 merged hold/resume and immutable receipt replay assertions into the existing staging harness; it explicitly excluded split-tender E2E.
- #209 merged the existing least-privilege Cashier E2E harness, but its PR states the workflow was not dispatched and no runtime PASS/E6 was claimed.
- #210 merged a single manual-only Cashier POS E6 workflow that sequences Cashier access acceptance before POS/KDS/stock/cash E2E and requires explicit staging mutation confirmation. Its PR also states no workflow dispatch occurred. The connected GitHub action surface available in this session does not provide workflow dispatch, so current POS E6 remains NOT VERIFIED.



### #211–#220 — historical cash repair, Finance approval and tenant release gates

- #211 merged exact source restoration for two already-applied Order Management/refund migrations. It restores migration provenance only; no schema replay or business-data mutation.
- #212 merged a service-role-only, atomic repair RPC and manual runner for seven historical cash-paid QA sales. Its own body describes a guarded staging dispatch; do not infer that the seven sales were actually backfilled from merge status.
- #213 merged the migration source filename alignment to the Staging-generated version `20261204151154`; the SQL body is byte-identical to the applied body.
- #214 merged an exact-allowlist RPC to reconstruct historical cash reconciliation snapshots after tender backfill. Its PR explicitly did not apply the migration.
- #215 remains open Draft for the guarded seven-sale backfill; exact-head CI was 13/13 PASS in its recorded update, but it is unmerged and no approvals are recorded.
- #216 remains open for the Finance Controller approval gate. It separates Cashier acceptance, request submission and actual historical cash posting into mutually exclusive manual operations. No posting is inferred from source/contract tests.
- #217 remains open with a broad historical-cash materiality SQL guard candidate; its empty description and large file set require a separate provenance/base review before any action.
- #218 merged a critical per-action tenant security gate: uncertified tenant-sensitive routes remain blocked even if a global release flag is later changed. This is stronger than relying only on the global release switch.
- #219 merged the manual audited Tenant B acceptance/repair path, but the PR explicitly does not claim runtime deployment or P01–P09 PASS.
- #220 merged the source for a narrowly scoped audited Tenant B branch-manager profile activation RPC, but the PR explicitly states no migration replay/application or Staging mutation. Verify whether its migration is later applied before claiming the fixture is active.



### Historical cash open-branch disposition detail

- #215 is still Draft/Open on branch `fix/staging-historical-cash-backfill-workflow-20261204`: 74 commits ahead / 698 behind current Staging. Its 13/13 historical exact-head checks are not current-head evidence.
- #216 is still Draft/Open on `fix/pos-historical-cash-finance-approval-gate-20261205`: 59 ahead / 698 behind. It adds a separate Finance Controller gate and must not be bypassed by the Cashier acceptance workflow.
- #217 is Draft/Open against `main`, has 657 changed paths relative to its base, and is 49 ahead / 698 behind current Staging (14 paths in the merge-base comparison). It must not be merged wholesale; only source/migration deltas proven unique to current Staging should be ported.
- No seven-sale historical cash backfill or Finance posting was performed in this continuation. The workflow remains a separately approved, controller-gated operation.



### #221–#230 — procurement, pricing, reseller orders and HR onboarding

- #221 remains open and is an audit/matrix correction (139 PARTIAL / 49 GAP / 1 BLOCKED / 0 DONE at its historical source snapshot). It does not implement workflows.
- #222 remains open with pgTAP coverage for the Tenant B profile-activation RPC; its exact-head replay/quality passed, but test-only changes do not apply the underlying migration or activate the fixture.
- #223 was closed unmerged after restoring the read-only Midtrans status-audit Edge Function source and removing hard-coded sandbox IDs. No deployment was performed by that PR; later source/deployment parity must be checked separately.
- #224 merged tenant-scoped Procurement PO approval, versioned transitions and audit, with 28 pgTAP files / 1,866 assertions in its recorded disposable replay. Its body says real-identity Staging acceptance remained outstanding.
- #225 remains open for integrated Procurement procure-to-pay (invoice intake, three-way match, AP, supplier payment and settlement). Its exact-head disposable tests passed, but live Standard/Reseller acceptance and bank/provider settlement evidence remain. Do not equate passing local SQL with supplier payment E6.
- #226 merged Standard fixed pricing + Reseller quantity-tier pricing, H-2 cutoff guard, Owner-only policy controls and fail-closed server price resolution.
- #227 merged exact restoration of six applied historical-cash migration sources; source recovery only, not migration application.
- #228 merged persisted Reseller outbound sales orders, separate from supplier Procurement POs, with H-2 cutoff, immutable price snapshots, tenant/branch RLS and idempotent aggregate.
- #229 merged public Standard checkout Owner pricing, using server-side policy resolution and immutable order-item price snapshots; browser price input is not trusted.
- #230 was closed unmerged and its onboarding migration/UI/RPC work was superseded by merged #234 (atomic HR onboarding + POS fulfillment), #236 (migration ledger filename alignment), #237 (manual authenticated HR onboarding E2E), #266 (Head Office/Finance Controller position rules), #310 (QA Finance Controller workflow) and #375 (tenant-scoped permission reconciliation). Staging ledger confirms HR onboarding version `20261206070554`. Do not reopen #230.



### #231–#240 — POS fulfillment, HR E2E, Finished Goods and migration history

- #231's POS fulfillment lifecycle/RPC and Cashier E6 harness work was integrated into merged #234 on current Staging. #231 itself was closed unmerged; do not reopen it.
- #232 merged the protected Cashier POS E6 workflow to the default branch for manual discovery; workflow presence is not evidence it was dispatched.
- #233 was a migration filename-only alignment for PO approval; #235 is the merged canonical Staging-based filename reconciliation to applied ledger version `20261206063012`.
- #234 merged the combined atomic HR onboarding + POS fulfillment RPC/UI/E2E source from #230/#231 onto current Staging. #236 then aligned the applied migration filenames to `20261206070554` (HR) and `20261206070601` (POS fulfillment).
- #237 merged a protected authenticated HR onboarding E2E workflow, but its PR only registers the manual harness. #238 remains open to expose that workflow on the default branch; check its current default-branch presence before closing or merging.
- #239 merged the Raw Material → Production Batch → Finished Goods → POS separation: POS consumes Finished Goods, not raw materials; Finished Goods use tenant policy and append-only ledger, and activation is Owner-gated. Its migration sources are in the current Staging ledger, but E6 production-output/sale reconciliation remains separate.
- #240 merged migration-source duplicate cleanup and history reconciliation. It removed duplicate source files, archived exact bytes outside the executable migration directory and retained one intentionally pending source migration; it did not mutate Staging migration history or apply a migration.



### #241–#250 — pricing source provenance, Owner catalog and delivery proof

- #241 and #243 merged migration source/history reconciliation. #241 restores six canonical source files byte-for-byte from the applied ledger; #243 restores 20 mismatched applied-version sources and archives superseded candidates outside the executable migration directory. They are provenance repairs, not new business logic.
- #242 merged the public catalog fail-closed gate: only active Owner-approved tenant product mappings are returned; no fallback to global legacy product price. If no approved mapping exists, the public menu is empty.
- #244 and #245 merged Owner-controlled public catalog publishing UI and server-side audited RPC wiring. They do not publish catalog mappings, activate branches or enable public routing by themselves. The 8-Dec snapshot recorded four active branches and 150 planned branches; all four active branches had online ordering disabled.
- #246 remains an open, broad `Staging` snapshot PR with hundreds of changed files and no useful PR description. Do not merge it wholesale; compare its effective delta against all later merged Staging descendants and close only after proving no unique code is lost.
- #247 merged role-based staging identity governance for Owner, Reseller, Branch Manager, Cashier, Finance and IT; P01–P09 was made read-only and Owner-audited Branch Manager provisioning was added. Its historical pass does not replace current-head P01–P09.
- #248 merged the private `delivery-proof` Storage bucket required by the existing Edge handler, with size/MIME restrictions and no client Storage policy. #249 reconciled its source filename to applied version `20261209182140`; no second DDL application.
- #250 was closed as superseded by rebased #252, which carried the audited branch-scoped private delivery-proof retrieval implementation and corrected the action inventory count.



### #251–#260 — migration-history repair, delivery proof and identity probes

- #251 merged a guarded migration-history repair workflow baseline update (131 source / 130 applied / 1 pending at that checkpoint). It is metadata-only; it does not run DDL or pending migrations.
- #252 was closed unmerged and superseded by merged #268. The current Staging `dlice-orders` source contains `erp-get-delivery-proof-url`; verify the current deployed Edge version and authenticated branch-denial E2E before treating delivery proof retrieval as accepted.
- #253 merged an idempotent migration removing Finance from the Branch Manager job-position defaults. #254 aligned the source to the applied Staging version `20261210132610`; Finance Controller permissions remain separate.
- #255 made the auth action inventory dynamic so every discovered action is tested rather than relying on a stale hard-coded count.
- #256 merged source-version reconciliation for the Owner-audited existing Branch Manager provisioning migration `20261210140511`.
- #257 corrected P07 to accept either 401 or 403 for an IT identity with no operational profile/membership, while still rejecting any 2xx data access. #259 corrected the aggregator to count only P01–P09 rather than six informational preflight rows; its recorded run had 9 PASS / 0 FAIL / 0 BLOCKED / 0 SKIPPED.
- #258 merged the manual migration-history repair workflow's 134-source / 137-history preflight and target 132 applied / 2 pending / 0 remote-only. #260 exposed the workflow on the default branch; both remain manual metadata repair, not a migration application.
- None of these workflow registrations alone prove the manual dispatch or current P01–P09 status. Production and release flags remain unchanged.



### #261–#270 — migration repair hardening, Head Office HR and delivery proof

- #261–#265 merged successive fixes to the protected migration-history repair workflow: remote preflight/postflight, remote-targeted metadata repair, non-interactive confirmation, and idempotent handling when the five historical remote-only versions were already reverted. This workflow only repairs migration metadata; it never runs pending DDL.
- #266 merged HR Head Office rules and migration provenance: the Finance Controller job position is assigned only to active `DLC-HQ`, branch roles cannot be assigned to HQ, and permissions are scoped to tenant membership/profile. It also retired a superseded pending tenant-label migration into the archive.
- #267 aligned the HR migration source to applied version `20261211002331` and retained the one intentionally pending POS cash-tender source.
- #268 merged the rebased audited private delivery-proof retrieval Edge action, including permission, evidence, bucket, tenant/branch/dispatch path checks, 60-second signed URL and audit persistence before returning the URL. Its PR explicitly did not deploy the Edge Function to Staging.
- #269 corrected the intentionally pending `20261129133000_pos_single_cash_tender_allocation.sql` source so POS does not deduct raw materials; production batch completion issues raw materials and POS consumes Finished Goods.
- #270 added a replay guard to preserve the final Finished Goods-only POS trigger when that historical pending migration is eventually applied. Neither #269 nor #270 applied the pending migration to Staging.
- The pending migration must remain unapplied until exact-head replay, function-anchor review and current Finished Goods trigger verification pass.

