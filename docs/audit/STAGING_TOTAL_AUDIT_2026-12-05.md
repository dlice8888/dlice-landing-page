# D’Lice FnB OS — Total Staging Audit Checkpoint

**Audit time:** 2026-12-05 21:47 WIB  
**Repository:** `dlice8888/dlice-landing-page`  
**Audited source branch:** `staging`  
**Audited source commit:** `158ab9904a76479fc76f5d9aa30dd50623766014`  
**Supabase target:** `dlice-staging` / `higoadrzxnhzbbwhdbmh`  
**Vercel project:** `dlice-landing-page` / `prj_A7097nEdgzi54NQRJ9NK2h2fxPLw`  
**Production:** audit-only; no production mutations.

## 1. PRD traceability baseline

The canonical matrix contains 18 domains and 189 feature rows. Legacy `NOT VERIFIED` was normalized to `GAP` because evidence is insufficient to accept the requirement; this does not assert that no code exists.

| Status | Rows |
|---|---:|
| PARTIAL | 139 |
| GAP | 49 |
| BLOCKED | 1 |
| DONE | 0 |
| **Total** | **189** |

No feature is marked DONE based only on a table, UI, PR, green CI, or Vercel READY state.

## 2. Supabase staging

- Project status: `ACTIVE_HEALTHY`; PostgreSQL 17.11.
- Public tables: 219; RLS enabled: 219; FORCE RLS: 62.
- RLS-enabled table without a policy: 1 — `public.products`. A direct privilege probe confirms `anon SELECT=false`, `authenticated SELECT=false`, and `service_role SELECT=true`; this is a server-only catalog table, not an open read path. Do not add a client policy without an approved catalog access design.
- Public functions: 255; public `SECURITY DEFINER` functions: 47.
- Explicit privilege audit: **0** public `SECURITY DEFINER` functions executable by `anon` or `authenticated`.
- Public RLS tables not FORCE RLS: 157. This is not automatically a vulnerability; assess owner/BYPASSRLS execution context and service-role access before adding FORCE.
- Security advisor: leaked-password protection disabled (warning); products RLS-without-policy (informational).
- Performance advisor: 323 unindexed-FK findings and 135 unused-index findings. Do not bulk-create/drop indexes without workload, query-plan, lock and migration review.
- Migration history contains the current historical POS/Finance and multi-domain migrations; source/history provenance still requires exact crosswalk review before further replay.

### Runtime parity

- `dlice-orders`: active version 102, `verify_jwt=false`.
- Runtime `index.ts` and `tenant-permissions.ts` byte-for-byte match the corresponding `staging` source files in this audit.
- Preserve `verify_jwt=false` until every route's custom JWT, webhook, public endpoint and authorization contract is reviewed. Do not flip it globally.
- Tenant release flags remain false; no release authorization is inferred.

## 3. Staging lifecycle evidence

Exact row counts returned zero for the checked lifecycle tables in these domains:

- CRM: customers and loyalty ledger.
- HR: employee records and shift schedules.
- Delivery: dispatches and provider quotes.
- Franchise: applications and agreements.
- BI: metric definitions and snapshots.
- SaaS: subscriptions and usage events.
- Procurement: requisitions, purchase orders and receipts.
- Branch Operations: tasks and incidents.
- Executive: operational alerts and sales-monitor snapshots.

These zero counts mean the corresponding positive staging workflows are not demonstrated by those tables. They do not prove the source code is absent.

POS/Finance read-only reconciliation: 130 sales total; 107 paid; 100 paid sales have tender + receipt + Finance journal; 7 paid Cash sales lack all three records. Those seven are all in `QA-DLICE-A`, aggregate Rp700, across business dates 2026-10-25 to 2026-11-29. They are the historical Cash repair population tracked by PR #215/#216; no backfill was executed. There are 66 matched settlement rows with Rp3,960,000 gross/received and 166 posted Finance journal rows totaling Rp9,720,400 (journal total includes non-POS sources). This is reconciliation evidence, not a claim that every settlement or journal is E6-complete.

## 4. GitHub and Vercel

- 23 pre-existing open PRs were found in the initial scan; after adding audit PR #221 and pgTAP PR #222, the live open count is 25.
- PR #219 is merged to staging, but its own description says manual runtime acceptance is not claimed.
- PR #220 is merged to staging; its description says the fixture activation migration was source-only and was not replayed/applied.
- PR #215 and #216 remain Draft/open and overlap on historical Cash repair, including the cashier access workflow and Finance adjustment flow. They must not become two concurrent posting paths.
- PR #217 targets `main`, is not mergeable, and contains 1,227 commits / 657 changed files. Its file set overlaps broadly with #164, #181 and #215; keep it HOLD and do not use it as a bulk production promotion.
- PR #117 also targets `main`, is non-mergeable, and contains 180 changed files; it is a broad historical OIDC/staging stack, not a safe isolated promotion.
- PR #181 is a 68-file Draft staging PR that overlaps #164 in `erp.html`, `dlice-orders`, tenant permissions and POS adapters/migrations. Resolve source/migration ownership before integrating it.
- PRs #162 and #163 are stacked on the #164 feature branch rather than independently based on `staging`; PR #175 is also stacked on #164 and its PO approval adapter has no matching live staging RPC/schema. Do not merge these independently into `staging`.
- PR #164 is a 39-workflow implementation stack (210 changed files) with no recorded review approvals; it explicitly identifies migration/RPC parity, authenticated tenant E2E, and E6 gaps.
- PR #175 is stacked on PR #164 and states that the live staging schema lacks the PO transition/approval persistence and atomic RPC required by its adapter.
- Vercel latest staging deployment is READY at the audited commit. Its target is null (not a production deployment). SSO protection is enabled. READY is preview/build evidence only.

## 5. Immediate implementation order

1. Complete a controlled review/replay of the PR #220 fixture migration in a disposable database before any staging application; then run the manual Owner-authorized tenant acceptance workflow.
2. Execute current-head P01–P09 and cross-tenant/cross-branch positive/negative API probes; keep release flags false until every required probe passes.
3. Resolve PR #215/#216 into one canonical Finance adjustment path; do not post historical sales without a real Finance Controller approval and an OPEN fiscal period.
4. Promote the missing Procurement PO transition/approval contract into an official CLI-generated migration, replay it in disposable Postgres, and verify tenant/branch RLS, composite FKs, RPC ACL and audit before staging.
5. Resolve PR #164 stack and migration/RPC parity for Order, Kitchen, Menu/Recipe and Inventory; then prove POS→KDS→stock→receipt→Finance E6.
6. Seed and exercise domain lifecycle tests in disposable DB for CRM, HR, Delivery, Franchise, BI, SaaS and Branch Operations; staging fixtures must be explicitly approved and must not fabricate financial evidence.
7. Triage the 323 FK index findings by high-volume access paths; do not blindly add all indexes. Review products catalog access and leaked-password controls separately.
8. Complete backup/restore, load, resilience, mobile/browser and 150-branch scale acceptance before rollout.

## 6. Change and safety log

This audit branch updates the canonical evidence ledger and matrix, adjusts the matching contract test, and adds this audit report. It does not modify application runtime, database schema/data, Auth metadata, secrets, environment variables, deployments, release flags, or production. No PR was merged and no migration was applied by this audit update.
