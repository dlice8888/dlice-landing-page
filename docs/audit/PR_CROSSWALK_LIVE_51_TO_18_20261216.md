# Live 51-PR → 18-domain crosswalk and ownership ledger — 16 Dec 2026

Repository: `dlice8888/dlice-landing-page`  
Staging HEAD at refresh: `937cb23d8f0d65a7439d4f390198b2c806a054e2`  
Project: Supabase Staging `higoadrzxnhzbbwhdbmh`.

## Executive reconciliation

- Original inventory: **51 PRs**, each mapped below to one primary business domain or explicitly classified as umbrella/governance work.
- Current state of those 51: **33 OPEN; 7 CLOSED-MERGED (six into intermediate domain branches, one directly into Staging); 11 CLOSED-UNMERGED (superseded, not counted as merged).**
- All 51 PRs now have a fully paginated changed-file manifest in [PR_FILE_MANIFEST_51_20261216.json.md](PR_FILE_MANIFEST_51_20261216.json.md). Each record includes every changed path and separately enumerates migration, workflow and test paths. This supersedes the stale per-PR counts in the historical crosswalk.
- The exact changed-file API currently reports **864 paths for #246, 767 for #290 and 657 for #217**; these are broad branch-history deltas, not unique implementation counts. Do not merge those envelopes wholesale.
- Current Staging has **34 workflow YAML files**, **157 migration source files**, and Supabase history has **157 applied versions**. Source/history parity is 157/157; no missing source, unapplied source or duplicate version prefix.
- GitHub currently has **34 open PRs** in the repository, exactly the 34 listed below. No current PR assignees are populated in the returned GitHub snapshots; issue ownership is therefore routed to trackers, not fabricated named assignees.
- Target of at most 18 domain PRs / business workflows is **not achieved**. The 18-domain owner map below distinguishes merged baseline, open candidate, residual delta and domains with no owner.

## Canonical 18-domain ownership

| Domain | Canonical owner PR | State | Required port / disposition |
|---|---|---|---|
| Executive Command Center | #163 | OPEN | Absorb #162, #167; split Executive-only from #164 |
| POS & Checkout | #181 | OPEN | Absorb #161 and POS-specific #164; keep Finance handoff explicit |
| Order Management | #284 | OPEN | Absorb #280, #127, #123; isolate order migrations |
| Kitchen & Production | #317 | MERGED | Merged to Staging; E6 production/FG persistence still unproven |
| Menu & Recipe | #286 | MERGED | Merged to Staging; keep BOM Owner-only |
| Inventory & Warehouse | #314; residual #287 | MERGED + OPEN RESIDUAL | Core merged; port/verify #287 owner-authorized tenant catalog mapping |
| Procurement & Supplier | #318 | MERGED | Merged base; #279/#225/#288 unique AP/PO/proof-byte deltas still require diff reconciliation |
| Branch Operations | NONE | GAP | Extract from #246/#164; create domain-owned PR after file review |
| Delivery & Fulfillment | NONE | GAP | Extract delivery proof/storage and fulfillment paths from umbrella PRs |
| CRM & Loyalty | NONE | GAP | Extract CRM runtime and disposable replay from umbrella branch |
| Finance & Accounting | #215 | OPEN | Absorb #216; compare #217/#278/#279 migration semantics and approval gates |
| HR & Workforce | #146 | OPEN | Absorb #238; Xendit remains disabled pending approval and E2E |
| Franchise & Expansion | NONE | GAP | Extract from branch promotion/umbrella diffs |
| BI & Analytics | NONE | GAP | Extract from branch promotion/umbrella diffs |
| Admin & Access Control | #285 | OPEN | Absorb #297 ACL tests; keep #306 security probes with tenant acceptance |
| SaaS Tenant Management | #111 | OPEN | Absorb #71/#117/#222 and tenant portion of #306 |
| Integrations & Automation | #320 (merged); #107 residual | MERGED + OPEN RESIDUAL | #223 read-only Midtrans status audit ported to #320; #107 runtime-config integration remains to reconcile |
| Quality / Compliance / Security | #319 | MERGED | Merged governance owner; #104/#150/#160/#177/#221 evidence and security deltas remain to port |

## Complete original 51-PR status, file and dependency crosswalk

Counts are **files / migration paths / workflow YAML paths / test paths** from the live fully paginated changed-file API. The complete literal path list for each PR is in the linked file manifest. Dependency/disposition and issue routing retain the original crosswalk evidence; stale counts are not reused.

| PR | Primary domain | Live GitHub disposition | Files / migrations / workflows / tests | Dependency / port instruction | Tracker | Exact paths |
|---:|---|---|---:|---|---|---|
| #309 | Procurement & Supplier | CLOSED — superseded, NOT merged | 15 / 3 / 2 / 8 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-309) |
| #246 | Quality / release coordination (non-domain promotion) | OPEN — Staging→main promotion envelope | 864 / 157 / 34 / 265 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-246) |
| #308 | Inventory & Warehouse / Procurement dependency | CLOSED — superseded, NOT merged | 23 / 12 / 1 / 9 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-308) |
| #307 | Procurement & Supplier | CLOSED — superseded, NOT merged | 42 / 17 / 2 / 16 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-307) |
| #304 | Procurement & Supplier | CLOSED — superseded, NOT merged | 14 / 7 / 1 / 5 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-304) |
| #306 | SaaS Tenant Management / Security acceptance | OPEN — tenant acceptance | 4 / 0 / 1 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-306) |
| #296 | Menu & Recipe | CLOSED — merged into Menu branch #286 | 28 / 14 / 2 / 8 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-296) |
| #305 | Kitchen & Production | CLOSED — superseded, NOT merged | 28 / 12 / 1 / 11 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-305) |
| #298 | Inventory & Warehouse | CLOSED — superseded, NOT merged | 32 / 12 / 1 / 13 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-298) |
| #295 | Kitchen & Production | CLOSED — merged into Kitchen branch #305 | 19 / 12 / 0 / 6 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-295) |
| #303 | Inventory & Warehouse (Kitchen integration) | CLOSED — superseded, NOT merged | 22 / 12 / 1 / 7 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-303) |
| #302 | Inventory & Warehouse | CLOSED — merged into Inventory branch #298 | 19 / 12 / 1 / 4 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-302) |
| #301 | Inventory & Warehouse | CLOSED — merged into Inventory branch #298 | 19 / 12 / 1 / 4 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-301) |
| #300 | Inventory & Warehouse | CLOSED — merged into Inventory branch #298 | 17 / 12 / 0 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-300) |
| #299 | Inventory & Warehouse | CLOSED — merged into Inventory branch #298 | 17 / 12 / 1 / 2 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-299) |
| #297 | Admin & Access Control | CLOSED — superseded; ACL/provenance ported via #311–#312 | 4 / 0 / 0 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-297) |
| #284 | Order Management | OPEN — Order canonical candidate | 43 / 12 / 3 / 20 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-284) |
| #287 | Inventory & Warehouse | OPEN — Inventory catalog residual | 6 / 0 / 0 / 4 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-287) |
| #289 | Quality / Compliance / Security | CLOSED — superseded by merged #319 | 48 / 7 / 13 / 11 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-289) |
| #216 | Finance & Accounting | OPEN — Finance Controller gate | 9 / 1 / 2 / 5 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-216) |
| #285 | Admin & Access Control | OPEN — Admin & Access Control candidate | 24 / 5 / 3 / 10 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-285) |
| #286 | Menu & Recipe | MERGED TO STAGING — Menu & Recipe | 27 / 12 / 1 / 10 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-286) |
| #221 | Quality / Compliance / Security | OPEN — audit evidence | 4 / 0 / 0 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-221) |
| #288 | Procurement & Supplier | OPEN — Procurement settlement proof | 10 / 0 / 1 / 2 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-288) |
| #279 | Procurement & Supplier (Finance AP dependency) | OPEN — Procurement/AP | 26 / 6 / 3 / 8 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-279) |
| #290 | Quality / CI infrastructure (not 767 unique domain changes) | CLOSED — superseded; 5 unique workflow files ported via #319 | 767 / 136 / 30 / 230 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-290) |
| #160 | Quality / Compliance / Security | OPEN — NOT VERIFIED remediation register | 5 / 0 / 0 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-160) |
| #164 | Multi-domain source parent; no single domain owner | OPEN — multi-domain parent; do not merge wholesale | 210 / 41 / 4 / 81 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-164) |
| #162 | Executive Command Center (shared POS dependency) | OPEN — Executive/POS child | 68 / 0 / 1 / 22 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-162) |
| #278 | Quality / migration provenance (Finance + Procurement source recovery) | OPEN — migration/cash provenance helper | 9 / 6 / 1 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-278) |
| #217 | Finance & Accounting (historical cash) | OPEN — main-based historical cash delta | 657 / 120 / 29 / 196 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-217) |
| #238 | HR & Workforce | OPEN — HR E2E workflow | 1 / 0 / 1 / 0 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-238) |
| #146 | HR & Workforce (Payroll provider integration) | OPEN — HR/Payroll provider adapter | 22 / 0 / 2 / 12 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-146) |
| #280 | Order Management | OPEN — Order H-2 validation | 2 / 0 / 0 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-280) |
| #127 | Order Management (Standard buyer payment proof) | OPEN — buyer payment-proof lifecycle | 13 / 3 / 2 / 4 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-127) |
| #123 | Order Management (Standard buyer checkout) | OPEN — public checkout idempotency | 8 / 1 / 2 / 2 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-123) |
| #215 | Finance & Accounting | OPEN — Finance canonical candidate | 25 / 7 / 3 / 10 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-215) |
| #163 | Executive Command Center | OPEN — Executive canonical candidate | 15 / 1 / 1 / 6 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-163) |
| #181 | POS & Checkout | OPEN — POS canonical candidate | 68 / 34 / 2 / 12 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-181) |
| #161 | POS & Checkout | OPEN — POS split-tender child | 6 / 0 / 1 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-161) |
| #117 | SaaS Tenant Management (OIDC session broker) | OPEN — stale main-based OIDC branch | 180 / 53 / 15 / 36 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-117) |
| #225 | Procurement & Supplier | OPEN — Procurement PO/AP | 31 / 4 / 3 / 15 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-225) |
| #222 | SaaS Tenant Management | OPEN — Tenant B activation test | 1 / 0 / 0 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-222) |
| #223 | Integrations & Automation (Midtrans status audit) | OPEN — Midtrans read-only audit | 3 / 0 / 1 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-223) |
| #177 | Quality / Compliance / Security | OPEN — six-gate evidence contract | 1 / 0 / 0 / 0 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-177) |
| #167 | Executive Command Center (E6 acceptance) | OPEN — Executive E6 harness | 5 / 0 / 2 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-167) |
| #150 | Quality / Compliance / Security | OPEN — Quality/food safety/CAPA | 17 / 0 / 1 / 5 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-150) |
| #111 | SaaS Tenant Management | OPEN — SaaS Tenant canonical candidate | 11 / 1 / 2 / 3 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-111) |
| #71 | SaaS Tenant Management | OPEN — tenant fixture source | 8 / 1 / 2 / 2 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-71) |
| #107 | Integrations & Automation | OPEN — Integrations runtime config | 6 / 0 / 2 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-107) |
| #104 | Quality / Compliance / Security | OPEN — production CORS security contract | 4 / 0 / 1 / 1 | See manifest | See #34/#170 | [file manifest](PR_FILE_MANIFEST_51_20261216.json.md#pr-104) |

## Current 34 open PRs

- [#246](https://github.com/dlice8888/dlice-landing-page/pull/246)
- [#321](https://github.com/dlice8888/dlice-landing-page/pull/321)
- [#306](https://github.com/dlice8888/dlice-landing-page/pull/306)
- [#284](https://github.com/dlice8888/dlice-landing-page/pull/284)
- [#287](https://github.com/dlice8888/dlice-landing-page/pull/287)
- [#216](https://github.com/dlice8888/dlice-landing-page/pull/216)
- [#285](https://github.com/dlice8888/dlice-landing-page/pull/285)
- [#221](https://github.com/dlice8888/dlice-landing-page/pull/221)
- [#288](https://github.com/dlice8888/dlice-landing-page/pull/288)
- [#279](https://github.com/dlice8888/dlice-landing-page/pull/279)
- [#160](https://github.com/dlice8888/dlice-landing-page/pull/160)
- [#164](https://github.com/dlice8888/dlice-landing-page/pull/164)
- [#162](https://github.com/dlice8888/dlice-landing-page/pull/162)
- [#278](https://github.com/dlice8888/dlice-landing-page/pull/278)
- [#217](https://github.com/dlice8888/dlice-landing-page/pull/217)
- [#238](https://github.com/dlice8888/dlice-landing-page/pull/238)
- [#146](https://github.com/dlice8888/dlice-landing-page/pull/146)
- [#280](https://github.com/dlice8888/dlice-landing-page/pull/280)
- [#127](https://github.com/dlice8888/dlice-landing-page/pull/127)
- [#123](https://github.com/dlice8888/dlice-landing-page/pull/123)
- [#215](https://github.com/dlice8888/dlice-landing-page/pull/215)
- [#163](https://github.com/dlice8888/dlice-landing-page/pull/163)
- [#181](https://github.com/dlice8888/dlice-landing-page/pull/181)
- [#161](https://github.com/dlice8888/dlice-landing-page/pull/161)
- [#117](https://github.com/dlice8888/dlice-landing-page/pull/117)
- [#225](https://github.com/dlice8888/dlice-landing-page/pull/225)
- [#222](https://github.com/dlice8888/dlice-landing-page/pull/222)
- [#177](https://github.com/dlice8888/dlice-landing-page/pull/177)
- [#167](https://github.com/dlice8888/dlice-landing-page/pull/167)
- [#150](https://github.com/dlice8888/dlice-landing-page/pull/150)
- [#111](https://github.com/dlice8888/dlice-landing-page/pull/111)
- [#71](https://github.com/dlice8888/dlice-landing-page/pull/71)
- [#107](https://github.com/dlice8888/dlice-landing-page/pull/107)
- [#104](https://github.com/dlice8888/dlice-landing-page/pull/104)

## Issue ownership and escalation

| Tracker | Scope / responsibility | GitHub assignee |
|---|---|---|
| [#34](https://github.com/dlice8888/dlice-landing-page/issues/34) | Master PRD, 18-domain owner map, open-PR inventory, domain completion scorecard | Unassigned — no verified named owner in GitHub |
| [#170](https://github.com/dlice8888/dlice-landing-page/issues/170) | Migration source/history parity, duplicate semantic migrations, CI replay, staging reconciliation | Unassigned — no verified named owner in GitHub |
| [#45](https://github.com/dlice8888/dlice-landing-page/issues/45) | Authenticated positive E2E, Standard/Reseller/Owner journeys, E6 persistence and transaction reconciliation | Unassigned — no verified named owner in GitHub |

Each PR's tracker routing is shown in its row. Do not invent 18 duplicate issues or assign an individual without an explicitly confirmed GitHub identity.

## Migration deduplication rules and evidence

1. Version-prefix uniqueness and applied-history parity are necessary but not sufficient: semantic duplicates can have different timestamps.
2. For every migration candidate, compare full SQL content/blob SHA and semantic effects (DDL, policies, RPC signatures, grants, triggers, backfills) before selecting a canonical source.
3. Keep one canonical executable migration per semantic change. Port unique SQL once; remove duplicate copies from candidate branches only after the unique code/tests are present in the canonical owner branch.
4. Never edit `schema_migrations` manually, never reapply already-applied migrations, and never use timestamp renaming to disguise duplicate SQL.
5. The current 157/157 source/history check is a Staging provenance result, not proof that all open-PR migration deltas are merged.

## Workflow consolidation rules

Current Staging workflow inventory: 34 YAML files. The target is 18 canonical business-domain workflow owners plus preserved shared test/release orchestration only where explicitly justified. Consolidation must preserve triggers, branch/path filters, permissions, environments, secrets, concurrency groups, reusable workflow inputs, stable required-check names and manual mutation gates. No workflow may be deleted until its unique jobs/assertions are invoked by a canonical workflow and the exact-head replacement has passed. A workflow with no run, skipped jobs, failed jobs or an earlier-head PASS is not a PASS.

## Release gates

- `TENANT_ISOLATION_RELEASED=false`
- `PUBLIC_TENANT_ROUTING_RELEASED=false`
- Production remains audit-only.
- No E6 DONE status without authenticated browser E2E and persisted DB reconciliation.
- No test transaction is fabricated to improve progress. Use measured fixtures and reconcile source, payment, receipt, fulfillment, production, Finished Goods and Finance ledgers.


## Live refresh addendum — 16 Dec 2026

This addendum supersedes the earlier "Current 33 open PRs" snapshot. GitHub was re-queried; 34 PRs are currently open. The original 51-PR file-level manifest remains intact and is the source for exact changed paths, migrations, workflow YAML and test paths. This addendum records the current branch/SHA inventory and post-inventory PR #321.

### Current open PRs — exact branch and SHA snapshot

| PR | Domain / disposition | Base | Head branch | Head SHA | Base SHA |
|---:|---|---|---|---|---|
| #321 | SaaS Tenant Management — OIDC broker, new post-inventory PR | staging | forward/saas-tenant-management-oidc-20261216 | dfb9d0b684bb52a19b9c568b4ea492f110028cb6 | 41dc101d5217ba6f4c758f031bbd214ac9cc390c |
| #306 | SaaS Tenant / Security acceptance | staging | test/staging-role-authorization-probes-20261215 | 5c3d70976fa59b5eb29f667d3c05490134d78720 | 68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b |
| #288 | Procurement — settlement proof bytes | forward/staging-6abb78ef-finance-procurement-pos-20261211 | forward/procurement-settlement-proof-bytes-20261212 | ed2dd99010346373666a3f99ff56af86524a871b | 3ebd2c1afadb255a02f813b611a8defbc08d80b4 |
| #287 | Inventory — Owner-authorized tenant catalog mapping | staging | forward/inventory-owner-tenant-catalog-mapping-20261212 | bc8d3c84314c74078ca344d1fb4709e82636a0b7 | 025072999bc84e23d5fa2509485ab709e45fae9b |
| #285 | Admin & Access Control — default ACL hardening | staging | forward/admin-default-acl-hardening-20261212 | c2c7afa950cb00d6685669417864b15358ccb218 | 025072999bc84e23d5fa2509485ab709e45fae9b |
| #284 | Order Management — queue, capacity, routing, concurrency, refunds | staging | forward/order-cancellation-refund-lifecycle-20261212 | 4231cd8c7f89c4d4c7b48a7446e5371cd033c104 | 68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b |
| #280 | Order Management — reseller H-2 validation | staging | fix/reseller-fulfillment-date-regex-20261211 | ddc3280d3912af926e90e62b4fb023d682ab48ce | 6abb78ef2a6dc88a01280eabead9db81ad66bc66 |
| #279 | Procurement & Supplier — invoice/AP/settlement | staging | forward/staging-6abb78ef-finance-procurement-pos-20261211 | 3ebd2c1afadb255a02f813b611a8defbc08d80b4 | 6abb78ef2a6dc88a01280eabead9db81ad66 |
| #278 | Migration & Reconciliation — unapplied Cash/procurement source port | staging | reconcile/staging-baseline-6abb78ef-20261211 | 23b28236ed42be331c134c5c763e8ff54b13ed36 | 6abb78ef2a6dc88a01280eabead9db81ad66 |
| #246 | Staging→main promotion envelope, not a domain PR | main | staging | 41dc101d5217ba6f4c758f031bbd214ac9cc390c | c45e9959f82c4fd5bf150b519c44773824cd692d |
| #238 | HR & Workforce — protected HR E2E workflow on main | main | fix/expose-staging-hr-e2e-workflow-main-20261206 | 9c2017b0332c23467b5d79408eba6f36e90e7076 | c45e9959f82c4fd5bf150b519c44773824cd692d |
| #225 | Procurement & Supplier — integrated procure-to-pay | staging | feat/procurement-supplier-invoice-intake-20261205 | 6909a4284549701bccd3f01aa3da64914443f5df | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #222 | SaaS Tenant Management — Tenant B activation pgTAP | staging | test/tenant-b-profile-activation-pgtap-20261205 | e4f7eaa7e76d56c2caea79f84195b401283e4913 | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #221 | Quality / Compliance / Security — audit evidence | staging | audit/20261205-total-fnb-os-evidence | 0f09bf8b437f9fdb9217d538cb5c563fe71ca784 | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #217 | Finance & Accounting — historical cash guard, main-based | main | fix/historical-cash-materiality-sql-guard-20261205 | 004f644027f99a17f38a744a4db3e3d613dcb980 | 1aea499be2ea827b69f1afb555d26d20a1c8c854 |
| #216 | Finance & Accounting — Finance Controller approval gate | staging | fix/pos-historical-cash-finance-approval-gate-20261205 | 56893043df4fdf5dcaa625de56bd387c957c0324 | 8fa41da0bd2fde282ea20aba725184345752e47d |
| #215 | Finance & Accounting — guarded historical Cash workflow | staging | fix/staging-historical-cash-backfill-workflow-20261204 | dbabbfbb8d126d074737e61923cc5807eadcece5 | 8fa41da0bd2fde282ea20aba725184345752e47d |
| #181 | POS & Checkout — HQ bank transfer/QRIS manual payment | staging | feat/hq-manual-payment-pos-20261130 | 29807a503aa8606e81342de96a16b6a0ff2097a8 | df0aa3a9e6131f1599f00c60b21de6596c37ebc4 |
| #177 | Quality / Compliance / Security — six-gate evidence, main-based | main | feat/feature-evidence-six-gate-contract-20261129 | c2dd036883963b8320e6745eeaab422ee27af246 | 22686ddee612789fbef9ef4c996695ef273b56bd |
| #167 | Executive Command Center — E6 approval harness, main-based | main | chore/staging-executive-approval-e6-harness | d4fb2381644b53cabc59b86f9a5dee0d3e42f1e1 | a0e6ba78b18a6d81cde539aa8d3ff2d4abf9bd55 |
| #164 | Multi-domain source parent; split unique changes, never merge wholesale | staging | feat/executive-pos-order-workflows-20261128 | 80080ea7c21dca746915d4d2d3a6dfe08b44fffb | 692e209ccdf8e0853f17e53769e32cb33c5035a4 |
| #163 | Executive Command Center — approval child of #164 | feat/executive-pos-order-workflows-20261128 | feat/executive-pos-approval-workflows-20261128 | 3d471ea92a715387bb1590eab3e63f11e427e654 | e80cc2569b331d1bb0538b0a3ad99d10ee4ec415 |
| #162 | Executive Command Center — POS foundation child | feat/executive-pos-order-workflows-20261128 | feat/executive-pos-workflows-20261128 | 7413af0a9aa5dfce22103e4e209fffe61a2f8543 | b691d4acc583a7ad15db84310b8b893170e53f1b |
| #161 | POS & Checkout — split tender/offline child | feat/pos-split-tender-ui-20261128 | 83d4e1afb7672e77b6d59377749e4ec9df8ae217 | 88c4c027ae03b30c6897eeee39761657465af081 |
| #160 | Quality / Compliance / Security — NOT VERIFIED register | staging | work/not-verified-65-remediation-20261128 | 444ebedf3572c583f41b869a6ac19c8c6939b882 | 692e209ccdf8e0853f17e53769e32cb33c5035a4 |
| #150 | Quality / Compliance / Security — food safety/CAPA | feat/eight-domain-transactional-workflows-20261125 | feat/quality-food-safety-supplier-capa-20261126 | 1814db492b21fc9c8eee06d258fedbc4d9a0f8d4 | e0f31cb5350a7f6777028a64b24414e820925b72 |
| #146 | HR & Workforce — payroll provider adapter | feat/eight-domain-transactional-workflows-20261125 | feat/xendit-payroll-payout-adapter-20261125 | f0a9678a01cb619e8e996b8810ba15c60c45b8ab | e0f31cb5350a7f6777028a64b24414e820925b72 |
| #127 | Order Management — Standard buyer payment-proof lifecycle | staging | feat/atomic-payment-proof-upload-20261121 | e52ea75a218eedecc513ec52311adaee25f241ba | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #123 | Order Management — Standard buyer checkout idempotency | staging | feat/online-order-idempotency-20261121 | 9024f2ce6067fe4252f5110942017e27ac1ed7b5 | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #117 | SaaS Tenant Management — stale main-based OIDC broker | main | rebase/oidc-session-broker-on-staging-20261120 | 46a00cb6ce09c0440db2c82a5cec75ef7bda5423 | 2964ae7e1585988eae233ec0ee303430b718311b |
| #111 | SaaS Tenant Management — OIDC broker predecessor | staging | feat/staging-oidc-tenant-session-broker-20261120 | 016715bfa00d6c400d8320cbd0d2001ff3335ee8 | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #107 | Integrations & Automation — runtime config residual | staging | feat/staging-runtime-config-smoke-20261118 | db6c5fe2ab7d4539b9e119b172e2f309aec4303e | 39a9c96156b5c0af8b70e689da10cdd9b3b10122 |
| #104 | Quality / Compliance / Security — production CORS contract, main-based | main | security/production-cors-contract-main-20261120 | a510f349b29c257942cb0c5ce418c14c64ebbb88 | 2bb254bfb06baa8a3847b9112552f9413420b9f0 |
| #71 | SaaS Tenant Management — tenant fixture source | staging | fix/staging-tenant-fixtures-20261103 | d8bc78dcb4ff1c86ca3207cf608d57785a00b765 | 010fd39b37717d0c29a4f123e94a22ff02eae036 |

### PR #321 exact changed paths (19 total)

1. .github/workflows/crm-disposable-db.yml
2. .github/workflows/quality-checks.yml
3. .github/workflows/staging-tenant-isolation-acceptance.yml
4. docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md
5. supabase/config.toml
6. supabase/functions/staging-tenant-session/claims.ts
7. supabase/functions/staging-tenant-session/claims_test.ts
8. supabase/functions/staging-tenant-session/index.ts
9. supabase/migrations/20261216005000_staging_machine_session_issuance_audit.sql
10. supabase/tests/branch_manager_provisioning_contract.test.sql
11. tests/contracts/migration-source-recovery-contract.test.mjs
12. tests/contracts/no-legacy-staging-fixture-automation.test.mjs
13. tests/contracts/staging-oidc-tenant-session-broker.test.mjs
14. tests/contracts/staging-passwordless-e2e-contract.test.mjs
15. tests/contracts/staging-secret-workflow-contract.test.mjs
16. tests/contracts/staging-tenant-gate-deploy-acceptance-contract.test.mjs
17. tests/contracts/tenant-runtime-probe-contract.test.mjs
18. tests/runtime/dlice-tenant-jwt-isolation.mjs
19. tests/runtime/tenant-fixture-discovery.mjs

### Disposition and dependency decisions

- #314/#317/#318/#319/#320 are merged to Staging; #311/#312/#313 restore/normalize migration source provenance.
- #321 is the current SaaS Tenant candidate; it may absorb only proven unique OIDC broker changes from #111/#117 and tenant fixture/acceptance deltas from #71/#222/#306. It is not merge-ready: independent review absent, P01-P09 not run against shared Staging, guarded provisioning job skipped in PR context.
- #246 is a Staging→main promotion envelope, not a domain PR; do not merge it to reduce PR count.
- #163/#162/#161 are stacked under #164; #288 depends on #279; #280 is an Order child; #278 is a source-port helper; #217 is main-based. Rebase and port unique deltas before any merge/close.
- #215/#216/#217 historical cash work requires Finance Controller approval and evidence; do not execute historical backfill by inference.
- #285 includes Admin ACL plus reseller fixtures and multiple migrations; split by semantic owner.
- #284 includes Order code, Procurement migrations and shared security changes; split each migration by domain before porting.
- #279/#225 overlap Procurement/AP migrations; compare full SQL bodies and semantic effects, then retain one canonical invoice→three-way match→settlement→AP chain. Port proof verification bytes from #288 separately.
- #287 must be compared against merged #314 before any inventory catalog changes are ported.
- #107 is Integration runtime config; #238 is HR workflow exposure.
- Franchise & Expansion, BI & Analytics, Branch Operations, Delivery & Fulfillment and CRM & Loyalty still need explicit canonical owner PRs or unique-delta extraction from umbrella work.

Do not close any PR solely to reach 18. The target is 18 canonical business-domain owners; all unique files, migrations, workflows, tests and dependencies must be ported and exact-head retested first.


## Documentation-only HEAD advancement

The Staging code/runtime base at the start of this refresh was 41dc101d5217ba6f4c758f031bbd214ac9cc390c. Subsequent commits in this refresh changed audit documentation only; re-query the staging branch ref for the current documentation tip. These commits do not alter SQL migration sources or business data. Supabase migration history remains 157 applied versions; source/history parity was rechecked at 157/157.


## Current verification addendum — 16 Dec 2026 (22:00 WIB refresh)

### Live inventory and ownership
- Re-ran the paginated GitHub PR inventory: **34 open PRs / 34 unique PR numbers**. The 34-row current branch/base/head snapshot above is the authoritative current inventory; the path-level file manifest for the 33 pre-existing PRs remains in `PR_FILE_MANIFEST_51_20261216.json.md`, and PR #321's 19 exact changed paths are listed above.
- All 34 PRs are authored by `dlice8888`; none of the 34 has a GitHub assignee. No separate domain owner issue exists for each PR. The three tracker issues #34 (master 18-domain PRD/owner map), #170 (migration provenance/reconciliation) and #45 (authenticated E6) remain the canonical routing points and are unassigned. Do not imply an individual owner has accepted responsibility.
- Current 34-to-18 disposition remains: one canonical owner per business domain; #246 is promotion envelope, #164 is multi-domain parent, #278 is migration-port helper, and #306/#221/#177/#160/#104/#150 are cross-cutting QA/security/audit contributions to be absorbed into the relevant canonical owner, not extra domains.
- No PR was merged or closed in this refresh. No PR should be closed until its unique files, migration effects, workflow triggers, tests and issue references are proven ported into the receiving domain owner.

### Exact-head CI / review evidence refreshed
| PR | Current candidate / evidence | Review / disposition |
|---:|---|---|
| #321 | Head `dfb9d0b684bb52a19b9c568b4ea492f110028cb6`; 7 Actions workflows completed SUCCESS: disposable migration replay, QA Finance Controller provisioning workflow, mutation-policy audit, Feature/Midtrans, Kitchen KDS, Free quality, CRM disposable replay. The QA Finance provisioning workflow's guarded provisioning job is skipped/manual-only in PR context; do not count identity creation as tested. | 0 submitted reviews; P01–P09 shared-Staging dispatch not run; migration not applied; not merge-ready. |
| #285 | Head `c2c7afa950cb00d6685669417864b15358ccb218`; 3 push checks SUCCESS: Free quality, CRM disposable replay, disposable migration replay. | 0 submitted reviews; PR is Draft and GitHub currently reports non-mergeable. The replay proves disposable source behavior only, not Staging apply or E6. |
| Other open PRs | Per-PR workflow evidence remains as recorded in the full inventory table. A missing run, earlier-head run, skipped job or blocked job is not PASS. | Re-query exact current head before any merge; no inherited PASS across changed SHAs. |

### Live Staging security and migration snapshot
- Staging database reports **157 applied migrations**. Prior full source/history reconciliation is **157/157**; no source-only or DB-only versions were recorded in that reconciliation.
- `procurement_purchase_order_approval_policies`, `procurement_purchase_order_transitions`, and `products` are RLS-enabled with **zero policies**. Live ACL inspection also shows `anon` and `authenticated` have no SELECT/INSERT/UPDATE/DELETE privileges on these tables; service_role and postgres retain table privileges. Keep them server-only; do not add broad client policies.
- `public.pos_resolve_tenant_account_type(uuid)` is SECURITY DEFINER, fixed empty search_path, checks `auth.uid()` and active tenant membership or the trusted `app_metadata.platform_owner` claim, and returns only active tenant account_type. Current EXECUTE privileges include `authenticated`, but not `anon` or `service_role`. This is an explicit linter warning and needs a caller/dependency review before changing ACL; do not revoke blindly.
- Supabase security warnings currently include leaked-password protection disabled and authenticated execution of the scoped SECURITY DEFINER resolver. The no-policy tables remain informational findings, not evidence of direct client access because the client table grants are absent.
- Release gates remain `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`; Production remains audit-only.

### Operational consequence
The source crosswalk is complete as an inventory of the current 34 open PRs against the 18-domain ownership model, with exact file manifests, migration paths, workflow paths, base/head dependencies and issue routing in the linked sections above. **Implementation consolidation is not complete**: 34 open PRs remain; several domains still lack a dedicated owner PR; shared-Staging P01–P09 and authenticated browser E6 are outstanding. Do not report “all PRs merged” or “all data reconciled” until the domain ports are merged in dependency order, all source/history parity checks pass, and authenticated transaction-to-ledger reconciliation is evidenced.


### Measured Staging transaction and operational baseline — read-only query

| Evidence object | Rows | Amount / status |
|---|---:|---:|
| POS sales | 130 | Paid 107 / Rp5,761,100; pending 23 / Rp1,380,000 |
| POS tenders | 100 | 100 distinct sales / Rp5,760,400 |
| Immutable POS receipts | 100 | — |
| POS sale fulfillments | 123 | — |
| POS fulfillment events | 246 | — |
| Payment settlements | 66 | All status `matched`; gross Rp3,960,000; fee Rp0; net Rp3,960,000; received Rp3,960,000 |
| Finance journal entries | 166 | All posted; Rp9,720,400 total |
| Finance POS payment postings | 100 | Rp5,760,400 |
| Finance manual settlement postings | 66 | Rp3,960,000 |
| Purchase orders / receipts | 0 / 0 | No procure-to-pay transaction evidence |
| Supplier invoices / AP postings | 0 / 0 | No supplier invoice/AP posting evidence |
| Production batches / consumptions | 0 / 0 | No production execution evidence |
| Finished Goods movements | 0 | No FG movement evidence |
| Inventory stock ledger | 0 | No stock ledger posting evidence |
| HR employee records | 0 | No HR onboarding evidence |

### Reconciliation exceptions (not backfilled)
- **7 paid POS sales have no tender**, aggregate Rp700. These remain unresolved source-data exceptions; no tender/receipt/Finance row is fabricated.
- **30 POS sales have no immutable receipt row.**
- **7 POS sales have no fulfillment row.**
- Tender and settlement journal arithmetic currently reconciles at aggregate level: Rp5,760,400 POS payment postings + Rp3,960,000 matched settlement postings = Rp9,720,400 posted Finance journal amount. This does **not** resolve the 7 paid-without-tender exceptions or establish per-sale Order-to-Cash E6.
- The aggregate sales total paid amount (Rp5,761,100) exceeds tender total (Rp5,760,400) by Rp700, matching the seven paid-without-tender records. Preserve the difference as an explicit exception until source evidence and authorized Finance approval exist.
- No Procurement, Production, Finished Goods, Inventory or HR transactions exist in the measured Staging dataset; do not claim those domains have passed E6 from schema/CI evidence alone.

All figures above are read-only measurements from the Staging project at this refresh. No business rows were inserted, updated, deleted, backfilled or reclassified.


### Explicit 34-open-PR → 18-domain routing matrix

This matrix maps every currently open PR number exactly once to its primary domain/disposition. Cross-domain files remain in the path-level manifest and must be split by semantic ownership before merge. “No active open PR” means the current 34-PR inventory contains no dedicated open owner; it does not mean the domain is not represented in the Staging source tree.

| Canonical domain | Open PRs routed here | Canonical consolidation target / decision |
|---|---|---|
| 1. Executive Command Center | #167, #163, #162, #164 | #163 candidate owner; #162 and #163 are children of #164. Port only Executive-specific unique files from #164; #167 is the main-based E6 harness. |
| 2. POS & Checkout | #181, #161, #164 | #181 candidate owner; absorb POS-only split-tender/offline work from #161 and POS slice from #164. Keep Finance settlement handoff explicit. |
| 3. Order Management | #284, #280, #127, #123, #164 | #284 candidate owner; #280 is a narrow H-2 validation fix; #127 Standard payment-proof lifecycle; #123 checkout idempotency. Port unique Order code/tests from #164. |
| 4. Kitchen & Production | #164, #150 | No dedicated active Kitchen owner in this 34-PR set. Extract Kitchen/Production changes from #164; #150 remains Quality/CAPA, not a Kitchen owner. |
| 5. Menu & Recipe | #164 | No dedicated active Menu owner in this 34-PR set. Extract Menu/BOM changes from #164; preserve Owner/R&D-only recipe ACL. |
| 6. Inventory & Warehouse | #287, #164 | #287 is the active Owner-authorized catalog-mapping slice; compare against already merged Inventory foundation before absorbing. Extract any remaining Inventory-specific #164 changes. |
| 7. Procurement & Supplier | #288, #279, #278, #225, #284 | #279 is the active invoice/AP/settlement candidate; compare against #225's integrated procure-to-pay chain. #288 is a dependent proof-byte follow-up; #278 is migration source-port support. Remove Procurement migrations embedded in #284 from the Order owner. |
| 8. Branch Operations | #164 | No dedicated active Branch Operations owner; extract Branch Ops-specific UI, persistence, migrations and contracts from the multi-domain source and Staging baseline. |
| 9. Delivery & Fulfillment | #164, #284 | No dedicated active Delivery owner; extract Delivery-specific workflow, provider/webhook, proof-storage and reconciliation code. #284 retains only Order-owned branch routing/checkout behavior. |
| 10. CRM & Loyalty | #164, #321 | No dedicated active CRM owner; extract CRM domain files from the source parent. #321's CRM disposable workflow is shared CI, not CRM product ownership. |
| 11. Finance & Accounting | #215, #216, #217, #279, #181 | #215 candidate owner; #216 Finance Controller approval gate; #217 main-based materiality guard. #279 owns AP chain; #181 owns POS tender integration. Historical cash remains approval/evidence gated. |
| 12. HR & Workforce | #146, #238 | #146 is payroll-provider adapter candidate; #238 exposes the manual HR E2E workflow on main. Merge only after provider approval and HR onboarding E6; no employee rows currently exist. |
| 13. Franchise & Expansion | #164 | No dedicated active Franchise owner; extract the Franchise schema/workflows from the multi-domain parent and verify their current Staging source. |
| 14. BI & Analytics | #164 | No dedicated active BI owner; extract BI ingestion/lineage/freshness/forecast/report workflows from the multi-domain parent and verify source/runtime evidence. |
| 15. Admin & Access Control | #285 | #285 is the active candidate for default ACL hardening and role-based identity/E6 source. It remains Draft/non-mergeable; do not add broad RLS policies to server-only tables. |
| 16. SaaS Tenant Management | #321, #306, #222, #117, #111, #71 | #321 is the current OIDC candidate. #306 expands role probes; #222 is stale RPC-specific pgTAP; #111 predecessor, #117 stale main-based rebase, #71 fixture/tenant bootstrap source. Port only verified unique deltas. |
| 17. Integrations & Automation | #107, #181, #146 | #107 owns runtime-config/CORS-adjacent client config; payment/payroll provider adapters remain owned by POS/Finance/HR domains respectively. |
| 18. Quality / Compliance / Security | #221, #177, #160, #104, #150, #246 | #221 audit evidence candidate; #177 six-gate contract; #160 backlog; #104 production CORS; #150 food safety/CAPA; #246 remains Staging→main promotion envelope, never a domain PR. |

**Uniqueness check:** 34 distinct open PRs routed; 34 unique PR numbers; no open PR omitted. Cross-domain PRs are assigned one primary owner above, while their secondary file/migration slices must be extracted to the owning domain before merge. The target is at most 18 canonical domain PRs after this porting work; this routing matrix is not a claim that the consolidation is already complete.


### Canonical 18-domain GitHub issue ownership register — 16 Dec 2026

Created one canonical implementation/acceptance issue per domain so PRs, file manifests, migrations, CI workflows and E6 evidence have a single destination. **All 18 issues are currently unassigned**; issue creation establishes traceable ownership slots but does not nominate a human owner or imply work completion.

| Domain | Canonical issue | Source PRs routed |
|---|---:|---|
| 01 Executive Command Center | [#322](https://github.com/dlice8888/dlice-landing-page/issues/322) | #167, #163, #162, #164 |
| 02 POS & Checkout | [#323](https://github.com/dlice8888/dlice-landing-page/issues/323) | #181, #161, #164 |
| 03 Order Management | [#324](https://github.com/dlice8888/dlice-landing-page/issues/324) | #284, #280, #127, #123, #164 |
| 04 Kitchen & Production | [#325](https://github.com/dlice8888/dlice-landing-page/issues/325) | #164 |
| 05 Menu & Recipe | [#326](https://github.com/dlice8888/dlice-landing-page/issues/326) | #164 |
| 06 Inventory & Warehouse | [#327](https://github.com/dlice8888/dlice-landing-page/issues/327) | #287, #164 |
| 07 Procurement & Supplier | [#328](https://github.com/dlice8888/dlice-landing-page/issues/328) | #288, #279, #278, #225, #284 |
| 08 Branch Operations | [#329](https://github.com/dlice8888/dlice-landing-page/issues/329) | #164 |
| 09 Delivery & Fulfillment | [#330](https://github.com/dlice8888/dlice-landing-page/issues/330) | #164, #284 |
| 10 CRM & Loyalty | [#331](https://github.com/dlice8888/dlice-landing-page/issues/331) | #164, #321 |
| 11 Finance & Accounting | [#332](https://github.com/dlice8888/dlice-landing-page/issues/332) | #215, #216, #217, #279, #181 |
| 12 HR & Workforce | [#333](https://github.com/dlice8888/dlice-landing-page/issues/333) | #146, #238 |
| 13 Franchise & Expansion | [#334](https://github.com/dlice8888/dlice-landing-page/issues/334) | #164 |
| 14 BI & Analytics | [#335](https://github.com/dlice8888/dlice-landing-page/issues/335) | #164 |
| 15 Admin & Access Control | [#336](https://github.com/dlice8888/dlice-landing-page/issues/336) | #285 |
| 16 SaaS Tenant Management | [#337](https://github.com/dlice8888/dlice-landing-page/issues/337) | #321, #306, #222, #117, #111, #71 |
| 17 Integrations & Automation | [#338](https://github.com/dlice8888/dlice-landing-page/issues/338) | #107, #181, #146 |
| 18 Quality / Compliance / Security | [#339](https://github.com/dlice8888/dlice-landing-page/issues/339) | #221, #177, #160, #104, #150, #246 |

Each issue includes its source PR set, dependency notes, exact-file/migration/workflow evidence requirements, release acceptance requirements and the master crosswalk links. Cross-domain files and migration paths must be assigned to exactly one receiving domain before source PR closure. #34 remains the master domain tracker, #170 the Staging/migration acceptance tracker and #45 the QA identity/E2E preflight tracker.

**Issue owner status:** 18/18 canonical issue slots created; 0/18 assigned. Human owner assignment remains an explicit governance dependency, not an inferred assignment to the repository author.


### Post-register Staging revalidation — 16 Dec 2026

A fresh read-only SQL snapshot after creating the 18 domain issues reconfirmed:
- Applied migrations: **157**.
- POS sales: 130; paid 107 / Rp5,761,100.
- POS tenders: 100 / Rp5,760,400; receipts: 100.
- Fulfillments: 123; fulfillment events: 246.
- Matched settlements: 66 / Rp3,960,000 net.
- Posted Finance journals: 166 / Rp9,720,400.
- Paid sales without tender: 7 / Rp700; sales without receipt: 30; sales without fulfillment: 7.
- Procurement purchase orders, supplier invoices and AP postings: 0.
- Production batches and consumptions: 0.
- Finished Goods movements and Inventory stock ledger: 0.
- HR employee records: 0.

This reconfirms aggregate totals, not transaction-level E6. No rows were inserted, updated, deleted or backfilled. No SQL migration was applied. The 18 canonical issues #322–#339 were created and all remain unassigned pending human owner nomination.


### PR-to-issue backlink completion

Added a canonical-domain routing comment to **all 34 open PRs**. Each comment links its primary owner issue (#322–#339), notes secondary domain extraction where applicable, links this crosswalk and explicitly states that the issue remains unassigned and the comment is not merge approval. This makes the ownership path bidirectional: each domain issue lists its source PRs, and each source PR points back to its canonical domain issue.


### Merge-safety recheck: live branch divergence and exact-head CI

Compared the current candidate branches against current `staging` at head `8599347a07e26d14b9cdbf522591c85ed1107e1b`. These branches are diverged, not fast-forward candidates:

| PR | Head branch / exact head SHA | Ahead / behind Staging | Exact-head workflows | Review / merge state |
|---:|---|---:|---|---|
| #321 | `forward/saas-tenant-management-oidc-20261216` / `dfb9d0b684bb52a19b9c568b4ea492f110028cb6` | 31 / 16 | 7 completed SUCCESS (runs 49688339401, 49688339451, 49688339416, 49688339477, 49688339478, 49688339457, 49688339449) | 0 reviews. GitHub reports mergeable, but branch is 16 commits behind current Staging; guarded QA Finance provisioning does not create the identity in PR context; shared Staging P01–P09 not run. |
| #285 | `forward/admin-default-acl-hardening-20261212` / `c2c7afa950cb00d6685669417864b15358ccb218` | 49 / 210 | 3 completed SUCCESS (runs 49334459214, 49334455386, 49334455331) | 0 reviews; Draft; GitHub reports non-mergeable; 210 commits behind Staging. |
| #284 | `forward/order-cancellation-refund-lifecycle-20261212` / `4231cd8c7f89c4d4c7b48a7446e5371cd033c104` | 122 / 193 | 9 completed SUCCESS (runs 49331346550, 49331346843, 49331346601, 49331346661, 49331346697, 49331346794, 49331346705, 49331346738, 49331346596) | 0 reviews; Draft; GitHub reports non-mergeable; 193 commits behind Staging. Its diff includes Procurement and shared ACL migration files that must be extracted before an Order-only merge. |

Exact-head green workflows are recorded as test evidence, not as proof that a divergent branch is current or safe to merge. The full file diff is retained in GitHub PRs and the source file manifest. No merge attempted.


### Current open-PR delta — #321 added to 34-PR inventory (16 Dec 2026)

Live GitHub confirms 34 OPEN PRs. The earlier 51-PR historical register listed 33 OPEN at the prior snapshot; #321 is the additional current PR and must be included in the 34-PR active crosswalk.

| PR | Primary domain | Head / SHA | Files | Migration | Workflow files | Tests | Dependencies / disposition |
|---:|---|---|---:|---|---:|---:|---|
| #321 | SaaS Tenant Management / security acceptance | `forward/saas-tenant-management-oidc-20261216` / `dfb9d0b684bb52a19b9c568b4ea492f110028cb6` | 19 | 1 | 3 | 11 | Clean Staging-based OIDC broker port. Supersedes #111/#117 OIDC implementation direction; excludes identity bootstrap and does not absorb #306 P01-P15. Keep manual-only and Staging-only. |

Exact #321 changed paths:
- Workflows: `.github/workflows/crm-disposable-db.yml`, `.github/workflows/quality-checks.yml`, `.github/workflows/staging-tenant-isolation-acceptance.yml`.
- Migration: `supabase/migrations/20261216005000_staging_machine_session_issuance_audit.sql`.
- Edge Function: `supabase/functions/staging-tenant-session/index.ts`, `claims.ts`, `claims_test.ts`; config `supabase/config.toml`.
- Security/design: `docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md`.
- Contracts/tests: `supabase/tests/branch_manager_provisioning_contract.test.sql`, `tests/contracts/migration-source-recovery-contract.test.mjs`, `tests/contracts/no-legacy-staging-fixture-automation.test.mjs`, `tests/contracts/staging-oidc-tenant-session-broker.test.mjs`, `tests/contracts/staging-passwordless-e2e-contract.test.mjs`, `tests/contracts/staging-secret-workflow-contract.test.mjs`, `tests/contracts/staging-tenant-gate-deploy-acceptance-contract.test.mjs`, `tests/contracts/tenant-runtime-probe-contract.test.mjs`, `tests/runtime/dlice-tenant-jwt-isolation.mjs`, `tests/runtime/tenant-fixture-discovery.mjs`.

#321 exact-head CI at `dfb9d0b684bb52a19b9c568b4ea492f110028cb6`: seven completed workflow runs SUCCESS (quality, disposable migration replay, CRM replay, Feature/Midtrans contracts, KDS offline contracts, workflow mutation policy, QA Finance provisioning workflow). This does not mean shared authenticated P01-P09 passed: the manual runtime workflow has not been run, four protected Edge Function settings remain unverified, and the new migration is not applied. PR has zero reviews at the captured snapshot and is 16 commits behind current Staging in the earlier divergence comparison. Do not merge until it is rebased/reconciled, reviewed, exact-head checks rerun, manual P01-P09 all execute PASS, and staging mutation gate is approved.

The 18 canonical issue slots #322–#339 are already created by the prior register and remain unassigned; no individual assignee may be inferred. #34 is the master crosswalk, #170 migration/CI provenance, and #45 authenticated E2E/E6. No PR merge or closure is authorized by this register update.


### Canonical issue ownership crosswalk — 18/18 domain issues

All canonical domain issues below exist. GitHub issue snapshots show **UNASSIGNED** for every domain; do not infer a named owner from PR authorship. PR #321 routes to #337 (Domain 16), not #335.

| Issue | Domain | Source PRs / evidence | Assignee |
|---:|---|---|---|
| #322 | 01 Executive Command Center | #167, #163, #162, #164 | UNASSIGNED |
| #323 | 02 POS & Checkout | #181, #161, #164 | UNASSIGNED |
| #324 | 03 Order Management | #284, #280, #127, #123, #164 | UNASSIGNED |
| #325 | 04 Kitchen & Production | #164 | UNASSIGNED |
| #326 | 05 Menu & Recipe | #164 | UNASSIGNED |
| #327 | 06 Inventory & Warehouse | #287, #164 | UNASSIGNED |
| #328 | 07 Procurement & Supplier | #288, #279, #278, #225, #284 | UNASSIGNED |
| #329 | 08 Branch Operations | #164 | UNASSIGNED |
| #330 | 09 Delivery & Fulfillment | #164, #284 | UNASSIGNED |
| #331 | 10 CRM & Loyalty | #164; #321 contributes CRM disposable CI only, not product ownership | UNASSIGNED |
| #332 | 11 Finance & Accounting | #215, #216, #217, #279, #181 | UNASSIGNED |
| #333 | 12 HR & Workforce | #146, #238 | UNASSIGNED |
| #334 | 13 Franchise & Expansion | #164 | UNASSIGNED |
| #335 | 14 BI & Analytics | #164 | UNASSIGNED |
| #336 | 15 Admin & Access Control | #285 | UNASSIGNED |
| #337 | 16 SaaS Tenant Management | #321, #306, #222, #117, #111, #71 | UNASSIGNED |
| #338 | 17 Integrations & Automation | #107, #181, #146 | UNASSIGNED |
| #339 | 18 Quality / Compliance / Security | #221, #177, #160, #104, #150, #246 | UNASSIGNED |

Owner nomination is an explicit governance prerequisite for domain acceptance. The #321 comment previously routed to #335 was corrected and replaced with the canonical #337 route.


## Live reconciliation addendum — 35 open PRs (16 Dec 2026, refreshed)

GitHub live search returns **35 OPEN PRs**: #341, #246, #71, #104, #123, #127, #146, #150, #160, #161, #162, #163, #164, #167, #177, #181, #215, #216, #217, #221, #222, #225, #238, #278, #279, #280, #285, #306, #321, #284, #287, #288, #111, #117, #107.

The additional Finance owner candidate is PR **#341**. The earlier duplicate draft PR #340 was closed **without merge** after creating #341 from the then-current Staging base; #340's closure is not a migration or code acceptance event.

### PR #341 — Domain 11 Finance & Accounting
- Owner issue: #332 (UNASSIGNED; owner nomination still required).
- Head branch: `domain/finance-accounting-owner-20261216-v2`.
- Exact head SHA at CI: `1d026bbd20a8ee63463c90cc5e1d471af70c6206`.
- Base Staging SHA: `24b5ee9cffa9deefa8db275334a86235fd650270`.
- Four changed files: one forward-only migration, two SQL contract tests, and one provenance/reconciliation document.
- Source: PR #215 migration `20261205120000_harden_historical_cash_backfill_source_evidence.sql`, source blob `096ff7715546cf97e3442e4dfd0def1b259524a8`. The identical source migration is also present in PR #278.
- Port target: `supabase/migrations/20261216100000_harden_historical_cash_backfill_source_evidence.sql`. This avoids rewriting an applied migration version. The source version `20261205120000` is not applied in Staging.
- PR #216's competing historical Cash direct-approval migration is not ported: its blob SHA `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` is byte-identical to PR #279's migration `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql`, already present in Staging. The older #216 migration version is therefore a duplicate, not a missing dependency.
- PR #341 CI on exact head `1d026bbd20a8ee63463c90cc5e1d471af70c6206`: Feature/Midtrans run 49842026339 SUCCESS; QA Finance provisioning contract run 49842026345 SUCCESS; KDS offline run 49842026273 SUCCESS; quality run 49842026284 SUCCESS; disposable migration replay run 49842026370 SUCCESS; CRM disposable replay run 49842026198 SUCCESS.
- The QA Finance workflow's actual `provision-qa-finance-controller` job was SKIPPED in pull_request context by design; only the contract-tests job ran. This is not evidence that the QA Finance identity was provisioned.
- The exact-head quality workflow ran 95 steps successfully. Disposable migration replay and CRM isolated replay each completed successfully. No staging migration was applied.
- PR #341 remains Draft, has zero submitted reviews and zero inline review threads. GitHub reports mergeable, but it is not approved for merge until independent review and authenticated E6.

### Migration collision / supersession evidence
1. **Historical Cash finance approval (#216 vs #279):** #216's `20261205100000_pos_historical_cash_finance_approval_gate.sql` and Staging's #279-derived `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql` have the same blob SHA `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da`. The latter version is applied. Do not apply or port the former under a second version.
2. **Historical Cash source evidence (#215/#278):** both source branches contain identical blob `096ff7715546cf97e3442e4dfd0def1b259524a8` at version `20261205120000`. That version is not in Staging history. Its unique source-evidence behavior is ported forward as #341 migration `20261216100000`; #278 must not independently apply the old source version.
3. **Default table/sequence privileges (#215 vs #285):** #215 version `20261205130000` and #285 version `20261212210000` implement the same DEFAULT PRIVILEGES revocation for PUBLIC/anon/authenticated on tables and sequences. Their SQL differs only in transaction wrapping/wording/casing at the inspected statements; neither version was in the targeted applied-version set. Canonical disposition is Admin & Access Control (#336), one reviewed migration only. Do not include both versions.
4. **Procurement invoice intake (#225 vs #279):** PR #225's old `20261205165400` source differs from PR #279's `20261212063325` applied migration. The applied #279 version adds object MIME-type and size metadata matching before accepting invoice proof. Keep the applied version; do not replay the older source migration.
5. **Procurement three-way AP (#225 vs #279):** PR #225's `20261205173000` differs from the applied #279 `20261212063328`; the applied version adds an approver/creator separation check.
6. **Procurement settlement (#225 vs #279):** PR #225's `20261205174500` differs from the applied #279 `20261212063330`; the applied version enforces independent settlement by checking executed_by, prepared_by, posted_by and invoice.approved_by against the actor.
7. The six #279 versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063333`, `20261212063335`, and `20261212070155` are all present in Staging history. PR #284 repeats several of these shared Procurement/security migration paths; those copies must be extracted from Order Management before an Order-only merge.

### Current migration provenance snapshot
- Staging: 157 applied versions; latest `20261215190335`.
- Targeted versions applied from the Finance/Procurement set: `20261212063325`, `20261212063328`, `20261212063330`, `20261212063333`, `20261212063335`, `20261212070155` (6 versions).
- Targeted older versions not applied: `20261205100000`, `20261205120000`, `20261205130000`, `20261205151704`, `20261205165400`, `20261205173000`, `20261205174500`.
- This is not permission to apply the missing versions: migration semantics and owner-domain placement must be reviewed first.

### 35-PR → 18-domain ownership
The existing 51-source file manifest remains the detailed path-level ledger for the historical source PRs; #321 is appended above and #341 is appended in the current manifest. Current domain ownership remains the 18 canonical issues #322–#339. Domain 11 now includes #341 as the canonical Finance port candidate. All 18 issue assignees remain UNASSIGNED; no owner may be inferred from commit authorship.

No source PR was merged or closed as part of this reconciliation addendum other than the duplicate draft #340 (closed unmerged). No migration was applied. Release gates remain false.


## Domain 15 owner port — PR #343 (Admin & Access Control)

PR #343 is the clean Staging-based owner candidate for the shared default table/sequence ACL change found in source PRs #215 and #285.
- Owner issue: #336 (Admin & Access Control; unassigned).
- Branch: `domain/admin-access-control-owner-20261216-v1`, created from Staging SHA `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`.
- Forward-only migration: `20261216110000_admin_default_table_sequence_acl_hardening.sql`.
- Test: `supabase/tests/admin_default_table_sequence_acl.test.sql` (4 assertions: deny PUBLIC/anon/authenticated defaults for tables/sequences; preserve service_role defaults).
- Evidence: `docs/audit/ADMIN_DEFAULT_ACL_PORT_20261216.md`.
- Source conflict: #215 `20261205130000` and #285 `20261212210000` implement the same default ACL revocation. Neither source version is applied in Staging; the behavior is ported once under a forward-only version.
- Staging read-only `pg_default_acl` query showed no client default table privileges but did show anon/authenticated SELECT/UPDATE/USAGE on postgres-created sequences. Thus the port has a concrete sequence-default effect.
- Existing-object grants are not changed. The service_role default grants are preserved.
- No workflow YAML is changed. Fresh exact-head CI, disposable migration replay, independent review and authenticated ACL/security acceptance are mandatory. Not merged or applied.


## Current open-PR snapshot — supersedes earlier 35-open snapshot

GitHub live search now returns **36 OPEN PRs**: #343, #342, #181, #164, #246, #117, #217, #285, #284, #279, #225, #278, #216, #215, #71, #104, #123, #127, #146, #150, #160, #161, #162, #163, #167, #177, #221, #222, #238, #280, #306, #321, #287, #288, #111, #107. The count increased because canonical owner-port PRs #342 (Domain 11 Finance) and #343 (Domain 15 Admin & Access Control) are open alongside the source PRs. #341 and #340 were closed unmerged as stale/duplicate candidate branches; neither was accepted or merged.

### Canonical owner ports
- **#342 — Domain 11 Finance & Accounting / issue #332**: clean Staging-based Finance port candidate. Current exact head `d7cdb4ee8f1b015a82035192626979f775c7d713`; base `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`. Exact-head quality, Feature/Midtrans, KDS, QA Finance workflow, disposable migration replay and CRM replay passed. The guarded QA identity-provisioning job was SKIPPED; no identity proof or authenticated E6. Draft, unmerged, not applied.
- **#343 — Domain 15 Admin & Access Control / issue #336**: clean Staging-based port candidate. Current exact head must be refreshed from live PR metadata after the final crosswalk commit; base `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`. Consolidates #215/#285 default table/sequence ACL behavior once as forward-only `20261216110000`. Exact-head CI and disposable replay are running/pending at snapshot; no merge or migration applied.
- The 18 canonical owner issues remain #322–#339. All issue assignees are still UNASSIGNED; do not infer owner names from PR authorship.

The 36 open PRs are not yet reduced to 18 owner PRs. Source PRs remain open until every unique code, test, workflow, migration and dependency delta is ported or explicitly dispositioned. No source PR may be closed solely because its migration was deduplicated.


## File / migration / workflow / test crosswalk — all 36 currently open PRs

Counts below are live changed-file counts from GitHub for each PR. “Test paths” counts paths under `tests/`, `supabase/tests/`, or with `test` in the path. Full changed path names remain in the file manifest. Multiple owner issues indicate cross-domain source material, not permission to merge the source branch as one domain.

| PR | Canonical owner issue(s) | Files | Migrations | Workflow files | Test paths | Dependency / disposition |
|---:|---|---:|---:|---:|---:|---|
| #343 | #336 Admin & Access Control | 7 | 1 | 0 | 1 | Clean Staging-based canonical ACL port from #215/#285; replay pending |
| #342 | #332 Finance & Accounting | 4 | 1 | 0 | 2 | Clean Staging-based forward-only Finance port from #215/#278; replay pending |
| #181 | #323 POS; #332 Finance; #338 Integrations | 68 | 34 | 2 | 13 | Broad POS/payment source; overlaps #164 and Finance controls; split by domain |
| #164 | #322–#327, #329, #330, #331, #334, #335, #339 | 210 | 41 | 4 | 83 | Multi-domain source bundle; never merge as one owner PR |
| #246 | #339 Quality / Compliance / Security | 870 | 157 | 34 | 270 | Staging→main promotion envelope; hold until all Staging E6 gates |
| #117 | #337 SaaS Tenant Management | 180 | 53 | 15 | 38 | Broad main-based OIDC/rebase envelope; split unique bootstrap/runtime delta from #321 |
| #217 | #332 Finance & Accounting | 657 | 120 | 29 | 199 | Broad main-based historical Cash/materiality snapshot; extract only unique Finance delta |
| #285 | #336 Admin & Access Control | 24 | 5 | 3 | 10 | Shared ACL/security plus reseller E6 workflows; ACL migration extracted to #343; remaining paths open |
| #284 | #324 Order Management; #328 Procurement | 43 | 12 | 3 | 21 | Four unique Order migrations; six shared Procurement/Finance/Admin migrations excluded |
| #279 | #328 Procurement; #332 Finance | 26 | 6 | 3 | 10 | Six migrations already applied in Staging; source evidence retained, no replay |
| #225 | #328 Procurement | 31 | 4 | 3 | 16 | Older invoice/AP/settlement migrations superseded by stronger applied #279 versions |
| #278 | #332 Finance; #328 Procurement; #336 Admin | 9 | 6 | 1 | 1 | Duplicate Cash/ACL/Procurement sources; only source-evidence behavior ported once to #342 |
| #216 | #332 Finance | 9 | 1 | 2 | 5 | Historical Cash gate migration byte-identical to applied #279 version; no duplicate replay |
| #215 | #332 Finance; #336 Admin; #328 Procurement | 25 | 7 | 3 | 10 | Finance source evidence ported to #342; ACL delta ported to #343; other workflow/UI deltas remain |
| #71 | #337 SaaS Tenant Management | 8 | 1 | 2 | 3 | Tenant bootstrap/runtime fixture source; compare against #321 and #306 |
| #104 | #339 Quality / Compliance / Security | 4 | 0 | 1 | 1 | Production Edge CORS/source tracking; requires runtime fail-closed evidence |
| #123 | #324 Order Management | 8 | 1 | 2 | 2 | Online checkout idempotency; compare with #164/#284 and already-applied migration history |
| #127 | #324 Order Management; #323 POS & Checkout | 13 | 3 | 2 | 4 | Payment-proof submission atomicity; compare against #164/#181 and applied checkout lifecycle |
| #146 | #333 HR & Workforce; #338 Integrations | 22 | 0 | 2 | 13 | Payroll Xendit adapter; dependency on HR payroll settlement and Finance reconciliation |
| #150 | #339 Quality / Compliance / Security | 17 | 0 | 1 | 6 | Food safety, recall and supplier CAPA; requires auditable quality evidence |
| #160 | #339 Quality / Compliance / Security | 5 | 0 | 0 | 3 | Documentation/remediation register; reconcile against six-gate acceptance |
| #161 | #323 POS & Checkout | 6 | 0 | 1 | 1 | Split tender/offline replay; overlaps POS payment workflow from #181/#164 |
| #162 | #322 Executive; #323 POS | 68 | 0 | 1 | 22 | Executive/POS mixed foundation; extract separately |
| #163 | #322 Executive Command Center | 15 | 1 | 1 | 7 | Executive sales monitor/approval contracts; compare with #164 |
| #167 | #322 Executive Command Center | 5 | 0 | 2 | 3 | Manually gated Executive E6 acceptance; not a substitute for E6 execution |
| #177 | #339 Quality / Compliance / Security | 1 | 0 | 0 | 0 | Six-gate evidence policy; governance dependency for DONE |
| #221 | #339 Quality / Compliance / Security | 4 | 0 | 0 | 1 | 189-requirement audit evidence; keep in sync with live runtime state |
| #222 | #337 SaaS Tenant Management | 1 | 0 | 0 | 1 | Tenant B profile activation pgTAP test; does not prove runtime isolation |
| #238 | #333 HR & Workforce | 1 | 0 | 1 | 0 | Protected staging HR E2E workflow exposure; manual identity/E2E gate remains |
| #280 | #324 Order Management | 2 | 0 | 0 | 1 | Reseller H-2 fulfillment-date validation; cutoff policy semantics remain a business decision |
| #306 | #337 SaaS Tenant Management; #339 Security | 4 | 0 | 1 | 3 | P01–P15 role/tenant probes; separate from #321 P01–P09 acceptance |
| #321 | #337 SaaS Tenant Management | 19 | 1 | 3 | 11 | OIDC session broker; requires manual authenticated P01–P09 and protected settings |
| #287 | #327 Inventory & Warehouse | 6 | 0 | 0 | 4 | Owner-authorized tenant inventory catalog mapping; test tenant/branch scope |
| #288 | #328 Procurement & Supplier | 10 | 0 | 1 | 3 | Server-verified supplier settlement evidence; dependency on applied #279 AP model |
| #111 | #337 SaaS Tenant Management | 11 | 1 | 2 | 4 | Legacy OIDC broker source; compare/port only unique bootstrap delta vs #321 |
| #107 | #338 Integrations & Automation | 6 | 0 | 2 | 1 | Environment-validated Supabase runtime config; verify deployed runtime and CORS probes |

### Merge and dependency controls
- #246 is a promotion envelope, not a domain feature PR. Hold until all 18 domain owners are consolidated and E6 is accepted.
- #164, #181, #217 and #117 are broad multi-domain or main-based source envelopes. Their files must be split into canonical owner PRs; no bundle merge.
- #279's six Finance/Procurement migrations are already applied. #284 must exclude its shared copies and retain only its four unique Order migrations for Domain 03.
- #342 and #343 are the only new clean-base owner-port candidates in this snapshot. Their current exact-head checks and review status are tracked separately; neither is merged.
- Current open PR count is 36, not 18. The remaining source PRs cannot be closed until their non-migration code, test and workflow deltas are ported or explicitly superseded with evidence.


### Owner-port head refresh
- PR #342 current head is `0b69484eb1f96145af6f61e66c553366ab654831`, base `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`, four changed files. Its audit-ledger edits were reverted to the Staging baseline so the Finance feature diff is limited to one migration, two SQL tests and one Finance evidence document. Exact-head CI is rerunning on the refreshed head.
- PR #343 current head must be read from live PR metadata after this final crosswalk/manifest update. It has seven changed files: one ACL migration, one four-assertion pgTAP test, one ACL evidence document, and four audit-ledger documents. Its base remains `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`.
- #341 is closed unmerged and superseded by #342. #340 is closed unmerged. Neither is accepted or applied.


## Current open inventory — 37 PRs (supersedes 36-PR snapshot)

GitHub live search now returns **37 OPEN PRs**: #344, #343, #342, #285, #215, #181, #164, #246, #117, #217, #284, #279, #225, #278, #216, #71, #104, #123, #127, #146, #150, #160, #161, #162, #163, #167, #177, #221, #222, #238, #280, #306, #321, #287, #288, #111, #107. PR #344 is the Domain 03 Order owner candidate. #342 Finance, #343 Admin & Access Control, and #344 Order Management are the three clean-base owner-port candidates in progress. The count is temporarily above 18 because source PRs remain open until every unique code, migration, workflow and test delta is ported or safely dispositioned. #340 and #341 are closed unmerged and are not accepted ports.

### Domain 03 — PR #344 detailed crosswalk
- Source #284: 43 changed files, 12 migration paths, 3 workflow YAMLs, 21 test paths, 7 implementation/docs paths.
- Canonical owner issue #324.
- PR #344: 24 changed files; 4 forward-only migrations; 13 test paths; 0 workflow YAML changes; 7 implementation/docs/code paths.
- Ported migration source deltas: #284 `20261214120000`, `20261214123000`, `20261214133000`, `20261214140000`, renumbered as `20261216120000`, `20261216123000`, `20261216133000`, `20261216140000` because Staging latest is `20261215190335`.
- Ported code: two Order modules, narrow Edge Function action/checkout patch, and public Landing Page postal-code/idempotency flow. Existing Procurement, Finance, Kitchen and Inventory Edge behavior is preserved.
- Excluded shared migrations: #216/#279 historical Cash duplicate and six #279 Procurement/Finance versions already applied; shared Admin/SaaS security migrations remain with their canonical owners.
- Rejected source regressions: #284's disposable replay workflow removes a Procurement test trigger; its staging release contract relaxes the admin-profile check; its tenant-refund test weakens the fail-closed refund guard. Staging's stricter versions are retained. CRM disposable and runtime CORS workflow files are byte-identical to Staging.
- Remaining #284 paths: no workflow YAML is ported; source #284 remains open until final path-level review and dependency disposition. The canonical existing workflows are currently running on #344.

### Exact-head acceptance snapshot
- #342 Finance: all six automated workflows PASS on `0b69484eb1f96145af6f61e66c553366ab654831`; QA Finance contract-tests PASS but actual provisioning job SKIPPED.
- #343 Admin: quality, Feature/Midtrans, KDS, disposable migration replay, CRM replay and QA Finance contract-tests PASS on `60f4a3b3f926ac2ea4c27dd92db549895379184d`; provisioning job SKIPPED.
- #344 Order: current head `ef227af88667fe7ee7744ee6127ef23411ab7f44`; KDS, CORS, stock boundary and Procurement requisition checks PASS; quality, disposable migration replay, CRM replay and Feature/Midtrans were pending/in progress at this snapshot. QA Finance provisioning job is skipped in PR context.
- None of the three owner PRs has independent review or authenticated business E6 evidence. None is merged or applied.
