# Staging Integration Reconciliation — 2026-12-20

## Scope and safety boundary

Repository: `dlice8888/dlice-landing-page`  
Target branch snapshot: `staging` at `a878a7aef242a5a3a98ecf2382af333e19cf18ac`  
Supabase target: `higoadrzxnhzbbwhdbmh` (`dlice-staging`, PostgreSQL 17, ACTIVE_HEALTHY).

This is a read-only reconciliation checkpoint. No hosted Staging or Production schema/data was mutated. Production remains audit-only. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## PR inventory snapshot: #71–#378

GitHub PR search returned 289 PR records in the requested number range:
- 162 merged
- 44 open
- 83 closed without merge
- 19 issue-number slots did not appear as PRs in the search result (do not assume these are missing PRs; confirm issue-vs-PR type).

These counts are an inventory snapshot, not a functional integration score. A merged PR is not proof of E6 acceptance. A closed unmerged PR is not automatically safe to reopen.

Disposition examples verified from PR metadata:
- #371 is a disposable-only test PR; its body explicitly says it must not be merged and should close after replay evidence is captured. Keep closed.
- #360 explicitly says it is superseded by #367; #367 is merged. Keep #360 closed.
- #377 remains an open Draft; its body says exact-head replay and runtime migration verification are pending.
- #378 remains an open Draft; its preview/UI evidence does not claim authenticated E2E or E6. Its current head is not the current Staging HEAD.
- #372 is an open audit PR based on an older Staging baseline; refresh its provenance against the current HEAD before relying on its totals.

Reopen rule: reopen only a closed, unmerged PR whose unique required changes are still absent from the canonical receiving branch and whose branch can be reconciled safely. Do not reopen already merged PRs. For merged work that is incomplete, create a corrective PR. Close obsolete PRs only with explicit replacement/absorption evidence.

## Branch and release controls

- Current `staging` HEAD: `a878a7aef242a5a3a98ecf2382af333e19cf18ac`.
- Current `main` HEAD: `1cd385c169e0269c3873e54f7f04feceb5895cf2`.
- GitHub compare reports `main` and `staging` as diverged: Staging is 1,865 commits ahead and 64 behind. Do not merge the branches wholesale.
- GitHub branch metadata reports branch protection disabled on both `main` and `staging`. Establish required checks/review protections before release.
- On current Staging HEAD, these push workflows completed successfully: Free quality checks (run 50618402875), Feature acceptance/Midtrans contracts (50618402917), and disposable local Supabase migration replay (50618402908).
- The E6 fixture-cleanup workflow run 50618401605 concluded failure but the Actions API returned zero jobs. Treat this as unresolved workflow-level evidence, not a passing cleanup test and not a test assertion failure.

## Migration provenance — release blocker

Current exact-head tree/history crosswalk:
- 167 migration source files under `supabase/migrations/`.
- 168 applied migration-history records in hosted Staging.
- 165 version prefixes are shared.
- Two source-only migrations are pending:
  - `20261219192000_pos_owner_price_policy_snapshot.sql`
  - `20261219193000_reseller_catalog_owner_mapping.sql`
- Three applied history versions have no matching source file in the current Staging migration directory:
  - `20261219190557` — applied history name `pos_owner_price_policy_snapshot`
  - `20261219190606` — applied history name `reseller_catalog_owner_mapping`
  - `20261219190649` — applied history name `reseller_catalog_owner_mapping`

The two source-only migrations were confirmed present in the current Staging tree. The three applied-only source gaps were not found anywhere in the current recursive Staging tree, including the migration source archive. The two applied reseller versions also share the same history name, so their version-by-version ownership and SQL body provenance require explicit adjudication.

A successful disposable replay on this HEAD is useful, but does not establish schema parity with hosted Staging while three applied migration sources are absent. Do not apply either pending migration to hosted Staging until the three applied sources are recovered or formally dispositioned, the exact source/history crosswalk is complete, and a disposable replay validates the complete canonical source set.

## Staging database and operational evidence

- 253 public tables were returned; all 253 report RLS enabled. This does not prove every policy, grant, RPC, or tenant predicate is correct.
- Supabase issue checks report:
  - Leaked-password protection disabled.
  - `public.pos_resolve_tenant_account_type(uuid)` is a SECURITY DEFINER function executable by `authenticated`; review intended exposure and narrow the ACL if not explicitly required.
- Live `dlice-orders` Edge Function is ACTIVE version 120 with `verify_jwt=false`. Its handler-level authentication and action authorization must be audited per route; do not infer safety from CORS or the function's global setting.
- Data counts:
  - `payment_records`: 6; 3 paid records have no settlement item, totaling Rp660,000.
  - `pos_sales`: 107 paid; 7 lack a tender, receipt, and `pos_sale_payment` journal link.
  - `finance_journal_entries`: 166; all 166 have `tenant_id IS NULL`.
  - The 100 `pos_sale_payment` journal rows each match a POS sale and its branch; all 100 source branches have a tenant.
  - The 66 `pos_manual_settlement` journal rows each match a settlement with a tenant; no conflicting tenant was found between the settlement and its linked sale branches.
  - `reseller_sales_orders`: 0; `customer_price_policies`: 0.
  - `inventory_stock_ledger`: 0; `finished_goods_movements`: 0; `production_batch_outputs`: 0.
  - `procurement_supplier_invoices`: 0; `procurement_supplier_payments`: 0.
  - `order_notification_outbox`: 0.
  - HR has 17 active job positions and 2 employee records.

These counts show schema presence in several domains but not completed live workflow integration. Historical Finance tenant attribution appears source-derivable for the inspected journal rows, but no historical backfill was performed. Prepare a deterministic dry-run mapping, validate row-by-row ownership and branch/tenant consistency, then obtain the required explicit Staging mutation confirmation before any repair.

## Domain acceptance status

No domain is certified complete solely from schema presence or static contracts. The following require authenticated runtime evidence and reconciliation before release:
- POS/payment/Finance: resolve the 7 paid POS sales without tender/receipt/journal and 3 paid payment records without settlement item; reconcile immutable receipt, tender, settlement, and ledger totals.
- Pricing/reseller: verify Owner policy publication/effective dates, immutable price snapshots, reseller catalog mapping, H-2 cutoff, approvals, and a complete reseller order E6.
- Inventory/Kitchen: prove Raw Material → WIP → Finished Goods, stock ledger movements, KDS production batch links, and POS consumption of Finished Goods only.
- Procurement: prove requisition → approval → PO → receiving → invoice three-way match → supplier settlement → inventory/Finance posting.
- Order Management: prove routing, capacity, idempotency, state transitions, cancellation/refund, and notification outbox delivery.
- HR/workforce: prove position-based workspace access, employee lifecycle, branch assignment, and action-level permission denial.
- All tenants: execute authenticated P01–P09 (and current required expanded probes) with no skipped/blocked probes represented as PASS.

## Required next sequence

1. Recover and review the three applied migration source gaps; identify the authoritative originating PR/commit for each.
2. Rebuild a current-HEAD migration source/history ledger; adjudicate the two source-only pricing/reseller migrations and the duplicate reseller migration history names.
3. Run disposable PostgreSQL/Supabase replay from the complete canonical source set, plus pgTAP/RLS/ACL and rollback checks.
4. Rebase/refresh PR #377, #372, #373, #374, and #378 individually onto the current Staging HEAD; do not merge a branch carrying unrelated historical commits.
5. Repair Finance/POS reconciliation with source-level evidence and explicit Staging-only mutation approval; no guessed tenant attribution or destructive fixture cleanup.
6. Execute authenticated P01–P09 and domain E2E transactions; capture database reconciliation as E6 evidence.
7. Merge domain PRs sequentially only after exact-head CI and dependency gates pass. Apply migrations to Staging only after source parity and replay pass. Production remains audit-only.

## Acceptance rule

A feature is DONE only when its UI, API/RPC, database entity/relations, RLS/ACL, tests, and runtime evidence are linked and verified. E6 requires an authenticated transaction plus matching database reconciliation. Static tests, a successful local replay, a deployed preview, or a green workflow with skipped jobs are not substitutes for E6.
