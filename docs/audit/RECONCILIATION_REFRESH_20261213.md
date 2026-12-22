# Reconciliation refresh — 2026-12-13

Repository: `dlice8888/dlice-landing-page`
Staging Supabase project: `higoadrzxnhzbbwhdbmh`
Canonical evidence branch: `reconcile/canonical-18-domains-20261212`

## Exact source and CI snapshot

- PR: #289, base `staging`, current head observed before this document commit: `772a9033b235e90ce8059390534af9018329594e`.
- The previous PR36 matrix is a historical inventory. Its #289 row and some earlier SHA/count fields are stale; this refresh supersedes only the exact-head/CI/staging facts below. The full per-PR matrix remains the path-level disposition inventory, not approval to close or merge.
- Exact-head PR workflow runs at `772a9033b235e90ce8059390534af9018329594e`: 11/11 completed with conclusion `success`:
  - Feature acceptance and Midtrans contracts — 49002659226
  - Free 150-branch PostgreSQL concurrency probe — 49002659180
  - Staging Kitchen KDS Offline Contract Tests — 49002659138
  - Server-only table deny-policy contract — 49002659189
  - Procurement receiving contract — 49002659119
  - Procurement requisition contract — 49002659168
  - Free disposable backup restore drill — 49002659281
  - Free quality checks — 49002659165
  - Staging REST direct-client deny runtime — 49002659228
  - Disposable local Supabase migration replay — 49002659134
  - Free CRM disposable database replay — 49002659132
- These are CI/contract/disposable replay results. They do not establish authenticated browser E2E, staging business transaction execution, or E6.

## Migration crosswalk snapshot

- Supabase live migration history: 142 rows.
- Latest applied version: `20261212164649`, name `20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc`.
- The previous candidate-source reconciliation recorded 142 unique SQL source versions and exact version/name-set parity with live history. Reconfirm source SHA/byte-level provenance on the current branch before any future apply; migration history metadata alone cannot prove applied SQL body identity.
- No migration was applied by this refresh. Do not reapply any of the 142 versions and do not edit `schema_migrations`.

## Independent security review — fresh read-only checks

- 57 public SECURITY DEFINER functions; zero executable by `anon`.
- One SECURITY DEFINER function remains executable by `authenticated`: `public.pos_resolve_tenant_account_type(uuid)`, with fixed `search_path=pg_catalog, public, auth`. Keep as an explicit exception only after independent review of function body, caller authorization, and negative cross-tenant tests.
- Three RLS-enabled tables have no policies:
  - `public.procurement_purchase_order_approval_policies` (FORCE RLS on; no direct anon/authenticated grants)
  - `public.procurement_purchase_order_transitions` (FORCE RLS on; no direct anon/authenticated grants)
  - `public.products` (FORCE RLS off; no direct anon/authenticated grants)
  These appear server-only/default-deny by ACL; do not add permissive policies merely to clear an informational advisor finding.
- `tenant_memberships` has RLS and a `deny_direct_client_access` policy, with no direct anon/authenticated grants.
- `branch_assignments` and `branches` have RLS and explicit `deny_direct_client_access` policies, but direct anon/authenticated table grants remain. Review/revoke these grants in a forward migration if no supported direct-client path depends on them; preserve server-role access and test all callers first.
- Supabase Security Advisor still reports leaked-password protection disabled. It is an Auth project setting and remains unresolved; no setting change was made.
- The advisor also reports the three RLS-enabled/no-policy tables and one authenticated SECURITY DEFINER function as described above.
- These catalog checks do not substitute for full P01–P09 positive/negative runtime tests.

## Workflow consolidation status

- PR #289 records the addition of two reusable workflows and delegation of nine QA jobs across existing callers while retaining original caller workflow files and stable caller job IDs.
- The repository still has 31 workflow YAML files on the candidate branch (29 original plus 2 reusable); the target of at most 18 has NOT been met.
- No workflow was deleted, no trigger or protected environment was removed, and no staging mutation workflow was dispatched in this refresh.
- Continue only by contract-preserving refactors: trigger/path filters, environment, secrets, permissions, concurrency/cancel behavior, artifacts, timeout, checkout ref, and stable required-check contexts must be diffed before replacing each job. Staging mutation workflows remain manual, fixed-ref guarded, explicitly confirmed, and protected by the staging Environment.

## Product verticals and E6

No authenticated business transaction was executed by this refresh. Existing staging data baseline remains non-E6:
- 7 online orders; all have `branch_id=NULL`, `fulfillment_status=unassigned`, `operational_status=received`.
- 21 order items have no price-policy ID/version or immutable price snapshot.
- 6 online-order payment records have no matching settlement items.
- 0 reseller sales orders; 0 reseller sales order items; 0 reseller approval rows.
- 0 HR employee records; 0 production batches; 0 production consumptions.
- POS receipts, fulfillment, settlement and Finance journal aggregate counts are not correlated to the seven online orders and cannot be represented as end-to-end evidence.
- Standard Buyer Order-to-Cash: NOT E6.
- Reseller order → proof/approval → settlement: NOT E6.
- Owner/Workforce onboarding → role/scope permission proof: NOT E6.
- No synthetic transaction rows or direct SQL business-data backfills were created.

## PR / issue governance

- The 36-PR path inventory remains documented in `PR36_RECONCILIATION_EVIDENCE_20261213.md` and the three `PR36_CHANGED_FILE_MANIFEST_20261213_PART*.json` files.
- Dispositions KEEP / ABSORB / BLOCKED are provisional until receiver patches, migrations, dependencies, and tests are integrated and proven. No PR is SUPERSEDED without patch and migration equivalence evidence.
- The repository's current open issues #34, #170, and #45 remain the progress, staging/migration, and fixture/E2E trackers respectively.
- This snapshot does not claim that 36 source PRs have been physically reduced to 18 canonical implementation PRs. The 18-domain consolidation is incomplete.
- Release gates remain `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## Remaining blockers

1. Refresh the per-PR inventory against current heads and capture commits, exact unique files, migrations, dependencies, workflows, review submissions/threads, and exact-head test outcomes before any close/merge.
2. Finish the 18-domain patch absorption; no unaccounted diff or migration may be dropped.
3. Reduce 31 workflow YAML files to at most 18 only after all workflow contracts and required-check names are preserved.
4. Resolve Auth leaked-password protection and branch ACL least-privilege findings through approved settings/forward migration and independent tests.
5. Run authorized authenticated browser/API journeys for Standard Buyer, Reseller, and Owner/Workforce, then reconcile transaction IDs through order, payment, receipt, fulfillment, stock, production, settlement, Finance journal, and audit trail.
6. Obtain exact-head browser/deployment evidence and full P01–P09 plus E6 PASS before changing release gates.

Status: PARTIAL / NOT E6. No merge, production mutation, staging business-data mutation, or release-gate change was performed in this refresh.
