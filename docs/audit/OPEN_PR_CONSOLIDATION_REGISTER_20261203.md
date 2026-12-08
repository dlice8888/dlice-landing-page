# Open PR consolidation register — 2026-12-03

Repository: `dlice8888/dlice-landing-page`  
Target integration branch: `staging`  
Staging HEAD observed before this documentation-only refresh: `80d8617e1e95001f1c510a7b08e86e3fe4edd655` (the refresh itself creates a new docs commit; no workflow is claimed for that docs-only commit).

## Summary

The live GitHub API initially showed 38 open PRs in the user's reported queue. After this consolidation pass:
- PR #191 merged: migration provenance audit.
- PR #194 merged: POS cash reconciliation E6 consolidation.
- PR #195 merged: tenant-scoped recipe BOM and cash preallocated-tender finalization, after all 10 exact-head checks passed.
- PR #186 closed: its staging E2E test is carried forward by #194.
- PR #64 closed on 2026-12-03 as superseded: its same-tenant stock-transfer guard was implemented in merged PR #138; the stale `20261028120000` migration was not applied. The historical audit remains in PR #64/#108.
- PR #188 closed: its migrations, concurrency script, docs, and E2E changes are carried forward by #194.
- PR #187 closed: stale alternate `cash_reconciliations` / `erp_reconcile_cash_drawer` architecture was superseded by the existing `pos_cash_reconciliation_snapshots` and atomic RPC model.

PR #189 closed as consolidated after its unique recovered SQL archive was copied to `docs/audits/recovered-applied-migration-sql-2026-12-03.md`; its stale inventory summary was replaced by the current live reconciliation report.\n\nCurrent live open count after PR #195 merged and #190/#116/#64 closed: **28**. The count was re-queried after closing #64. No PR was closed solely to reduce the number.

Latest stack verification against staging snapshot `80d8617e1e95001f1c510a7b08e86e3fe4edd655`: PR #164 head `80080ea7c21dca746915d4d2d3a6dfe08b44fffb` is diverged (370 commits ahead / 75 behind; compare reports 108 changed paths) and non-mergeable, so it requires a controlled rebuild/port, not direct merge. PR #143 and #161 both target the #164 feature branch; #143 changes 19 files and #161 changes 6, with shared changes in `erp.html`, `dlice-orders`, workflow and evidence matrices while #161 uniquely adds `pos-split-tender-contract.test.mjs`. PR #162, #163 and #175 also target the same #164 feature branch; #175 adds only the PO policy/adapter/test layer and has no standalone DB migration/RPC. The #175 head is 294 commits ahead / 107 behind the same staging snapshot and diverged. Do not merge children out of order or close them before unique work is ported. PR #183's three exact-head checks pass, but it remains a Draft child of #181.

## Merge and migration evidence

- PR #191 merge commit: `792c5e73772c5cf78de61553a8739a582f96d172`.
- PR #194 merge commit: `a369fb907bb062f26e442b8176f35634aaf8c16d`.
- PR #195 merge commit: `bf9ad97c9feb33007c0809a7f7f00c5a47a50ef2`.
- Staging HEAD at this register: `bf9ad97c9feb33007c0809a7f7f00c5a47a50ef2`.
- PR #194 exact-head CI: quality, feature acceptance/Midtrans, KDS offline, disposable migration replay, and CRM disposable replay all passed.
- Staging push quality and feature acceptance/Midtrans checks after the documentation update passed.
- Five targeted migrations applied individually to `dlice-staging`: POS cash tender forward fix, POS cash reconciliation idempotency/close gate, Cashier membership access, tenant recipe BOM consumption, and cash preallocated-tender finalization.
- Live POS table reconciliation after #195: 100 tender rows, 100 immutable receipts, 4 shift-close snapshots, 0 cash-reconciliation snapshots, 0 cash-movement rows, and 0 recipe-BOM sale snapshots. Therefore the authenticated Reseller POS E6 check is PASS, but Cashier cash-drawer/recipe-BOM runtime E6 is still unproven; no synthetic sales were inserted to manufacture evidence.
- Supabase Advisor snapshot (2026-12-03 14:19 UTC): security INFO `products` has RLS enabled with no policies (fail-closed, review intentionality); security WARN leaked-password protection disabled; performance INFO 317 unindexed foreign keys and 137 unused indexes; health findings 0. These are audit findings only: no broad RLS policy or bulk index migration was applied. After PR #195 merge, live inventory is 112 migration files vs 116 applied rows: 92 exact version matches, 19 source files linked to 22 applied history rows by canonical name (16 one-to-one and 3 ambiguous duplicate-name groups), 1 source-only file and 2 database-only applied rows (3 unpaired version entries). Body review completed for all 19 aliases: 12 byte-identical, 4 normalized-equivalent (comments/whitespace or migration API transaction-wrapper normalization), and 3 historically divergent. The three duplicate-name groups each have identical stored statement hashes across their paired applied rows, but original row-level commit provenance remains ambiguous.
- No bulk migration apply, no replacement of the full POS sale RPC, no production mutation.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.

| #189 | Closed, not merged | Unique recovered SQL archive copied to staging outside executable migration directory; stale report superseded by refreshed reconciliation. |\n\n## Newly verified blockers and acceptance gates

- Live staging POS counts remain: 100 sale tenders, 100 immutable receipts, 0 cash-reconciliation snapshots, 0 shift-cash movements, 4 shift-close snapshots, and 0 recipe-BOM sale snapshots. POS Cashier E6 is therefore still GAP; no synthetic transaction was inserted.
- Cashier identity mutation is still awaiting explicit approval to remove the existing `DLC-B001` assignment, demote the `branch_manager` role/permissions, and leave the account as Cashier/POS-only on `QA-DLICE-A`. Do not mutate or duplicate-invite the existing Auth-confirmed user before approval.
- PR #143/#161 changed-file overlap is concentrated in `erp.html`, `supabase/functions/dlice-orders/index.ts`, quality workflow and evidence matrices; the split-tender contract file is unique to #161. Preserve this unique test/UI behavior during consolidation.

## Active PR register

### POS, Order, Menu, Recipe, Kitchen, Inventory

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #195 | Tenant-scoped recipe BOM + cash tender finalization | Merged to staging after 10 exact-head checks passed. Disposable migration replay and authenticated Reseller POS E6 both PASS. Cashier cash-drawer E6 remains a separate runtime acceptance gate. |
| #184 | KDS ticket-item relationship disambiguation | Merged to staging earlier; exact FK relationship hint is now part of the current POS/KDS source path. |
| #164 | 39 Executive/POS/Order/Kitchen/Menu/Inventory workflows | Integration parent. Exact recorded CI was green, but GitHub reports non-mergeable against staging. Resolve conflicts and re-run exact-head checks before merging. |
| #143 | POS split tender, hold/resume, immutable receipts | Keep as child of #164. Last recorded Free quality run failed; fix before merge. |
| #161 | POS split-tender UI and offline replay | Keep as child of #164; no current exact-head workflow evidence recorded. Reconcile overlap with #143 before deciding whether to fold or close. |
| #162 | Executive sales monitor/POS foundations | Draft child of #164. Fold into the parent or rebase after parent integration; do not merge out of order. |
| #163 | Executive sales monitor/approval contracts | Draft child of #164. Fold into the parent or rebase after parent integration; do not merge out of order. |
| #167 | Staging Executive approval E6 harness | Keep as acceptance harness; run only through its explicit staging mutation gate. |
| #175 | Tenant-scoped purchase-order approval | Keep as child of #164. Rebase after parent integration and verify procurement-to-Finance dependencies. |
| #179 | Reseller-only manual payment methods | Merged to staging earlier; retain the Reseller-only authorization and manual-payment approval gates. |

### POS payments, settlement and checkout

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #181 | HQ bank-transfer/QRIS manual payment | Keep as integration parent; staging-only and role/SoD checks required. |
| #183 | Read-only Midtrans pending reconciliation | Keep as child of #181; audit-only, no settlement mutation. |
| #127 | Atomic, retry-safe payment-proof upload | Keep. Rebase and verify Storage object ownership, idempotency, and payment state transition. |
| #123 | Public online checkout idempotency | Keep. Remains gated by public tenant routing release flag; do not enable public routing. |

### CRM, HR, Delivery, Franchise, BI, SaaS and Quality

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #150 | Food safety, recall and supplier CAPA | Keep as child of eight-domain workflow branch; integrate after its parent is identified and rebased. |
| #146 | Xendit payroll payout adapter | Keep as child of eight-domain workflow branch; no provider production call until sandbox and Finance mapping acceptance. |

### Security, tenancy, runtime and release controls

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #64 | Legacy tenant-isolation audit / stale migration | Closed without merge on 2026-12-03; same-tenant stock-transfer guard is already in merged #138. Original migration timestamp is stale and must not be applied. |

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #119 | Disable automatic staging mutations / scheduled policy audit | Keep; security gate, review against current workflow protections. |
| #117 | OIDC session broker rebase | Keep as current OIDC integration candidate; compare with #116 and #111 before merge. |
| #114 | Cross-module tenant acceptance | Keep; require two authenticated tenants and negative branch/tenant tests. |
| #113 | Prevent scheduled staging E2E mutation bypass | Keep; security gate, do not weaken. |
| #111 | OIDC tenant session broker | Keep; compare overlap with #117, consolidate after exact workflow proof. |
| #107 | Environment-validated Supabase runtime config | Keep; verify staging/production separation and no browser service-role exposure. |
| #104 | Production CORS contract tracking | Keep; production audit-only, no production mutation. |
| #71 | Externalized staging tenant fixtures | Keep; verify fixture secrecy and authenticated two-tenant probes. |

### Audit and evidence artifacts

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #189 | Recovered applied-migration SQL archive | Keep. Not a duplicate of #191: includes recovered SQL evidence for database-only migration provenance. Verify source checksums/commit provenance before treating as canonical. |
| #177 | Six-gate evidence acceptance contract | Keep; align with E0–E6 and current PRD feature IDs. |
| #169 | 189 Feature ID crosswalk | Keep; reconcile against merged #191/#194 and current source/schema evidence. |
| #168 | Live FnB OS audit across GitHub/Supabase/Vercel | Keep; refresh after current migrations and branch merges. |
| #160 | 65 NOT VERIFIED remediation tickets | Keep; map each item to a single owner PR/work item to avoid duplicate implementation. |
| #147 | 189-feature PRD evidence matrix | Keep; reconcile counts with #169 and current E0–E6 rules. |
| #108 | PR history and file-overlap inventory | Keep; refresh this register from live PR state. |

### Release promotion

| PR | Workstream | Current disposition / next action |
|---:|---|---|
| #115 | Staging → main promotion | Keep as release promotion only; do not merge until staging acceptance and explicit release approval. |

## Ordered consolidation queue

1. **Finish POS core without parallel architecture:** #195 now integrates tenant BOM consumption and cash tender finalization. Next, execute authenticated Cashier sale → cash tender → KDS → stock consumption → persisted cash reconciliation snapshot → shift close, and reconcile receipt/Finance/audit totals. Do not apply the old #187 alternate ledger model.
2. **Resolve the Executive/POS parent stack:** repair #164 conflicts; after it merges, rebase #143/#161/#162/#163/#175 onto staging and fold overlapping changes so only one PR owns each workflow.
3. **Consolidate payment stack:** #181 then #183; separately rebase #179, #127 and #123 with tenant isolation/public routing flags still false.
4. **Consolidate identity/security stack:** compare #111/#116/#117; keep #119/#113/#114/#71 as security controls and require two-tenant runtime proof.
5. **Consolidate domain workflows:** identify and merge the parent for #150/#146; then attach CRM/HR/Delivery/Franchise/BI/SaaS acceptance to integrated transactions and Finance reconciliation.
6. **Merge audit artifacts together:** reconcile #189/#169/#168/#160/#147/#177/#108 so each fact has one source of truth and one evidence reference.
7. **Promote staging to main only after all staging E6 gates and separate release approval.**

## Non-negotiable acceptance rules

- A PR is not complete because it is merged, a preview is READY, or source/schema exists.
- Merge only after exact-head required checks pass and the base relationship is understood.
- Apply only reviewed, targeted migrations in timestamp/dependency order; never bulk-apply the 2 database-only history rows or assume equivalence for the 3 historically divergent aliases; the 3 duplicate-name groups have matching applied bodies but unresolved original row-level provenance.
- Do not fabricate provenance equivalence. Canonical-name aliases have now been body-classified; the three divergent aliases still require live-definition review, and duplicate applied rows retain source-commit provenance ambiguity.
- Do not claim POS E6, Cashier acceptance, procurement-to-Finance, or 150-branch load acceptance without authenticated runtime artifacts and reconciliation.
- Never mutate production, weaken RLS/tenant boundaries, expose service-role keys, or change the two release flags without a separately approved release decision.
