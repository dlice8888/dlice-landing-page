# FnB OS — 189 Feature ID Row-Level Reconciliation
**Audit date:** 2026-11-29  
**Repository:** `dlice8888/dlice-landing-page`  
**Source branch:** `staging`  
**Working branch:** `audit/feature-crosswalk-reconcile-20261129`

## Canonical row-level result

| Status | Count |
|---|---:|
| PARTIAL | 123 |
| NOT VERIFIED | 65 |
| BLOCKED | 1 |
| DONE | 0 |
| **TOTAL** | **189** |

The staging ledger `docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json` contains 189 feature rows and 189 unique Feature IDs. The staging matrix contains the same 189 IDs in the same order, with matching `audit_status` values.

## Conflicting snapshots

| Snapshot | PARTIAL | NOT VERIFIED | BLOCKED | DONE | Disposition |
|---|---:|---:|---:|---:|---|
| Historical nested matrix checkpoint | 145 | 39 | 5 | 0 | Historical; superseded by later row-level ledger |
| Ledger row-level | 123 | 65 | 1 | 0 | **Canonical current row-level baseline** |
| Matrix row-level | 123 | 65 | 1 | 0 | Matches ledger |
| Matrix `snapshot_at` narrative | 188 | 0 | 1 | 0 | **Rejected: contradicts its own 189 feature rows** |

The matrix also contains an older `audit_reconciliation` narrative with 95/88/6. That narrative is not the row-level count currently stored in the same matrix. These nested historical summaries must not be treated as live totals.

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
