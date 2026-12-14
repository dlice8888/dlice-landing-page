# PR and Actions Workflow Disposition Inventory — 2026-12-12

**Repository:** `dlice8888/dlice-landing-page`  
**Inventory base:** `staging` at `025072999bc84e23d5fa2509485ab709e45fae9b`  
**Scope:** the 34 pre-existing open PRs (PR #289 is the new consolidation-registry PR and is not counted in that original 34) and all 29 workflow YAML files present on staging.

This is an item-level disposition proposal grounded in the GitHub PR changed-file lists and current staging workflow directory. A disposition is not permission to merge, close, or delete. Cross-domain PRs remain split/absorbed only after dependency and test replay; migration history is immutable.

## 1. The 34 existing open PRs

| PR | Changed-file signal / subject | Canonical owner | Candidate disposition | Safety / dependency note |
|---:|---|---|---|---|
| #288 | Procurement settlement proof Edge Function, validation and adapter | Procurement & Supplier | Absorb into procurement domain PR | Keep proof-byte validation, tenant checks and retry-safe tests; depends on supplier settlement model. |
| #287 | Owner-authorized inventory catalog mapping and dlice-orders integration | Inventory & Warehouse | Retain as inventory domain implementation | Shared dlice-orders edits must be replayed against current staging before integration. |
| #286 | Owner catalog/menu-recipe adapter and contracts | Menu & Recipe | Retain as menu/recipe domain implementation | Preserve Owner-only catalog/BOM authorization; do not expose recipe details to branch/cashier. |
| #285 | Default table/sequence ACL migration and pgTAP | Admin & Access Control | Absorb into security/ACL owner PR | Must prove effective grants and negative access tests; no public/default privilege widening. |
| #284 | Order cancellation, staff decisions, refund lifecycle, Edge Function | Order Management | Retain as order lifecycle implementation | Shared dlice-orders conflicts; replay tenant/refund-scope contracts. |
| #280 | Reseller H-2 fulfillment date validation | Order Management | Absorb into reseller order aggregate PR | Business decision on H-2 boundary remains unresolved; do not silently choose a cutoff interpretation. |
| #279 | Six Finance/AP migrations, invoice intake, three-way AP, settlement, owner mapping | Procurement & Supplier (with Finance & Accounting dependency) | Retain as procurement/AP implementation; Finance owns ledger/journal integration | Six migration versions already exist in staging history; do not reapply. Reconcile source/history/checksum and duplicate lineage first. |
| #278 | Controlled migration port workflow, historical cash and procurement source files | Quality / Compliance / Security (migration governance) | Retain only as migration reconciliation prerequisite; supersede duplicate source migrations | Contains older timestamped variants of migrations also present in #279. Do not merge/apply both versions without an explicit provenance crosswalk. |
| #246 | Staging branch with all 29 workflows, broad docs and app files | Quality / Compliance / Security (release coordination) | Retain as staging lineage / coordination PR; do not absorb wholesale | Umbrella branch contains multiple domains and all workflow files. Not a canonical business-domain implementation PR. |
| #238 | Protected staging HR onboarding E2E workflow | HR & Workforce | Absorb into HR acceptance workflow owner | Preserve protected environment, explicit mutation confirmation and evidence artifact. |
| #225 | Supplier procurement, PO approval, invoice intake, receiving and migrations | Procurement & Supplier | Retain as procurement workflow implementation; compare against #279 | Duplicate/overlapping procurement migration sources require exact version/content comparison before any close/merge. |
| #223 | Midtrans status audit Edge Function and contract | Integrations & Automation | Absorb into POS payment/integration owner | Read-only audit source must remain separate from authoritative payment settlement. |
| #222 | Tenant B profile activation pgTAP | SaaS Tenant Management | Absorb into tenant-isolation/security acceptance owner | Tenant B must not be assumed to be Reseller; keep negative cross-tenant tests. |
| #221 | Feature matrix and PRD evidence ledger | Quality / Compliance / Security | Absorb into canonical evidence register | Documentation/test governance only; no runtime completion claim. |
| #217 | Historical cash SQL guard and broad workflow/docs snapshot | Finance & Accounting (historical cash) | Retain only the unique SQL guard/test; split or supersede broad workflow snapshot | Large overlapping file set with #246/#164; preserve required check names and workflow contracts. |
| #216 | Finance Controller approval gate for historical cash | Finance & Accounting | Retain as historical-cash control implementation or absorb into Finance owner PR | Approval segregation and period-open/materiality controls are mandatory. |
| #215 | Guarded seven-sale historical cash backfill and adjustment workflows | Finance & Accounting | Retain as Finance controlled backfill implementation | Must remain manually gated, evidence-backed and idempotent; no backfill until Finance Controller authorization. |
| #181 | HQ bank transfer/QRIS, Midtrans, POS payment and multiple migration sources | POS & Checkout (Finance/Integrations dependencies) | Split/absorb POS tender work into POS owner; migration archive remains provenance evidence | Do not reapply recovered five migration sources; distinguish historical source archive from live migrations. |
| #177 | Feature acceptance evidence matrix | Quality / Compliance / Security | Absorb into canonical evidence register | Evidence scoring must not turn missing runtime proof into PASS. |
| #167 | Manually gated Executive approval E6 workflows and runtime test | Executive Command Center | Absorb into Executive acceptance workflow owner | Preserve explicit staging mutation gate and authenticated actor evidence. |
| #164 | 39 multi-domain workflow foundations, many adapters, migrations and docs | Multiple canonical domains; coordination owner Quality/Security | Decompose by canonical owner; do not merge as one omnibus PR | Source reservoir across Executive, POS, Order, Kitchen, Menu, Inventory and CRM. Retain only after each domain receives an isolated diff and exact dependency map. |
| #163 | Executive command center persistence, sales monitor and approval contracts | Executive Command Center | Retain as Executive implementation, compare dependency with #162/#164 | Verify unique migration and runtime persistence against exact staging. |
| #162 | Broad Executive/POS/Order/Kitchen/Menu/Inventory foundations and tests | Multiple canonical domains | Decompose/absorb into respective domain owners | Overlaps heavily with #164. Do not retain as a second umbrella implementation PR. |
| #161 | POS split tender UI and payment contract | POS & Checkout | Absorb into POS domain owner | Verify server-side tender allocation and offline replay idempotency; UI alone is insufficient. |
| #160 | NOT VERIFIED feature remediation backlog and staging probes | Quality / Compliance / Security | Keep as central tracking issue; move durable evidence to canonical ledger | Tracking artifact, not an implementation domain PR. Continue issue updates. |
| #150 | Food safety, recall, supplier CAPA workflows | Quality / Compliance / Security | Retain as Quality implementation | Ensure supplier CAPA handoff references Procurement without duplicating supplier master ownership. |
| #146 | Xendit payroll payout adapter, reconciliation and Finance clearing drafts | HR & Workforce (Finance/Integrations dependencies) | Split HR payroll workflow from generic provider integration; retain only approved provider scope | Do not enable payout provider without business approval, credentials, webhook and settlement E2E. |
| #127 | Atomic customer payment proof upload and order expiry lifecycle | Order Management (POS/payment dependency) | Absorb into Buyer order/payment lifecycle owner | Preserve private storage, ownership, atomic upload and retry safety. |
| #123 | Public online checkout idempotency | Order Management | Absorb into Standard Buyer order lifecycle owner | Must be tested with repeated client retries and DB uniqueness/side-effect reconciliation. |
| #117 | OIDC session broker and broad staging workflow/docs snapshot | SaaS Tenant Management / Admin & Access Control | Retain only the OIDC broker and tenant session tests; split workflow/docs overlap | Keep passwordless machine identity, short-lived scoped claims and fail-closed tenant isolation. |
| #111 | Staging OIDC tenant session broker and audit migration | SaaS Tenant Management | Compare/absorb into #117 OIDC owner | Migration/source overlap must be resolved by exact content and history, not timestamp guess. |
| #107 | Runtime Supabase configuration and CORS smoke workflows | Integrations & Automation | Absorb runtime-config adapter into integration owner; security tests into Security | Never ship service-role material to browser; origin validation remains fail-closed. |
| #104 | Production CORS release contract | Quality / Compliance / Security | Retain as security contract owner | Production remains audit-only; CORS release gate is not opened by a staging-only pass. |
| #71 | Staging tenant fixture isolation, tenant JWT probes and bootstrap | SaaS Tenant Management | Absorb fixture and negative tests into tenant-isolation owner | Preserve isolated fixtures and OIDC identity; never rely on shared passwords or infer tenant business channel. |

### PR inventory reconciliation

- Original set: 34 open PRs, numbers listed above.
- New PR #289 is a separate governance registry PR and is not part of the original 34.
- The GitHub open-PR listing currently returns 35 entries including #289.
- Candidate dispositions above are based on changed paths and titles; final merge/close actions require review of full diffs, branch ancestry, migration checksums and test results.
- PRs with non-`staging` bases (#246, #238, #217, #177, #167, #163, #162, #161, #150, #146, #117, #104) require explicit ancestry/dependency reconciliation before integration.
- PR #164 and #162 are multi-domain source reservoirs. They must be decomposed, not treated as canonical domain PRs.
- #278/#279/#225 contain overlapping Procurement/Finance migration lineages; do not merge both lineages blindly.

## 2. The 29 current staging Actions workflows

| Workflow | Canonical owner | Candidate consolidation target | Required contract to preserve |
|---|---|---|---|
| `150-branch-concurrency.yml` | Quality / Compliance / Security | Shared CI/concurrency policy | Branch concurrency groups and cancellation semantics. |
| `branch-operations-disposable-replay.yml` | Branch Operations | Branch Operations reusable contract | Disposable DB replay and branch-operation assertions. |
| `crm-disposable-db.yml` | CRM & Loyalty | CRM domain test workflow | Disposable DB setup and CRM isolation tests. |
| `disposable-backup-restore-drill.yml` | Quality / Compliance / Security | Shared resilience/backup job | Backup integrity, restore verification and artifact retention. |
| `disposable-migration-replay.yml` | Quality / Compliance / Security | Shared migration validation job | Clean replay, exact source set and migration ordering. |
| `feature-acceptance-midtrans.yml` | POS & Checkout | POS payment acceptance workflow | Provider test mode, webhook idempotency, no production settlement. |
| `internal-table-deny-policy-contract.yml` | Admin & Access Control | Shared security contract job | Deny-by-default ACL and direct-client denial tests. |
| `procurement-receiving-contract.yml` | Procurement & Supplier | Procurement domain contract workflow | PO/receiving state and tenant boundary tests. |
| `procurement-requisition-contract.yml` | Procurement & Supplier | Procurement domain contract workflow | Requisition approval and PO conversion invariants. |
| `quality-checks.yml` | Quality / Compliance / Security | One central CI workflow | Preserve all job names/check contexts, path filters, permissions and test commands. |
| `reseller-e6-staging.yml` | Order Management (Finance acceptance dependency) | Reseller vertical E6 reusable workflow | Explicit mutation confirmation, protected staging environment, isolated identities, payment approval and Finance evidence artifact. |
| `staging-cashier-access-acceptance.yml` | POS & Checkout (Admin ACL dependency) | POS vertical acceptance workflow | Authenticated cashier identity and denied unauthorized actions. |
| `staging-cashier-pos-e6.yml` | POS & Checkout | POS vertical E6 workflow | Explicit mutation gate, cashier auth, tender/receipt, KDS/stock and shift reconciliation. |
| `staging-hr-onboarding-e2e.yml` | HR & Workforce | HR vertical E6 workflow | Owner/employee identities, explicit mutation confirmation, employee/membership/permission reconciliation. |
| `staging-kds-pos-stock-positive-e2e.yml` | Kitchen & Production (Inventory dependency) | Kitchen/production E2E workflow | Production batch, finished-goods ledger and positive stock reconciliation. |
| `staging-kitchen-kds-contract.yml` | Kitchen & Production | Kitchen domain contract workflow | KDS tenant scope, ticket idempotency and offline behavior. |
| `staging-migration-history-repair.yml` | Quality / Compliance / Security | Migration provenance repair job | Read-only history/source verification; never edit migration history manually. |
| `staging-mutation-policy-audit.yml` | Quality / Compliance / Security | Security mutation audit job | Prove allowed/denied mutation policies and preserve audit evidence. |
| `staging-owner-auth-repair.yml` | Admin & Access Control | Protected identity bootstrap workflow | Owner allowlist, protected environment, no SQL Auth metadata edits. |
| `staging-p0-public.yml` | SaaS Tenant Management (Security dependency) | Public routing smoke job | Exact preview origin, anonymous RLS and CORS negative tests; does not release public routing. |
| `staging-p0-smoke.yml` | Quality / Compliance / Security | Shared read-only smoke job | No privileged mutation; exact staging/preview origin and evidence. |
| `staging-pos-migration-version-reconciliation.yml` | POS & Checkout (Quality migration gate) | POS migration acceptance job | Source/history version reconciliation and no duplicate apply. |
| `staging-procurement-positive-e2e.yml` | Procurement & Supplier | Procurement vertical E2E workflow | Protected staging, explicit mutation authorization, PO/receiving/AP evidence. |
| `staging-provision-it-identity.yml` | SaaS Tenant Management / Admin & Access Control | Protected identity provisioning workflow | Scoped machine identity, no chat secrets, auditable provisioning. |
| `staging-reseller-sales-order-e2e.yml` | Order Management | Reseller order vertical E2E workflow | Explicit mutation confirmation, fixture readiness, authenticated reseller membership and cutoff. |
| `staging-rest-deny-runtime.yml` | Admin & Access Control | Shared security runtime job | Anonymous/direct REST denial and tenant scope tests. |
| `staging-runtime-cors-probes.yml` | Integrations & Automation (Security dependency) | Shared runtime security probes | Origin allowlist and fail-closed CORS behavior. |
| `staging-tenant-isolation-acceptance.yml` | SaaS Tenant Management | Tenant isolation acceptance workflow | P01–P09, positive and negative cross-tenant/branch tests; no skipped/blocked test counted PASS. |
| `stock-transfer-tenant-boundary.yml` | Inventory & Warehouse | Inventory domain contract workflow | Transfer state machine and same-tenant branch boundary. |

### Workflow consolidation design

The 29 YAML files should not be mechanically collapsed into one monolithic workflow. The target is a smaller set of canonical entry-point workflows plus reusable jobs, while preserving distinct domain acceptance contracts. In particular:
- Keep Buyer, Reseller, Owner/Workforce and cashier E6 journeys separate as protected vertical acceptance entry points.
- Keep migration replay/history verification read-only and separate from any explicitly approved migration apply.
- Preserve workflow_dispatch confirmation inputs and protected environments for every QA mutation.
- Preserve workflow permissions, OIDC subject restrictions, secrets/environment names, concurrency groups, artifact names/retention and required-check contexts.
- A workflow can be retired only after its replacement runs successfully against the exact staging HEAD and all prior consumers/check requirements are updated.

## 3. Consolidation execution order

1. **Provenance and dependency freeze:** reconcile PR base/head ancestry, all changed files and migration versions. Resolve #278/#279/#225 overlap before any migration integration.
2. **Domain owner PRs:** establish one implementation owner for each affected domain. Split #164/#162 and cross-domain PRs into isolated commits/branches with explicit dependency links.
3. **Workflow refactor:** extract reusable jobs first; keep old workflow entry points until replacement parity is proven.
4. **Three vertical E6 journeys:** Standard Buyer Order-to-Cash, Reseller Order-to-Settlement, Owner/Workforce onboarding-to-permissions.
5. **Staging reconciliation:** exact tested HEAD, authenticated browser evidence, transaction snapshots, ledger balances, audit events and negative tenant tests.
6. **Disposition closeout:** only then close duplicates/superseded PRs and retire redundant workflow entry points.

## 4. Non-negotiable release constraints

- No production mutation.
- No service-role key in browser or user-visible logs.
- No SQL Auth metadata edits and no weakening RLS/ACL.
- No manual edit to `schema_migrations`.
- No auto-merge or force-push.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until all required evidence passes.
- Do not classify a journey E6 from PR merge, contract tests, migration replay or Vercel READY alone.



## Delta reconciliation — 2026-12-14 (37 source PRs + canonical coordinator #289)

Current open PR inventory is 38, including the coordinator #289 itself. The 37 source PRs are the other 37 open PRs. This is a refreshed inventory count, not a statement that consolidation is complete.

### Newly added source PRs requiring disposition

| PR | Changed-file signal | Canonical owner(s) | Required disposition | Preservation / blocker |
|---:|---|---|---|---|
| #290 | 767 files, including 30 workflow YAMLs, broad application/docs/tests and reusable contract workflows; base `main`, non-mergeable | Quality / Compliance / Security coordinates; reusable job changes must be absorbed only by the owning domain PRs | BLOCKED — decompose by domain; do not merge as an umbrella or replace the staging workflows wholesale | Preserve triggers, permissions, protected Environments, secret requirements, concurrency, required-check contexts, artifacts and manual mutation gates. No workflow deletion until exact-staging-head replacement checks pass. |
| #291 | 14 paths: canonical tenant display migration, role naming crosswalk, reseller E6 staging scripts/contracts, fixture, and edits to migration/CRM/reseller workflows | Admin & Access Control (tenant naming/role crosswalk); Order Management (reseller order E2E); Quality / Compliance / Security (fixture + disposable replay workflow contracts) | BLOCKED — split unique paths into their canonical owners after exact-head replay and per-file equivalence checks | Its migration `20261212192430` is already applied in staging history; never reapply it. Reseller E2E requires approved Owner/Reseller identities and branch assignment. Fixture must remain disposable-only. |
| #292 | 16 paths: five Procurement/AP migration source restorations, one Admin/POS ACL migration source restoration, canonical tenant migration source, security pgTAP, default ACL pgTAP, two disposable replay workflows and fixture/provenance docs | Procurement & Supplier (five AP sources); Admin & Access Control (ACL source); Quality / Compliance / Security (security tests, migration provenance and replay workflow) | BLOCKED pending exact-head replay PASS; then split source restorations into owner PRs and retain only Quality-owned test/workflow fixes in the Quality owner | The seven restored source files match the applied migration versions byte-identically where checked. The final canonical tenant migration source is also supplied by #291; resolve exact byte equivalence and keep one canonical owner copy. Never change applied SQL bodies or `schema_migrations`. |

### Current exact-head PR #292 replay evidence

Candidate head `b06bfebdd1737c76efa2071f66a7b30c924f3757`:
- Quality checks: PASS.
- KDS contracts: PASS.
- Feature/Midtrans contracts: PASS.
- Disposable migration replay: RUNNING at inventory refresh.
- CRM disposable replay: RUNNING at inventory refresh.
- Previous attempt failed because the fixture was injected after `supabase start`; the CLI applies migrations during startup. Both workflows have now been corrected to inject the fixture migration `20261212192429_canonical_tenant_replay_fixture.sql` before the first stack startup. Exact-head rerun is required before any PASS claim.

### 37-source-PR consolidation gate

The 18 canonical owners in `docs/architecture/canonical-18-domain-workflow-ownership.md` remain the only target PR owners. Existing source PRs remain open until all unique changed paths, SQL migration versions, RPC/Edge behavior, workflow security contracts, tests and dependency edges are either:
1. present in the receiving owner PR and exact-head checks pass;
2. proven semantically equivalent in the receiving owner implementation; or
3. explicitly retained as the one canonical PR for that domain.

No source PR is closed merely because its title appears in the table or a receiving PR is mergeable. The target is at most 18 active canonical implementation PRs after integration, not 18 plus permanent coordination/test PRs.


### Port verification for PR #292 source recovery — 14 December 2026

The following source ownership ports are now present. Blob SHA equality is used for exact file-copy proof; it does not claim that all historical applied SQL bodies are checksummed by Supabase migration history.

| Recovered artifact from #292 | Canonical owner | Port evidence | Current owner status |
|---|---|---|---|
| Five Procurement/AP migration sources | Procurement & Supplier (#279) | All five blobs exactly match #292: `904c3cf7`, `8c7faea8`, `b37e49f3`, `3a266a61`, `b2849742` | #279 exact-head 10/10 observed workflows PASS; no merge until base/dependency reconciliation. |
| Server-only ACL/POS tenant resolver migration | Admin & Access Control (#285) | Blob `6248b674` present in the #285 branch and #289/#292 candidate | #285 branch carries the source and updated ACL regression test; latest disposable migration replay PASS; remaining CRM/independent review still required. |
| Canonical tenant display migration | Admin & Access Control / SaaS Tenant Management (#291) | Blob `f40dbbe4` present in #291 and #292; also included in #289 replay candidate | #291 exact-head workflows are rerunning after fixture-order and security test ports; no staging apply. |
| Two applied security-hardening migration sources | Quality / Compliance / Security (#289), with Admin/Inventory test consumers | Blobs `457d1709` and `323b25fc` present in #289, #285 and #291 branches | These sources are historical restorations only; not new migration versions and not to be applied again to staging. |
| Security pgTAP tests, default function ACL test, replay contract, fixture, recovery note and replay workflow fixes | Quality / Compliance / Security (#289) | Test/fixture/doc paths are present in #289; workflows now inject the fixture before first Supabase startup; resolver ACL assertion updated to require empty search_path | #289 exact-head quality/replay reruns are in progress. Previous replay exposed an outdated resolver test expecting the old search_path; the test is corrected to match the hardened migration. |

PR #292 exact-head `b06bfebdd1737c76efa2071f66a7b30c924f3757` completed all five observed workflows PASS (migration replay, CRM replay, quality, KDS, Feature/Midtrans). It remains a Draft bridge until the receiving domain branches complete their own exact-head checks and review. No source PR is closed, no shared staging migration was applied, and no production change was made.


### Procurement source consolidation: PR #225 → #279 — 14 December 2026

PR #225 is not a second canonical Procurement owner. File-level comparison shows the #279 branch already carries the PO approval adapter/workflow and PO approval test byte-identically to staging. The PO approval migration from #225 is byte-identical to the applied canonical source `20261206063012_procurement_po_approval.sql`; it is not a missing source.

The three older #225 AP migration bodies are superseded by the newer applied migration sources already in #279:
- invoice intake: old `20261205165400` vs canonical applied `20261212063325` (same core RPC/object; newer source additionally verifies uploaded object MIME and size metadata);
- three-way AP: old `20261205173000` vs canonical applied `20261212063328` (same core tables/RPCs; newer source adds cumulative invoiced/received quantity locking, independent actor/SoD checks, and idempotent finalized-posting behavior);
- supplier payment: old `20261205174500` vs canonical applied `20261212063330` (same core payment/settlement objects; newer source adds separation-of-duties checks against payment executor, AP preparer/poster and invoice approver, plus tenant/branch Finance assignment authorization).

Therefore do **not** add the old #225 migration files as new migration versions or reapply them. Keep the newer applied source files in #279 as canonical. #279 also carries newer AP tests and the dedicated `procurement-invoice-byte-verify` Edge Function/proof-validation path. The old #225 supplier-invoice contract/runtime probe reads the obsolete migration filenames and expects the older `erp-procurement-create-invoice` action inside `dlice-orders`; it is stale against the dedicated current adapter and must be rewritten before reuse. No unique business rule from #225 is discarded: the common PO/AP behavior remains in staging/#279, while newer security and reconciliation controls supersede the older implementation.

Disposition: **#225 = ABSORB/SUPERSEDE into Procurement #279**, pending a fresh exact-head owner acceptance and independent review. Keep #225 open until the #279 current-head checks pass and the remaining unique runtime proof is either rewritten against `procurement-invoice-byte-verify` or explicitly documented as superseded. No source PR is closed in this update.


---

## Superseding refresh — 2026-12-14 (current open PR inventory and PR #292 port)

This addendum supersedes the 2026-12-12 inventory counts above. It is a disposition refresh, not permission to merge or close any source PR.

### Current inventory

- GitHub currently reports **38 open PRs** in this repository.
- Canonical target remains **18 active domain-owner PRs maximum**.
- The original 34 source PRs remain open. Four newer PRs are now included in the 38: #289, #290, #291 and #292.
- #289 is the Quality / Compliance / Security coordinator and domain-owner candidate; it must not be counted as a nineteenth permanent coordination stream.
- #292 is a temporary migration-provenance/security replay bridge. It must be absorbed into the receiving owners and then closed only after exact path/commit coverage and review.
- #290 is a reusable-workflow refactor targeting `main`, currently non-mergeable; it is not a staging domain-owner PR. Port only reviewed reusable workflow changes into the Quality owner after caller-contract equivalence is proven.
- #291 is the Admin & Access Control / SaaS Tenant Management candidate for canonical tenant display and role naming. Keep its unique role naming, tenant identity and reseller fixture contracts.

### PR #292 exact-head replay evidence

Exact candidate HEAD: `b06bfebdd1737c76efa2071f66a7b30c924f3757`.

- Disposable Supabase migration replay: PASS.
- CRM disposable replay: PASS.
- Quality/security/repository contract checks: PASS.
- Midtrans provider contracts, Feature Evidence Acceptance and KDS/POS stock/offline contracts: PASS.
- Replay log confirms all 145 repository migration sources were applied in the disposable database, followed by the disposable-only `20261212192429_canonical_tenant_replay_fixture.sql` and unchanged `20261212192430_canonical_tenant_display_names.sql`.
- pgTAP execution returned `All tests successful` / `Result: PASS`; CRM workflow also completed its CRM, HR and eight-domain pgTAP workflow contract step successfully.
- The fixture is ephemeral CI input only. It is not a repository migration source, is not applied to shared Staging or Production, and does not increase the 145-source provenance count.

### File-level absorption of PR #292

The 15 changed paths in PR #292 have been traced to the receiving owners:

- Five Procurement/AP migration sources are byte-identical (Git blob SHA verified) in PR #279 and PR #289.
- The ACL/POS tenant resolver migration is byte-identical in PR #285, PR #289 and PR #292.
- The canonical tenant display migration is byte-identical in PR #291, PR #289 and PR #292.
- The two security migration test files, default function ACL pgTAP test, replay fixture and migration recovery note are byte-identical in PR #289 and PR #292.
- The corrected disposable replay workflows and recovery contract were ported from PR #292 into the Quality owner branch PR #289. Port commits: `8a0e629504594c80c9678e1418780c5241e1355b`, `4700c2042681f1cfbcab1a1b5688a17f32fb5054`, `4f8e6ad70a6a1f2593fdeb1b705a290a25f940e6`.
- Therefore PR #292 has a path-level receiving-owner route for all 15 changed paths. It remains open/Draft until the receiving Quality branch passes its own exact-head checks and independent review confirms no unique commit or semantic behavior was lost.

### Newly added PR dispositions

| PR | Canonical owner | Current disposition | Required condition |
|---:|---|---|---|
| #292 | Quality / Compliance / Security; Procurement, Admin and Tenant owners for recovered migration paths | ABSORB into #289 / #279 / #285 / #291 | All 15 paths mapped; require PR #289 exact-head checks and independent review before closing. |
| #291 | Admin & Access Control (SaaS Tenant Management dependency) | KEEP candidate | Preserve canonical tenant labels, role naming, reseller fixture discovery and identity contracts; rebase/dependency review required. |
| #290 | Quality / Compliance / Security (shared CI infrastructure) | BLOCKED for staging integration | Targets main and is non-mergeable; port only the reviewed reusable workflow delta after exact caller/required-check parity. |
| #289 | Quality / Compliance / Security | KEEP canonical owner and coordinator | Continue absorbing shared security/release evidence; do not become a permanent nineteenth coordination PR. |

### Canonical 18-owner target

The active implementation ownership remains exactly these domains; cross-domain E2E journeys are acceptance tracks, not additional owners:

1. Executive Command Center
2. POS & Checkout
3. Order Management
4. Kitchen & Production
5. Menu & Recipe
6. Inventory & Warehouse
7. Procurement & Supplier
8. Branch Operations
9. Delivery & Fulfillment
10. CRM & Loyalty
11. Finance & Accounting
12. HR & Workforce
13. Franchise & Expansion
14. BI & Analytics
15. Admin & Access Control
16. SaaS Tenant Management
17. Integrations & Automation
18. Quality / Compliance / Security

### Remaining consolidation and release blockers

- The 38 open PRs have not yet been physically reduced to 18. Existing source PRs remain open until exact changed-path, commit ancestry, migration and test coverage is proven in each receiving owner.
- Current PR #289 has received the three PR #292 workflow/contract port commits. Its new exact head must complete all required checks; previous PR #292 PASS results do not transfer automatically to PR #289.
- Staging migration history/source parity is 145 applied versions / 145 candidate source versions, including seven recovered sources. This is filename/version crosswalk plus byte identity for the seven restored files; it is not a full checksum proof of every historical executed SQL body.
- Owner-approved customer price policies and active published tenant catalog mappings are still absent. Do not seed business prices or publish products without Owner approval.
- Standard Buyer, Reseller and Owner/Workforce authenticated browser E2E and transaction-to-Finance reconciliation remain NOT E6.
- P01–P09 runtime acceptance and E6 remain outstanding. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- No source PR is closed, no protected staging E2E is dispatched, no live business data is mutated, and no production mutation is performed by this refresh.


### Fresh read-only Staging business-data snapshot — 2026-12-14

Project: `higoadrzxnhzbbwhdbmh`. SQL was read-only; no rows were created or modified.

| Evidence | Current count | Interpretation |
|---|---:|---|
| Owner customer price policies | 0 | No approved price policy exists to resolve Standard or Reseller prices. |
| Tenant catalog mappings | 1 | One mapping row exists, but no active/published mapping. |
| Active/published catalog mappings | 0 | Landing Page cannot be accepted against an Owner-published tenant catalog. |
| Standard orders | 7 | All 7 currently have no branch assignment or remain unassigned for fulfillment. |
| Standard order items | 21 | All 21 historical items lack policy ID/version/price snapshot evidence. Do not backfill historical prices without approved business decision. |
| Order-linked payment records | 6 | None of the 6 has a linked payment settlement item. |
| All payment settlement items | 66 | Aggregate includes unrelated POS settlements; it is not evidence that online orders settled. |
| Finance journal entries | 166 | Source types are only `pos_manual_settlement` and `pos_sale_payment`; no order-linked payment/settlement journal source is present. |
| Reseller sales orders | 0 | No Reseller E2E transaction exists. |
| HR employee records | 0 | No Owner/Workforce onboarding transaction exists. |

A follow-up join confirmed 6 order-linked payment records and **0** order-linked payment records with a settlement item. The 166 Finance journals do not establish Standard Buyer Order-to-Cash reconciliation.

The previous 145-source disposable replay PASS is a migration/CI result only. It does not change this business-data snapshot or satisfy E6.


### 18-owner implementation coverage — current PR candidates

| # | Canonical owner | Current receiving PR candidate | Coverage status | Next integration action |
|---:|---|---|---|---|
| 1 | Executive Command Center | #167 | Candidate only | Absorb #163 and Executive subset of #162; verify exact-head runtime E6. |
| 2 | POS & Checkout | #181 | Candidate only | Absorb #161 split tender and #223 Midtrans audit; reconcile tender/receipt/Finance. |
| 3 | Order Management | #284 | Candidate only | Absorb #280 H-2, #123 checkout idempotency and #127 proof upload; rebase stale base and run Buyer/Reseller E2E. |
| 4 | Kitchen & Production | Not yet dedicated | GAP | Extract only Kitchen/KDS/production paths from #164; preserve Raw Material → WIP → Finished Goods and production-only raw-material consumption. |
| 5 | Menu & Recipe | #286 | Candidate only | Preserve Owner-only catalog and confidential BOM; add Owner publish/price evidence. |
| 6 | Inventory & Warehouse | #287 | Candidate only | Preserve tenant/branch mapping and separate stock ledgers; run receiving/transfer/finished-goods reconciliation. |
| 7 | Procurement & Supplier | #279 | Candidate only | Absorb #225 unique supplier paths; keep #288 blocked until proof-byte verifier migration/RPC and E2E are reviewed. |
| 8 | Branch Operations | Not yet dedicated | GAP | Extract branch checklist, capacity, assignment and shift execution from #164. |
| 9 | Delivery & Fulfillment | Not yet dedicated | GAP | Extract provider, dispatch, proof and atomic fulfillment paths from #164; prove private storage and order/receipt reconciliation. |
| 10 | CRM & Loyalty | Not yet dedicated | GAP | Extract CRM/LTV/referral/segmentation paths from reusable/umbrella sources; keep CRM disposable replay contracts under Quality CI. |
| 11 | Finance & Accounting | #216 | Candidate only | Absorb Finance-only #217/#223/#225 changes; keep #215 backfill gated by Finance Controller approval and OPEN period. |
| 12 | HR & Workforce | #238 | Candidate only | Port protected workflow from main to staging owner; absorb HR subset of #164; #146 remains blocked pending payroll provider approval. |
| 13 | Franchise & Expansion | Not yet dedicated | GAP | Extract franchise qualification, contract, royalty and opening-gate paths from #164. |
| 14 | BI & Analytics | Not yet dedicated | GAP | Extract BI ingestion, lineage, freshness, reporting and forecast paths; prove reconciled source evidence. |
| 15 | Admin & Access Control | #285 | Candidate only | Keep ACL/default privilege hardening and audited role/permission controls; #291 naming changes require explicit owner split. |
| 16 | SaaS Tenant Management | #291 | Candidate only | Preserve tenant lifecycle, identity vs channel separation, role naming and isolation tests; OIDC/fixture sources from #117/#111/#71 require ancestry review. |
| 17 | Integrations & Automation | #107 | Candidate only | Absorb reviewed runtime config and CORS/provider adapters; keep production source audit-only and secrets server-side. |
| 18 | Quality / Compliance / Security | #289 | Candidate only | Own P01–P09/E6 evidence, pgTAP, migration provenance, workflow contracts and release gates; absorb #292 and reviewed CI infrastructure changes from #290. |

**Coverage count:** 12 of 18 owners have a plausible receiving PR candidate; 6 owners (Kitchen, Branch Operations, Delivery, CRM, Franchise and BI) still need dedicated domain-owner PRs created from isolated source-path manifests. This is not a statement that the 12 candidate PRs are merge-ready. Several are stale-base, Draft or non-mergeable, and all require exact-head checks plus path/commit dependency proof.

Do not create empty PRs for the six missing domains. First isolate their unique changed paths, migration versions, runtime dependencies and tests from #164/#162/#290, then create one staging-based owner PR per domain.
