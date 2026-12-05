# D’Lice FnB OS — Live Platform Audit
**Audit date:** 2026-12-05  
**Repository:** `dlice8888/dlice-landing-page`  
**Audited branch head:** `158ab9904a76479fc76f5d9aa30dd50623766014` (Vercel deployment metadata for `staging`)  
**Supabase target:** `dlice-staging` / `higoadrzxnhzbbwhdbmh`  
**Production:** read-only; no production mutation or release performed.

## 0. PRD source and snapshot freshness

- Canonical source register: `docs/FNB_OS_PRD_FEATURE_REGISTER_2026-10-23.md`, snapshot dated 2026-10-23. It contains 18 domain sections and 189 feature rows; it explicitly says no domain is fully complete and treats tables, menu items, handlers and green builds as insufficient acceptance evidence.
- The source register's old release caveats still cite `dlice-orders` v51 and 69 unused-index findings. Those figures are superseded by this live audit: Edge Function v102 and 135 unused-index advisor suggestions.
- The PRD register and implementation matrix are evidence baselines, not a fresh confirmation that the full blueprint is implemented. The live audit below is the current platform checkpoint; all conflicting historical rollups remain visible until the 189 Feature IDs are reconciled.

## 1. Executive result

The platform has substantial schema and source implementation, but it is **not yet accepted as a 150-branch operating system**. The current evidence supports a staging engineering baseline, not production readiness.

| Area | Live finding | Acceptance |
|---|---|---|
| Supabase schema | 219/219 public tables have RLS; 218 tables have policies; 62 use FORCE RLS | Partial; table-policy intent and role access still require review |
| Privileged SQL | 47 public SECURITY DEFINER functions; all have a configured search_path; none are executable by anon/authenticated | Pass for this narrow static ACL check only |
| Edge Function | `dlice-orders` active v102, `verify_jwt=false`; all 3 deployed source files byte-match `staging` | Source/runtime parity verified; authenticated route E2E still open |
| Tenant acceptance | P01–P09 workflow_dispatch has no run for merged PR #219 | Not run; tenant release remains HOLD |
| Branch scale | 156 branch rows, only 6 active across 3 tenants; D’Lice tenant has 154 rows, 4 active | Not ready for 150 active branches |
| POS/Finance data | 130 POS sales, 100 tenders, 100 receipts, 66 settlements, 166 journals; 0 fiscal periods | Data exists; end-to-end reconciliation not established |
| Domain lifecycle data | CRM, HR, Delivery, Franchise, BI, SaaS subscription, procurement PO/GRN, stock transfer/count and branch task sample tables have zero rows | No lifecycle E2E evidence in these tables |
| Vercel | Latest staging-branch deployment READY, target=null; SSO enabled; no custom environment | Preview/build evidence only, not a dedicated staging runtime |
| PR hygiene | 23 open PRs | Consolidation and base-branch correction required |

## 2. Supabase — live staging audit

### Database and authorization

- PostgreSQL 17.11; 219 public base tables.
- RLS enabled on 219/219 tables; FORCE RLS on 62; 218 tables have at least one policy.
- `products` is the one RLS-enabled table without a policy. Current inspected table grants show no direct `anon` or `authenticated` access; this is deny-by-default, but the catalog access path must be explicitly confirmed as server-only or given a least-privilege policy.
- The sampled core tables (`tenants`, `branches`, `tenant_memberships`, `branch_assignments`, `pos_sales`, tenders, receipts, `kitchen_tickets`, `stock_movements`, `inventory_items`) use explicit `deny_direct_client_access` policies with `USING false` and `WITH CHECK false` for `anon` and `authenticated`. The simulated authenticated SQL session therefore saw zero rows. This is a fail-closed, server-mediated access model—not per-tenant row visibility through PostgREST. User-level tenant/branch isolation consequently depends on the Edge Function authorization and branch-scope checks while service-role access bypasses RLS. P01–P09 must prove both direct-client denial and cross-tenant/cross-branch denial through every privileged Edge Function route.
- 47 public SECURITY DEFINER functions were counted. All have a configured `search_path`; none has EXECUTE for `anon` or `authenticated` in the inspected role check.
- Supabase security advisor: one warning — leaked-password protection is disabled; one informational RLS-without-policy finding for `products`.
- Performance advisor: 323 unindexed foreign keys and 135 unused-index suggestions. These are review candidates, not blanket instructions to create/drop indexes. Query workload, existing composite indexes, write cost and migration replay must be checked first.
- Migration history contains 122 records; latest applied version is `20261204194610`. PR #220 migration `20261205150000_audited_branch_manager_sales_admin_activation` is present in the repository but **not applied** to staging; its RPC is absent. Do not use MCP `apply_migration` to bypass source migration provenance. Apply through the repository’s Supabase CLI migration workflow after the migration is reviewed and exact-version replay is confirmed.

### Tenant and branch topology

- 3 tenants and 156 branch rows.
- `dlice-default`: 154 branch rows, 4 active.
- `dlice-qa-isolation-b`: 1 active branch, tenant status `trial`.
- `qa-reseller-e6-20261130`: 1 active branch, tenant status `trial`.
- Total active branches: 6. This is not evidence of 150 operating branches. The D’Lice tenant has 150 non-active branch rows relative to the current 154-row count; their intended status and rollout plan must be reconciled before load/scale acceptance.

### Persisted workflow data (row counts, read-only)

| Entity | Rows |
|---|---:|
| Orders | 7 |
| POS sales | 130 |
| POS sale tenders | 100 |
| POS sale receipts | 100 |
| Payment settlements | 66 |
| Finance journal entries | 166 |
| Kitchen tickets | 107 |
| Stock movements | 46 |
| Fiscal periods / OPEN periods | 0 / 0 |

### POS-to-Finance reconciliation detail

A read-only join across POS sales, tenders, receipts and POS-sourced Finance journals found:

- 130 POS sales: 107 marked paid (Rp5,761,100 total) and 23 pending (Rp1,380,000 total).
- 100 sales have a tender, immutable receipt and POS-sourced journal. All 100 tender allocations sum exactly to their sale total.
- **7 paid Cash sales at QA-DLICE-A, Rp100 each (Rp700 total), have no tender, receipt or POS-sourced journal.** They match the historical-cash repair population already tracked by PR #215/#216. This is a known reconciliation gap, not a permission to backfill.
- The 7 online orders are in operational status `received`; 3 paid, 3 unpaid and 1 pending verification. All 7 still have fulfillment status `unassigned`.
- KDS has 99 `queued` tickets and 8 `served` tickets; no other ticket statuses were present in this snapshot.

Branch-level detail clarifies the operational gap:

- `QA-DLICE-A`: 11 paid Cash sales; 4 have tender/receipt/journal and 7 are the historical Rp100 exceptions. All 11 have stock-issue movements; 8 KDS tickets are served and 3 remain queued.
- `QA-RESELLER-E6`: 96 paid sales — 34 bank transfer, 26 Cash, 3 Midtrans and 33 QRIS. All 96 have tender/receipt/journal, but **all 96 KDS tickets remain queued and zero have a POS stock-issue movement**. The 22 unpaid Midtrans attempts and one unpaid bank-transfer sale have no tender and no KDS ticket.
- Therefore the 99 queued KDS tickets are exactly 96 at `QA-RESELLER-E6` plus 3 at `QA-DLICE-A`. The 23 pending sales have no tender; payment verification is not being mistaken for a paid sale in this sample.

This snapshot does not prove the 100 matched sales are fully reconciled to provider bank settlement, and the 166 total Finance journal rows include sources other than POS. The seven historical Cash sales must remain blocked until the authorized Finance Controller, approval decisions, OPEN fiscal period and posting date exist. The 96 Reseller sales also require an authenticated KDS → stock consumption → fulfillment reconciliation before the Reseller workflow can be accepted.

The staging branch contains `tests/staging/kds-pos-stock-positive.mjs`, a detailed positive-path harness, but the matching `.github/workflows/staging-kds-pos-stock-positive-e2e.yml` exists only on `main`, not on `staging`. The harness creates a synthetic QA Cash sale, stock adjustments, cash movements and a shift-close snapshot. It was not run: the current project guard prohibits fabricated financial evidence, and the harness requires an explicit test-transaction approval before dispatch. Porting it requires a manual-only workflow with a clear confirmation input and protected staging secrets.

The recipe/inventory data explains why that path cannot currently complete: `pos_sale_recipe_snapshots` = 0, `recipe_bom_versions` = 0, `recipe_bom_lines` = 0, `tenant_recipe_scopes` = 0, and only one recipe row exists globally. `tenant_inventory_catalog` has two active mappings each for `dlice-default` and `dlice-qa-isolation-b`, but no mapping for the Reseller QA tenant. The Reseller sales have 119 sale-item rows, yet no approved tenant recipe/BOM/inventory mapping to support stock consumption. Do not invent those mappings; they require verified product, recipe, ingredient, UOM and effective-date decisions.

The following representative lifecycle tables currently contain zero rows: CRM customers and loyalty ledger; HR employee records, attendance and payroll runs; delivery dispatches; franchise applications; BI metric snapshots; SaaS tenant subscriptions; executive operational alerts; branch operations tasks; purchase requisitions, purchase orders and purchase receipts; stock transfers and stock counts. Empty tables do not prove that code is absent, but they do mean these staging datasets cannot demonstrate those lifecycle workflows.

### Edge Function parity

- `dlice-orders`: ACTIVE, version 102, `verify_jwt=false`.
- Deployed `index.ts`, `tenant-permissions.ts`, and `password-security.ts` byte-match the corresponding files on `staging`.
- Deployed source contains `shouldBlockTenantSensitiveAction`; the stale `TENANT_SCOPE_UNCERTIFIED_ACTIONS` gate is absent.
- Preserve `verify_jwt=false` until every route is reviewed: this function uses custom bearer verification and has mixed public/authenticated route contracts. Do not flip the flag globally.
- Source constants keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. The authenticated P01–P09 acceptance workflow remains unexecuted.

### Storage, scheduled jobs and complete Edge Function inventory

- 4 Storage buckets exist: `branch-ops-evidence`, `dlice-payment-assets`, `dlice-payment-proofs` are private; `dlice-product-photos` is public. `storage.objects` has RLS enabled and no Storage policies. Direct `anon`/`authenticated` object operations therefore remain policy-denied; private evidence/proof upload and download must go through a deliberately authorized server-side path. Public product-photo downloads are intentionally public; verify that no private object is ever placed in that bucket.
- 8 Edge Functions are ACTIVE: `dlice-orders` v102, `pos-midtrans-payment` v15, `midtrans-pos-webhook` v11, `hr-payroll-provider-webhook` v13, `pos-refund` v11, `pos-manual-payment` v14, `midtrans-status-audit` v12, and `branch-operations` v13.
- `verify_jwt=false` is used by `dlice-orders`, `midtrans-pos-webhook`, and `hr-payroll-provider-webhook`. Source inspection confirms custom bearer/Auth checks in `dlice-orders`, Midtrans SHA-512 notification signature verification, and payroll raw-body HMAC-SHA256 verification. Preserve these route-specific controls; do not change the JWT setting globally.
- Deployed source for the seven tracked functions byte-matches their `staging` source, including the Branch Operations shared repository module. **Exception:** `midtrans-status-audit` v12 is active but has no corresponding source file in the `staging` repository. The deployed function is JWT-protected, requires `app_metadata.platform_owner=true` and an explicit read-only confirmation, is sandbox-only, and performs GET status lookups for 18 fixed order IDs. It does not write D’Lice or Midtrans records. A source-recovery candidate is now in draft PR #223: the fixed IDs are replaced with a bounded, validated request list; owner-only, sandbox-only, explicit-confirmation and read-only behavior are preserved. Exact-head Free quality checks pass; Vercel preview was rate-limited. No function was deployed or deleted.
- One active `pg_cron` job, `dlice-operational-retention`, runs daily at 03:17 UTC. The last 10 recorded runs succeeded. Its function deletes rate-limit rows older than 30 days and funnel metrics older than 730 days; the function documents orders, payment proofs, notifications and audit logs as preserved.

### Runtime log window (last 24 hours)

- Supabase function-edge logs contain 147 requests, all `OPTIONS` preflights to `dlice-orders`: 98 returned 200 and 49 returned 403. No POST invocation was present in this log window.
- Function lifecycle logs show 47 `Boot` and 47 `Shutdown/EarlyDrop` events for `dlice-orders`; no function-level ERROR event appeared in the returned sample.
- Gateway logs show one network-ban retrieval request. No current authenticated business-operation traffic was evidenced in this 24-hour window.
- The 403 preflights need origin-level review before changing CORS; do not broaden `DLICE_ALLOWED_ORIGINS` blindly. The lack of POST requests means runtime E2E must be run explicitly rather than inferred from healthy function deployment.



## 3. GitHub — branch and pull-request audit

### Open PR inventory

24 open PRs at latest recheck:  
`#223 #177 #216 #215 #217 #175 #161 #119 #164 #181 #163 #162 #167 #160 #150 #146 #123 #127 #111 #108 #71 #107 #117 #104`.

Merged into `staging` in the latest integration chain:
- #218 — per-action tenant-sensitive route gate.
- #219 — manual staging tenant-isolation acceptance workflow.
- #220 — audited Tenant B branch-manager profile activation path.

Important unresolved items:
- **#219:** its workflow is manual. No `workflow_dispatch` run exists for the merged commit; do not report P01–P09 as PASS. The fixture helper explicitly preflights the audited profile-activation RPC added by #220; because that migration is not applied, the workflow must stop before fixture mutation until the migration is applied through the exact-version CLI path.
- **#220:** exact-head CI passed (Free quality, KDS offline, Feature/Midtrans contracts, disposable migration replay and CRM disposable replay). No PR review submission is recorded. Migration is still source-only and not applied to staging. The function is narrowly scoped to the existing QA-TENANT-B branch-manager fixture; it must not be generalized as a production profile-management RPC.
- **#223 (new Draft):** source recovery for deployed `midtrans-status-audit` v12. Exact-head Free quality checks PASS; Vercel preview is blocked by the project build-rate limit. The PR is mergeable to `staging`, but remains Draft and has not been deployed.
- **#215/#216:** both are historical Cash repair paths for the same seven QA-DLICE-A sales. Keep one canonical posting/approval path; do not merge or execute both. Finance posting remains blocked by 0 fiscal periods, 0 OPEN periods and no authorized Finance Controller branch assignment/approval.
- **#217:** targets `main`, is not mergeable, and carries 657 changed files / 155,764 additions / 24 deletions / 1,227 commits. Treat as an anomalous branch-history candidate; do not merge into `main` or `staging` as-is.
- Exact-head automation rechecked: #215 has 9/9 workflows PASS; #216 has 5/5 PASS; #164 has 9/9 PASS; #181 has 9/9 PASS; #163 has 8/8 PASS; #162 has 7/7 PASS. These are code/contract/disposable-replay results, not authenticated staging E2E.
- #175 has one Free quality workflow PASS but is stacked on #164; #161 has no workflow run for its inspected head. Do not infer its acceptance from parent checks.

- **#164:** 39-workflow foundation, 26,836 additions / 272 deletions, not currently mergeable. #175 and #161 are stacked on #164; validate/rebase the stack as one dependency chain rather than merging children independently.
- **#162/#163:** both are stacked on the same Executive/POS feature base and overlap in sales-monitor/approval work. Reconcile into one canonical implementation.
- **#181:** its Standard-tenant HQ manual bank/QRIS path must be reconciled against the approved payment direction: Standard non-cash via Midtrans; Reseller transfer/static QRIS with proof and HQ approval. Do not activate conflicting payment paths.
- **#119/#104/#117/#217:** target `main`; no production merge or deployment is authorized by this audit.

## 4. Vercel — live project audit

- Project `dlice-landing-page`; latest deployment points to branch `staging`, commit `158ab9904a76479fc76f5d9aa30dd50623766014`, state READY.
- Deployment target is null (not a Production promotion). The project reports `live=false`.
- SSO protection is enabled for deployments except custom domains. The verified custom domain `dlice.vercel.app` is attached with no branch-specific mapping; Vercel SSO therefore does not protect requests through that custom domain. Confirm whether it is intentionally public and ensure ERP routes enforce application-level Auth/RLS independently. No domain/protection setting was changed.
- No custom Vercel environment exists. The staging branch currently uses Preview/Development environment variables; Production has separate Production-only Supabase URL and publishable-key variables. No secret values were read or copied into this report.
- The custom domain inventory currently exposes `dlice.vercel.app`; the latest deployment is still Preview/build evidence, not authenticated browser acceptance.

## 5. PRD matrix integrity

The repository contains 189 feature records across 18 domains, but its rollups are not reconciled:
- `current_totals`: 139 PARTIAL / 49 NOT VERIFIED / 1 BLOCKED / 0 DONE.
- `latest_reaudit.feature_distribution`: 95 PARTIAL / 88 NOT VERIFIED / 6 BLOCKED / 0 DONE.
- Nested domain feature entries account for 139 PARTIAL / 39 NOT VERIFIED / 1 BLOCKED; 10 feature records have no recognized `audit_status` value in that nested view.
- All 18 domain-level summaries are PARTIAL.

These are conflicting snapshots, not a valid single current status distribution. No feature may be promoted to DONE because of PR presence, migration existence, preview readiness or unit/contract tests alone. Reconcile all 189 Feature IDs and their six evidence dimensions before publishing a new completion percentage.

## 6. Implementation sequence and acceptance gates

1. **P0 — tenant isolation:** review and apply the exact PR #220 migration through Supabase CLI; manually run the merged staging-only workflow from `staging`; capture P01–P09 and supplemental probes. Keep both release flags false until every required negative test passes.
2. **P0 — identity and leaked-password protection:** enable Supabase native leaked-password protection through Auth configuration, then verify direct Auth password-update paths. The Edge Function Pwned Password check is not a substitute for the native Auth setting.
3. **P1 — POS and Finance:** reconcile each eligible POS sale to tender, immutable receipt, settlement and Finance source journal; separate historical adjustment approvals from live sales. Create/authorize an OPEN fiscal period only through Finance's legitimate control process.
4. **P1 — order/KDS/stock:** prove order/payment/fulfillment state separation, idempotent payment callback, one-time stock consumption, kitchen handover and stock ledger reconciliation with a real authenticated staging order.
5. **P2 — procurement:** complete PR → PO → approval → GRN → invoice/AP lifecycle with branch/tenant scope and three-way match.
6. **P2 — CRM/HR/Delivery/Franchise/BI/SaaS:** move from source/contract-only implementations to persisted, authenticated tenant workflows and reconciliation evidence; zero-row representative tables need real staging lifecycle evidence.
7. **P3 — scale and resilience:** reconcile the 150-branch inventory/status model, run peak concurrency/load tests, backup/restore, offline retry, webhook replay, monitoring and pilot rollback.
8. **PR consolidation:** rebase feature stacks onto current `staging`, remove duplicate Finance and Executive paths, and keep all `main`/production PRs audit-only until separate release authorization.

## 7. Safety and work performed

This audit used read-only Supabase queries, GitHub source/PR/CI inspection and Vercel metadata inspection. No business rows, Auth identities, secrets, fiscal periods, approval records, migration history, production resources or release flags were mutated. No production deployment was triggered.

**Current decision: STAGING ENGINEERING IN PROGRESS; TENANT RELEASE HOLD; FINANCE POSTING HOLD; PRODUCTION RELEASE HOLD.**
