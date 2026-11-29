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

## Next audit slice

Continue blob-level crosswalk in bounded PR batches: enumerate exact PR head/base SHAs and changed files, compare file blobs and migration versions, then map SQL/RPC/ACL/RLS/tests. Start with the active implementation PRs referenced by the ledger and the T01–T39 feature IDs. Do not merge, apply shared staging migrations, dispatch mutation workflows, or change production.
