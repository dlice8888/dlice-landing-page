# FnB OS — 189 Feature ID Row-Level Reconciliation
**Audit date:** 2026-11-29  
**Repository:** `dlice8888/dlice-landing-page`  
**Source branch:** `staging`  
**Working branch:** `audit/feature-crosswalk-reconcile-20261129`

## Canonical row-level result

| Status | Count |
|---|---:|
| PARTIAL | 139 |
| NOT VERIFIED | 49 |
| BLOCKED | 1 |
| DONE | 0 |
| **TOTAL** | **189** |

The staging ledger `docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json` contains 189 feature rows and 189 unique Feature IDs. The staging matrix contains the same 189 IDs in the same order, with matching `audit_status` values.

## Conflicting snapshots

| Snapshot | PARTIAL | NOT VERIFIED | BLOCKED | DONE | Disposition |
|---|---:|---:|---:|---:|---|
| Historical nested matrix checkpoint | 145 | 39 | 5 | 0 | Historical; superseded by later row-level ledger |
| Ledger row-level (2026-11-28 checkpoint) | 123 | 65 | 1 | 0 | Prior canonical checkpoint; superseded by POS implementation increment |
| Matrix row-level (2026-11-28 checkpoint) | 123 | 65 | 1 | 0 | Matched prior ledger checkpoint |
| Current ledger + matrix row-level (2026-12-04) | 139 | 49 | 1 | 0 | **Current canonical counts after reconciling three additional feature-specific source/test mappings** |
| Matrix `snapshot_at` historical narrative | 188 | 0 | 1 | 0 | **Rejected: contradicts its own 189 feature rows** |

The matrix also contains older nested `audit_reconciliation` / `current_reaudit` snapshots with 95/88/6. Those are historical checkpoints, not the current row-level count. These nested historical summaries must not be treated as live totals.

## Crosswalk coverage

- 124 feature rows have candidate PR references.
- 65 feature rows have no candidate PR reference.
- The candidate PR reference is not proof that a specific PR's changed blob implements the feature.
- Evidence strings from all six weighted dimensions are preserved in the JSON crosswalk.
- Source register file/line, candidate PRs, PR evidence, latest implementation commit and dimension evidence are preserved per Feature ID.

## Unresolved blob-level joins

The source ledger does not consistently provide a verified, feature-specific chain for:
1. PR → changed file path → blob SHA;
2. implementation file → canonical migration/version → migration blob;
3. migration → RPC/function signature → function ACL;
4. table/relationship → RLS policy and tenant/branch predicates;
5. exact-head automated test → CI run and artifact;
6. positive staging runtime → business transaction IDs;
7. persisted postconditions → reconciliation artifact / E6.

The JSON uses explicit evidence arrays and labels incomplete joins as requiring review. It does not fabricate missing migration, RPC, RLS, runtime or E6 references.

## Data integrity

- Feature rows: 189
- Unique IDs: 189
- Duplicate IDs: 0
- Missing IDs: 0
- Matrix/ledger status alignment: PASS (189/189)

## Acceptance rule

No Feature ID becomes DONE because a PR exists, a page renders, a migration file exists, a contract test passes, or a Preview is READY. DONE requires all six dimensions: code/UI (20%), database/integrity (20%), authorization (15%), automated tests (15%), positive workflow E2E (20%), and reconciliation/observability (10%). No required E2E step may be BLOCKED or SKIPPED.

## Blob-level crosswalk update — 2026-11-29

The JSON crosswalk now records exact PR heads for all 16 unique candidate PRs and representative file blob SHAs at those exact heads.

| Crosswalk dimension | Verified result |
|---|---:|
| Feature ID rows with candidate PR references | 124 |
| Feature ID rows without candidate PR references | 65 |
| Unique candidate PRs | 16 |
| Candidate PR references across rows | 159 |
| T01–T39 source module blobs | 39/39 |
| T01–T39 contract-test blobs | 39/39 |
| PR #164 official migration blobs in the source manifest | 10 |
| PR #164 adapter/module/test/UI blobs in the source manifest | 39+ |
| Feature-to-every-changed-file lineage | PARTIAL — selected files verified; remaining changed files still require mapping |

Important distinction: 124 is the number of Feature ID rows that have candidate PR references, not the number of unique PRs. The 16-PR inventory records base/head refs, exact head SHA, state/draft/merged disposition, changed-file count, selected source/migration/test blob SHAs, and the remaining file count that has not yet been blob-fetched. A candidate PR is not evidence that every file in that PR implements every Feature ID mapped to it.

### T01–T39 exact source/test mapping

The JSON now has a 39-row ticket crosswalk with each ticket's exact source module path and blob SHA, contract-test path and blob SHA, adapter path where previously specified, migration/RPC paths where verified, and explicit NOT_SPECIFIED / GAP markers where the prior mapping did not supply an adapter, official migration, or SQL test. The erp.html UI blob is recorded, but individual component-to-ticket UI mapping is still not fully linked.

### Exact-head RPC parity — PR #164

Current PR #164 head: 5f19331fb499f33cf55009e543313198e937d939 (open draft, unmerged).

- Adapter RPC calls inspected: 58 across Executive, POS, Order, Menu/Recipe and Kitchen/Production.
- Matching declarations in the PR's official migration batch plus POS checkout lifecycle: 38.
- Missing from official migration source: 20.
  - POS provider/payment/refund/void: 8 missing RPCs.
  - Order Management: 12 RPCs have design-draft declarations only; no official migration in this PR head.
- Menu/Recipe: 9/9 adapter RPC names declared in 20261129050000_menu_recipe_workflows.sql.
- Kitchen/Production: 9/9 adapter RPC names declared in 20261129051000_kitchen_production_workflows.sql.
- The order SQL drafts define 12 functions, but generate_business_order_number and list_order_timeline do not accept the p_actor_user_id argument that the adapter sends. The drafts also have RLS/ACL, capacity-release, catalog-scope and cancellation-compensation gaps; they are not safe to promote unchanged.
- T31–T39 have source modules and unit/contract tests in PR #164, but no new official Inventory/Warehouse migration or dedicated Supabase adapter is in that PR diff. This remains a source-to-database gap, not a DONE feature.

The Kitchen source patch now requires an explicit costing effective date, checks effective root/child BOM versions, rejects missing child BOM versions and depth/cycle violations, and checks tenant recipe scope at production output. Current-head disposable migration replay is still the gate; no staging migration or E6 is claimed.

## Remaining crosswalk work

1. Fetch blob SHAs for every remaining changed file in the 16 candidate PRs; selected manifests are not yet full PR file manifests.
2. Link each of the 124 mapped Feature ID rows to its specific source file(s), canonical migration, RPC signature, function ACL, table/RLS/FK, test and exact-head CI run.
3. Resolve the 20 adapter-to-official-migration RPC gaps before marking POS/Order source parity.
4. Link T31–T39 modules to the existing inventory schema, RLS, server adapter/RPC and persisted movement ledger; do not infer the missing paths.
5. After source readiness, use only the separately approved staging gate for tenant A/B, branch A/B, browser/device E2E and E6 reconciliation.

No merge, shared staging migration, staging mutation workflow, deployment, production mutation or release-flag change is performed by this crosswalk update.


## Latest PR #164 source-head update — 2026-11-29

PR #164 advanced from the previously validated head `5f19331fb499f33cf55009e543313198e937d939` to `22a38cb13cf012bbf1ded7bf8ccd814b7991f2c5`. The 8/8 CI and 19-file / 1,685-assertion disposable replay PASS belong to the previous head `5f193`; the new POS fail-closed changes at `22a38c` require a fresh exact-head CI run and are not yet claimed as passing.

### POS payment safety correction

The POS UI, `dlice-orders` Edge Function and `pos_create_order_with_fulfillment_atomic` SQL were found to permit a paid POS sale for bank-transfer/QRIS/split allocations without a verified provider event. The source now rejects non-cash and split-tender checkout at both the Edge Function and SQL RPC layers, disables those POS UI options, and adds a contract test. Cash remains available.

This is a temporary safety gate, not the completed card/payment integration. The eight payment/provider/refund RPCs remain absent from official migrations. No provider was selected by the user, so no gateway or credentials were assumed.

### Read-only staging schema check

The Supabase project ref `higoadrzxnhzbbwhdbmh` was confirmed as staging and inspected read-only. It has 73 applied migrations; the latest is `20261128083515`. No PR #164 migration was applied to this shared staging project.

Observed transaction row counts: orders 7 (all 7 have `branch_id IS NULL`), payment_records 6, pos_sales 7, pos_sale_tenders 0, payment_settlements 0, payment_settlement_items 0, refund_records 0, finance_journal_entries 0, stock_movements 30.

Schema implications:
- Orders has no `tenant_id`; all seven existing staging orders have no branch association. These legacy rows cannot safely be routed by tenant without additional ownership evidence.
- POS sales, POS sale tenders, stock movements and finance journal entries have `branch_id` but no `tenant_id`.
- Payment settlements and settlement items have neither `tenant_id` nor `branch_id`; refund records have `branch_id` but no `tenant_id`.
- Existing POS tender/payment-method constraints do not include card.
- RLS is enabled on the inspected transaction tables. This inspection performed no mutation.

The absence of staging settlement, refund and finance-journal rows means no POS financial E6 reconciliation can be claimed from this dataset. The next source step is a tenant-scoped transaction/payment schema and verified provider event lifecycle, followed by an explicit provider choice. Shared staging acceptance remains deferred until the source is ready.


## Cross-domain RPC and RLS parity — 2026-11-29

The canonical renamed PR153 migrations were located in the current source branch and matched to the Edge Function and server adapters. This resolves the earlier false alarm caused by looking up the original pre-rename migration filenames.

- 56 unique CRM/HR/Franchise/Procurement/Delivery/SaaS/BI Edge Function RPC names: **56/56 declared** in the official migration set.
- BI adapter: 6/6 RPCs matched.
- Delivery adapter: 10/10 RPCs matched.
- SaaS adapter: 9/9 RPCs matched.
- Branch Operations repository adapter: 11/11 RPCs matched; it injects tenant, branch and actor scope arguments.
- A read-only signature probe checked 148 RPC call occurrences / 130 unique names against the shared staging database. 115 existing functions were found with **zero required-argument name mismatches**. The 15 absent functions are new PR164 Executive/POS functions whose migrations have not been applied to shared staging.

Migration declaration counts: CRM 21, HR 26, Delivery 15, Franchise 13, Procurement Supplier 3, BI 7, SaaS 9, Executive 3, Branch Operations 14. The Edge Function directly calls 12 CRM, 16 HR, 11 Franchise, 3 Procurement Supplier, 5 Delivery, 6 SaaS and 3 BI RPCs. Branch Operations uses its dedicated 11-RPC repository.

### Remaining domain gaps

- **HR payroll payout extension:** PR #146's adapter calls six bank-statement/payment-clearing RPC names; none are in the official HR migration, and PR #146 has no SQL migration. This remains draft-only; do not enable real payouts.
- **Finance:** HR payroll finance posting and CRM financial-close projection exist, but the finance budget/consolidation source module has no dedicated Supabase adapter/RPC lineage in this source set.
- **Quality:** PR #150 contains design-draft SQL/pgTAP only; no official migration or persisted adapter.
- **Inventory/Warehouse T31–T39:** source modules/tests exist, but no dedicated Supabase adapter and no new official migration in PR #164.
- **Order Management T10–T16:** 12 RPCs remain draft-only and are not official migrations.
- **POS payment/card/refund/settlement:** eight RPCs remain missing from official migrations; noncash/split tender is now fail-closed.

### RLS and function ACL snapshot

Read-only inspection found 72 domain tables with RLS enabled and one policy per table; **0/72 have FORCE ROW LEVEL SECURITY**. The inspected domain RPCs are SECURITY INVOKER, and adapter-called functions are not executable by anon/authenticated; service_role is the intended execution role. Branch Operations functions use `search_path=public, pg_temp`, while the other inspected domain functions use an empty search_path. Treat FORCE RLS and Branch Operations search_path as hardening review items; no shared staging schema mutation was performed.

PR #164 current head is now `d13b405c3dabd21c2289cfdd6a86acd167583dd3`. Its latest eight workflow checks were still in progress at the last poll; previous PASS results must not be attributed to this newer head.


## Order Management draft promotion review — 2026-11-29

The current T10–T16 adapter signatures now include `p_actor_user_id` for both `generate_business_order_number` and `list_order_timeline`; the earlier signature mismatch is resolved in the draft. However, the two SQL files remain rollback-only drafts and are **not promotable** because source review found:

1. `order_business_number_sequences` is included in the RLS loop before its `CREATE TABLE`, so executing the draft would fail.
2. `generate_business_order_number` has five arguments, but its REVOKE/GRANT statements use a four-argument signature.
3. `append_order_timeline_event` accepts but does not persist/use `p_idempotency_key`; it updates order status directly instead of calling `pos_transition_order_state_atomic`.
4. `cancel_order_with_compensations` records `refund_requested` without creating a `refund_records` row and does not call branch-capacity release.
5. `reserve_order_branch` loads an order by ID only, without proving its existing branch belongs to the supplied tenant. An unassigned legacy order can therefore be claimed by a different tenant.
6. Availability and routing omit the approved `tenant_product_catalog` mapping and `branch_product_availability` checks.
7. Postal-code routing writes `branch_selection_source='staff_assignment'`.
8. `release_order_branch_capacity` has no once-only release marker; retries can decrement slot capacity repeatedly.
9. `quote_order_availability` has the same catalog/branch-availability omission.

These are source blockers, not merely missing staging evidence. Do not create or apply an official Order Management migration until these are corrected and disposable replay/pgTAP tests cover the tenant boundary, idempotency, state-transition, refund and capacity-compensation paths.


## Latest exact-head CI poll — PR #164

PR #164 current head advanced to `db906bf262306a898bf3372bccce4c5401aacc0c`. At the latest poll: six of eight PR workflows had completed successfully; the disposable migration replay and CRM disposable replay were still in progress. The replay result is not yet claimed. No shared staging migration or E2E workflow was run.


## Order Management draft status correction — latest PR #164 head

At PR #164 head `836880c65e0615a211630d872753064cb84f71ca`, three earlier draft blockers have been corrected: the sequence table now precedes its RLS loop, the generate-number grants use the five-argument signature, and timeline events persist/use the idempotency key for replay. Actor signatures also match the adapter.

Seven promotion blockers remain: timeline status updates still bypass `pos_transition_order_state_atomic`; cancellation does not create a refund record or decrement/release all reserved capacity; routing does not verify the order's existing branch belongs to the requested tenant; route/quote omit approved tenant catalog and branch availability; postal routing is mislabeled as staff assignment; and capacity release has no once-only marker. The SQL remains rollback-only draft and is not promoted.


## Read-only POS transaction reconciliation snapshot — 2026-11-29

Shared staging contains seven QA POS sales, all `cash/paid`, total IDR 700. Each of the seven has exactly one served KDS ticket and two POS-referenced stock issue movements. The aggregate POS stock issue count is 14 movements / quantity 420. Eight POS shifts are closed. Audit events include seven `pos_sale_created`, eight `pos_shift_opened`, eight `pos_shift_closed`, and 28 `kitchen_ticket_transition` entries.

The reconciliation breaks at the financial evidence layer:
- 0/7 sales have `pos_sale_tenders` rows.
- 0/7 sales have immutable `pos_sale_receipts`.
- 0 cash reconciliations despite eight closed shifts.
- 0 payment settlements, 0 settlement items, 0 refund records, 0 Finance journal entries.

Therefore current staging proves POS-to-KDS and POS-to-stock linkage for these QA fixtures, but **does not prove full E6 reconciliation**. The next acceptance must create/reconcile tender allocation, immutable receipt, cash drawer reconciliation, settlement/refund and Finance journal lineage before any sale is marked fully reconciled.


## Exact-head acceptance result — PR #164 head 836880

The latest PR #164 head is `836880c65e0615a211630d872753064cb84f71ca`. All **8/8** PR-triggered workflows completed successfully. Disposable local Supabase replay passed **19 pgTAP files / 1,692 assertions**. The Free CRM disposable database replay also passed. This is source/disposable CI evidence only; it does not mean the rollback-only Order Management drafts were applied, nor does it replace authenticated shared-staging tenant A/B, browser/device E2E or E6 reconciliation.


## PR #164 head advanced after the 8/8 pass

PR #164 has since advanced to `f04cfd7dba690f2feec0c92e95be2050a2077ff5`, adding `tenant-permissions.ts` and its tests. At the last poll, the disposable migration replay was pending; the other current-head checks had not yet been observed. The 8/8 / 1,692-assertion PASS remains valid for the immediately previous head `836880c65e0615a211630d872753064cb84f71ca`, not automatically for `f04cfd`.


## PR #164 moving-head status

PR #164 advanced again to `90548ce860e7adc7628b32e13dae996811ac4b0e`. The inspected POS fail-closed files, Order Management drafts and tenant-permissions source/test blobs are unchanged from the previously reviewed versions. The intermediate `f04cfd` run set ended with five successes and three cancellations while the branch was advancing; those cancellations are not acceptance evidence. The previous stable head `836880` remains the latest fully validated head (8/8 workflows, 19 pgTAP files / 1,692 assertions). Current-head CI for `90548` is not yet observed.


## Live staging revalidation — 2026-11-29

The current Supabase staging project `higoadrzxnhzbbwhdbmh` is ACTIVE_HEALTHY. Its live migration history contains **82 applied migrations**; the latest is `20261129104925` / `20261129153000_refund_request_atomic`. This supersedes the stale historical snapshot that listed 73 migrations through `20261128083515`.

The complete 82-row inventory is recorded in `docs/audit/STAGING_MIGRATION_CROSSWALK_20261129.json`. All applied versions are inventoried, but exact migration-to-Feature-ID joins remain pending source-blob, DDL, RPC/ACL, RLS, test and runtime inspection. Candidate domain labels in that artifact are search hints, not accepted mappings.

### POS E6 — current live evidence

| Record set | Rows |
|---|---:|
| POS sales / items / shifts / KDS tickets / stock movements | 7 / 7 / 8 / 7 / 30 |
| POS tenders / immutable receipts / fulfillment / fulfillment events | 0 / 0 / 0 / 0 |
| Cash movements / shift close snapshots / cash reconciliation snapshots | 0 / 0 / 0 |
| Settlements / settlement items / refunds / Finance journal entries | 0 / 0 / 0 / 0 |

The seven historical QA sales must not be repaired by fabricating missing financial rows. A new authenticated QA transaction is required for positive E6 acceptance.

### NOT VERIFIED remediation register

The exact 65 NOT VERIFIED Feature IDs have been extracted from the canonical 189-row crosswalk into `docs/audit/NOT_VERIFIED_REMEDIATION_BACKLOG_20261129.json`. Each record preserves the Feature ID, PRD requirement, source register location, known gap, prior candidate PR references, and required source/database/authorization/test/E2E/reconciliation work. These are READY_FOR_IMPLEMENTATION work items, not claims that code work has already begun.

Tracking issue: #170.


## 2026-11-29 POS implementation increment — current row-level reconciliation

The canonical ledger and matrix have been refreshed after feature-specific POS implementation work and source-to-database mapping. Thirteen features moved from NOT VERIFIED to PARTIAL because concrete implementation, migration, authorization and test references are now linked (seven POS plus six Executive/CRM/Procurement/Branch Operations features). No E2E or E6 credit was awarded.

| Current status | Count |
|---|---:|
| PARTIAL | 136 |
| NOT VERIFIED | 52 |
| BLOCKED | 1 |
| DONE | 0 |
| **TOTAL** | **189** |

The 13 previously reclassified Feature IDs are D02-F01, D02-F02, D02-F03, D02-F06, D02-F09, D02-F11, D02-F13, D01-F02, D01-F07, D10-F05, D07-F03, D08-F02 and D08-F06. All 13 POS features are now in active implementation (13 PARTIAL / 0 NOT VERIFIED); this is implementation-start coverage, not completion.

### Applied migration source mapping

- Staging inventory: **82/82** applied migration versions now map to an exact repository migration path and source blob SHA at PR #164 source commit `15f93e1b9e73b5e81fe5f75e38a1022f6fa4e8e3`.
- **82/82** applied migrations now have an individual Feature ID join, classified as either feature DDL/RPC lineage or supporting schema/security/index lineage. All 82 also have exact repository source path and blob SHA mappings.
- **118/189** Feature IDs currently link to at least one applied migration. A migration-to-feature join is source lineage only; it does not prove that the workflow is complete, runtime-tested or E6-reconciled.
- The separate candidate `20261129133000_pos_single_cash_tender_allocation.sql` is present in PR #164 source but is **not** among the 82 applied staging migrations. Do not count it as deployed or use it as staging evidence.

### POS source change

PR #164 now creates the immutable POS receipt from inside `pos_create_order_with_fulfillment_atomic`, after the sale and fulfillment rows/events are written and before the RPC returns. It validates receipt id/version/snapshot, stores the receipt in the idempotent response and adds receipt lineage to the fulfillment audit event. A receipt failure raises `POS_RECEIPT_PERSISTENCE_REQUIRED`, rolling back the sale, fulfillment and audit work together.

Source commit containing the migration and contract-test change: `15f93e1b9e73b5e81fe5f75e38a1022f6fa4e8e3`. PR #164 remains Draft/Open/unmerged. Exact-head Free quality checks passed; the disposable migration replay and CRM replay were still in progress at the latest poll, so no replay PASS is claimed.

### POS E6 remains NOT PROVEN

The read-only staging baseline still contains 7 POS sales, 7 items, 8 shifts, 7 KDS tickets and 30 stock movements, but 0 tender rows, 0 immutable POS receipts, 0 cash reconciliation snapshots, 0 settlements/items, 0 refunds and 0 Finance journal entries. Historical sales must not be backfilled with fabricated financial rows. A new authenticated QA sale is required for positive E6, with exact sale/tender/receipt/cash/stock/KDS/settlement/refund/Finance/audit reconciliation.

No staging migration, shared business-data mutation, production mutation, merge, deployment or release action was performed. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.


### Migration immutability correction — 2026-11-29

The already-applied POS migration `20261129104914_20261128104000_pos_sale_fulfillment_types.sql` is restored to its original blob SHA `499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1`. The atomic receipt enhancement is isolated in the new source-only migration `20261129180000_pos_atomic_receipt_persistence.sql`, separately inventoried with blob SHA `93c52efdc9fe52a3a993d3dd552d6e1bf5b608c2`. It is **not applied to shared staging** and does not change the 82-migration applied count.

The three source-only candidates are now inventoried separately: `20261129133000_pos_single_cash_tender_allocation.sql`, `20261129170000_catalog_publication_active_product_guard.sql`, and `20261129180000_pos_atomic_receipt_persistence.sql`. They must not be counted as deployed staging schema. The prior PR #164 head `007ffc7df71f3e209325f72f8d30e48cce87efe2` passed eight workflows before this correction; the additive migration and updated test introduced afterward require a fresh exact-head CI and disposable replay. No shared staging migration has been applied.


The corrected additive migration/test source commit `b1eec7776ed0a00561769a1f1f4a6083bb1516d7` has a successful Free quality check (`46261895687`), including all repository contract tests and the new atomic-receipt contract. Disposable local Supabase migration replay `46261895684` remains in progress; the CRM disposable replay was cancelled on PR-head advancement. The migration replay is not marked PASS until the workflow completes. No shared staging migration was applied.


### Completion of 82-migration individual Feature ID crosswalk

The migration inventory now contains **82/82 applied migration rows with a Feature ID mapping** and **82/82 exact repository source blob matches**. Each row is classified as feature DDL/RPC or supporting schema/security/index lineage. The Feature ID crosswalk now links **118/189 features** to at least one applied migration. Three additional source-only migrations remain separately identified and are not included in the 82 applied rows. This closes the migration-to-Feature-ID mapping task; it does not close the remaining source/UI/RPC/RLS/test/runtime acceptance gaps.


### Exact-head disposable validation completed

PR #164 exact head `ecb53604b879ed28dc70ec4c121487eaf126f0ab` passed all nine workflow runs. In particular, the additive POS receipt migration passed disposable local Supabase migration replay (`46262006088`), the CRM disposable database replay passed (`46262006056`), and Free quality checks passed (`46262006023`). Procurement requisition/receiving, same-tenant stock-transfer boundary, KDS offline contract and staging CORS probes also passed. The CORS probe is not a business transaction test. No authenticated shared-staging POS sale was executed and POS E6 remains NOT PROVEN.


## Canonical matrix/ledger parity correction — 2026-12-04

The ledger and matrix are reconciled to the ledger's feature-level evidence. Three matrix rows were stale and now match the canonical ledger:

- **D07-F05 — Purchase order draft, submit, approval, ordered:** remains PARTIAL because PR #175 supplies a feature-specific workflow module and passing contract tests (685/685); tenant-scoped PO persistence, policy tables/RPC, RLS/ACL, UI and authenticated PO→GRN→AP E6 remain unproven.
- **D07-F06 — Approval limits by value/category:** remains PARTIAL for the same mapped PR #175 source/test evidence; configurable thresholds, persistence, delegation and runtime acceptance remain unproven.
- **D10-F03 — Customer segments:** remains PARTIAL because PR #176 supplies segmentation engine source and passing contract tests; segment persistence, Supabase adapter/RPC, UI, RLS/ACL and authenticated E6 remain unproven.

The corrected canonical totals are **139 PARTIAL / 49 NOT VERIFIED / 1 BLOCKED / 0 DONE = 189**. This is an audit-row reconciliation, not progress awarded for a merge or Preview deployment. No feature is marked DONE; no E2E/E6 evidence was added by this correction.
