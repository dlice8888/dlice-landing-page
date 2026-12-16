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

## Current 33 open PRs

- [#246](https://github.com/dlice8888/dlice-landing-page/pull/246)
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
