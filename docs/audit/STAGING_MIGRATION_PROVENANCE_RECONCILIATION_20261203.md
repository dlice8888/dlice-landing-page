# Supabase staging migration provenance reconciliation — 2026-12-03

## Scope and immutable boundary

- Repository: `dlice8888/dlice-landing-page`
- Source ref: `staging` at `e09fc33fe98c6e56da4e1783438264113334f5ac` (refreshed after PR #185 and PR #193 merges)
- Supabase target: `dlice-staging` (`higoadrzxnhzbbwhdbmh`)
- Applied inventory: 111 rows returned by Supabase migration history.
- Source inventory: 83 `supabase/migrations/*.sql` files on the exact staging tree (includes the Cashier access migration merged by PR #185).
- Production was not queried or changed.
- No migration was applied, repaired, deleted, bulk-applied, or fabricated by this audit.

## Reconciliation method

Three identifiers are kept separate:

1. **Source version**: the first 14 digits in the SQL filename.
2. **Applied version**: the version stored in Supabase migration history.
3. **Canonical name**: the filename/history name after stripping repeated leading 14-digit timestamp prefixes.

A canonical-name match with different source/applied versions is a *candidate provenance alias*, not proof that the SQL body is byte-identical or semantically equivalent. Supabase migration history returned version and name, not a source checksum or original commit SHA. Therefore no alias is promoted to proven source parity without SQL-body and live-schema verification.

## Inventory result

| Classification | Count | Meaning |
|---|---:|---|
| Exact source-version ↔ applied-version match | 73 | Version and canonical name match |
| Canonical-name match, version differs | 8 pairs | 8 source files and 8 applied rows represent candidate aliases; SQL equivalence remains unproven |
| Applied versions with no source-version match | 38 | 8 alias-side versions + 30 entries with no canonical source match |
| Source versions with no applied-version match | 10 | 8 alias-side versions + 2 files with no canonical applied-history match |
| **Total source files** | **83** | 73 exact + 8 alias candidates + 2 source-only |
| **Total applied rows** | **111** | 73 exact + 8 alias candidates + 30 database-only |

At the earlier 82-file snapshot, the inventory was 9 source-side unmatched versions and 38 applied-side unmatched versions (47 unpaired entries). After PR #185 added the Cashier migration to `staging`, the current exact-ref inventory is 83 source files: 10 source-side unmatched versions and 38 applied-side unmatched versions (48 unpaired entries). This one-entry increase is accounted for by `20261203140000_tenant_cashier_membership_access_atomic.sql`, which is source-only and not yet applied to staging. The 8 alias pairs remain 16 unmatched version entries but are not 16 missing features.

## Eight candidate version aliases

| Current source file | Applied version | Applied history name |
|---|---|---|
| `20261128102000_executive_approval_center.sql` | `20261129104739` | `20261128102000_executive_approval_center` |
| `20261128101500_executive_sales_monitor.sql` | `20261129104905` | `20261128101500_executive_sales_monitor` |
| `20261128103000_pos_shift_cash_workflow.sql` | `20261129104908` | `20261128103000_pos_shift_cash_workflow` |
| `20261128103500_order_state_transition_atomic.sql` | `20261129104911` | `20261128103500_order_state_transition_atomic` |
| `20261128104000_pos_sale_fulfillment_types.sql` | `20261129104914` | `20261128104000_pos_sale_fulfillment_types` |
| `20261129050000_menu_recipe_workflows.sql` | `20261129104916` | `20261129050000_menu_recipe_workflows` |
| `20261129051000_kitchen_production_workflows.sql` | `20261129104919` | `20261129051000_kitchen_production_workflows` |
| `20261130120000_crm_customer_segmentation_atomic.sql` | `20261129190914` | `crm_customer_segmentation_atomic` |

These are canonical-name candidates only. The source timestamp must not be inserted into migration history or rewritten to make the inventories look equal.

## Thirty applied rows without a current staging source match

| Applied version | Applied history name |
|---|---|
| `20261129104922` | `20261129100000_order_management_workflows` |
| `20261129104925` | `20261129153000_refund_request_atomic` |
| `20261129144343` | `tenant_account_type_hq_authority` |
| `20261129144700` | `tenant_account_type_actor_fk_index` |
| `20261129145201` | `pos_payment_intent_midtrans_event_atomic` |
| `20261129145243` | `pos_midtrans_event_guard_and_receipt_snapshot_fix` |
| `20261129145439` | `pos_reseller_manual_approval_and_tender_atomic` |
| `20261129145823` | `pos_midtrans_duplicate_success_guard` |
| `20261129150019` | `pos_payment_ledger_fk_indexes` |
| `20261129150426` | `pos_manual_proof_object_validation` |
| `20261129150921` | `pos_midtrans_settlement_finance_reconciliation` |
| `20261129151238` | `pos_refund_void_compensation_atomic` |
| `20261129151338` | `pos_refund_ledger_immutability_and_limits` |
| `20261129151410` | `pos_payment_success_dispatch_kds` |
| `20261129151614` | `pos_refund_requires_verified_tender` |
| `20261129152426` | `pos_midtrans_snap_transaction_persistence` |
| `20261129152910` | `pos_refund_approval_version_and_claim_context` |
| `20261129153253` | `pos_reseller_hq_payment_instructions` |
| `20261129153402` | `pos_reseller_payment_instruction_vault_publish` |
| `20261129163650` | `pos_manual_approval_atomic_tender_finalize` |
| `20261129165134` | `pos_unified_manual_midtrans_settlement_reconciliation` |
| `20261129165214` | `pos_settlement_actor_authorization_null_guard` |
| `20261129171431` | `pos_cash_tender_receipt_finance_finalization` |
| `20261129171529` | `kds_ticket_item_tenant_scope` |
| `20261129172109` | `admin_profile_audited_security_definer_owner_guard` |
| `20261129172425` | `20261130102000_pos_cash_tender_receipt_finance_finalization` |
| `20261129172429` | `20261130102500_kds_ticket_item_tenant_scope` |
| `20261129172431` | `20261130103000_admin_profile_audited_security_definer_owner_guard` |
| `20261129172434` | `20261130110000_tenant_invite_auth_lookup_security_definer` |
| `20261129191152` | `pos_midtrans_snap_v4_redirect_allowlist` |

"Database-only" here means absent from the current `staging` source tree under its canonical migration name. It does not assert that the source never existed in another branch, PR, commit, or archived artifact. Recover historical source/provenance before any schema repair decision.

## Two source files without an applied history match

- `20261129133000_pos_single_cash_tender_allocation.sql`
- `20261203140000_tenant_cashier_membership_access_atomic.sql` (added by PR #185; not applied to shared staging)

This is not authorization to apply it. First compare its SQL against later applied migrations, the current `pos_sale_tenders` data model, and the live `erp_create_pos_sale_idempotent` definition. The current staging database already has the tender table; table existence alone does not prove that this file's complete behavior is absent.

## Follow-up reconciliation actions

1. Recover the original source commits/PRs for the 30 applied-only history rows; record exact commit SHA and file blob SHA where found.
2. For each of the 8 alias candidates, compare source SQL with historical PR/commit content and live database object definitions. Do not rewrite `supabase_migrations.schema_migrations`.
3. For both source-only files, determine whether their behavior is superseded or embedded in later applied SQL. The Cashier RPC is confirmed absent from live staging; the POS tender behavior is also absent from the installed sale RPC. Do not apply either migration solely because its version is missing.
4. Compare live schema, function definitions, triggers, constraints, indexes, RLS and grants against the reconciled source set.
5. Maintain this inventory as an evidence artifact; update it only from fresh exact-ref GitHub and staging queries.

## Current acceptance status

- Current exact-ref migration inventory: **verified** (83 source, 111 applied; staging SHA `e09fc33fe98c6e56da4e1783438264113334f5ac`).
- Exact-version pairing: **verified** (73).
- Canonical-name alias candidates: **identified** (8 pairs; body equivalence **not yet proven**).
- Applied-version unmatched: **38** (8 alias versions + 30 database-only provenance entries).
- Source-version unmatched: **10** (8 alias versions + 2 source-only files).
- Full schema/object parity: **not yet proven**.
- Shared staging or production migration changes: **none**.


## Live staging advisory snapshot (2026-12-03 00:21 UTC)

Read-only Supabase advisors on `dlice-staging` returned:

| Advisor | Findings | Interpretation |
|---|---:|---|
| RLS enabled, no policy | 1 INFO | `public.products`; verify intended deny-all access and grants, do not add a permissive policy just to silence the lint |
| Leaked password protection disabled | 1 WARN | Auth security setting; requires a separate authorized Auth configuration change |
| Unindexed foreign keys | 313 INFO | Requires per-constraint/index coverage review and query-plan/workload validation; do not bulk-create indexes |
| Unused indexes | 137 INFO | Low/zero usage is not proof of redundancy on a low-traffic staging system; review query plans and constraints before removal |

The largest unindexed-FK table counts in the advisor response include `hr_payroll_runs` (7), `hr_payroll_payment_batches` (6), `delivery_dispatches` (5), `hr_employee_records` (5), and `kitchen_sla_policies` (5). This is a fresh staging snapshot, not a production finding and not a completed load test.

These findings do not change the migration inventory classifications above. No RLS policy, Auth setting, index, or schema object was changed by the advisor inspection.


## Current staging operational baseline (read-only, 2026-12-03)

| Measure | Observed |
|---|---:|
| Tenants | 3 |
| Branch records | 156 |
| Active branches | 6 |
| Active tenant memberships | 55 |
| Active branch assignments | 29 |
| POS sale tender rows | 80 |
| POS cash movement rows | 0 |
| Cash reconciliation snapshots | 0 |
| Shift close snapshots | 4 |
| Duplicate reconciliation shift groups | 0 |

These counts are a staging data snapshot only. The 156 branch records do not prove 150-branch concurrency or load acceptance; only 6 branches are currently marked active. POS E6 is not complete in shared staging: there are no persisted cash reconciliation snapshots or cash movement rows at this checkpoint. The four close snapshots do not substitute for cash reconciliation evidence.


## Source-only cash tender migration: live behavior check

One of the two source-only files is `20261129133000_pos_single_cash_tender_allocation.sql`. Its body replaces `public.erp_create_pos_sale_idempotent(...)` and, for cash payment, inserts the final post-modifier sale total into `public.pos_sale_tenders`.

A read-only `pg_get_functiondef` inspection on shared staging showed that the currently installed `erp_create_pos_sale_idempotent` definition did **not** contain the `INSERT INTO public.pos_sale_tenders` block. This is a concrete behavioral schema drift, not merely a filename mismatch.

PR #194 carries a narrower forward-only correction at `20261203123000_pos_cash_tender_allocation_forward_fix.sql` (current candidate head `e57d3ba603d4f577bff2d9e403e2a3a812dad45c`). It edits only the missing cash-tender block in the currently installed function, preserves the later function body, checks for an existing block, and adds a unique-key conflict guard. Its disposable pgTAP suite checks that the final function definition contains the cash tender write. This is the preferred repair candidate over replaying the older full function replacement.

**Current state:** forward fix is in unmerged PR #194. Its disposable replay and full CI are still running after correcting a fixture anchor mismatch; it has not been applied to shared staging. Until PR #194 passes its exact-head gates and the staging-only migration is separately explicitly approved/applied, cash tender ledger parity remains a staging GAP.

## Historical source recovery attempt

The GitHub commit-history endpoint was queried for the first five canonical database-only migration filenames (order management, refund request, tenant account type authority, tenant actor FK index, and Midtrans payment intent). No commits were returned for those exact current-repository paths. This is not proof that no historical source exists: files may have used different timestamps/names, been introduced through generated SQL, or existed in a different repository/ref. These five remain provenance-unresolved; do not fabricate replacement files.


## Cross-domain schema and RPC baseline (read-only staging)

All tables listed below have RLS enabled. Row estimates are PostgreSQL statistics, not exact business counts or proof of workflow execution.

| Domain | Tables | RLS tables | Forced RLS | Estimated rows |
|---|---:|---:|---:|---:|
| Order | 13 | 13 | 9 | 68 |
| Menu / Recipe | 6 recipe tables | 6 | 4 | 2 |
| Kitchen | 9 | 9 | 7 | 174 |
| Inventory | 4 | 4 | 2 | 2 |
| Procurement | 3 | 3 | 0 | 0 |
| CRM / Loyalty | 20 | 20 | 3 | 0 |
| HR / Workforce | 17 | 17 | 0 | 0 |
| Delivery | 8 | 8 | 0 | 0 |
| Franchise | 8 | 8 | 0 | 0 |
| BI / Analytics | 5 | 5 | 0 | 0 |
| SaaS | 7 | 7 | 0 | 0 |
| Executive | 12 | 12 | 7 | 13 |
| POS | 21 | 21 | 5 | 1,039 |
| Production | 9 | 9 | 7 | 0 |

The database has existing workflow RPCs, so the next work should extend these rather than create parallel entities:
- CRM: 22 RPCs (loyalty ledger, consent/campaign, voucher, segmentation, financial close projection).
- HR: 26 RPCs (employee lifecycle, attendance, leave, scheduling, timesheet, payroll and finance posting/reconciliation).
- Delivery: 15 RPCs (quote, dispatch, provider event, proof-of-delivery, cost reconciliation, outbox).
- Franchise: 13 RPCs (application, due diligence, agreement version/signature, opening gates, royalty statement).
- BI: 7 RPCs (source watermarks, lineage, snapshots, reconciliation run/review).
- SaaS: 10 RPCs (entitlements, subscription, usage, invoice, payment, offboarding).
- Executive: 5 RPCs (branch ranking, sales monitor snapshot, alert transition/verification).
- Procurement: 3 RPCs (supplier link approval, supplier invoice match and approval).

**Acceptance interpretation:** schema and RPC presence are E2 evidence only. The zero estimated rows in CRM, HR, Delivery, Franchise, BI, SaaS and Procurement indicate that authenticated end-to-end workflows and transaction-to-Finance reconciliation are not yet evidenced in staging. Do not mark those domains complete from table/RPC presence. The 13 Executive estimated rows also do not establish source-backed KPI correctness or branch drill-down. RLS being enabled is not by itself proof of tenant/branch isolation; the role-specific two-tenant tests remain required.


## Procurement–Finance live evidence and integration gap (read-only, 2026-12-03)

Exact staging row counts at the refreshed checkpoint:

| Entity | Rows |
|---|---:|
| Supplier tenant links | 0 |
| Purchase requisitions | 0 |
| Purchase orders | 0 |
| Purchase receipts / GRN | 0 |
| Supplier invoices | 0 |
| Invoice match lines | 0 |
| Fiscal periods | 0 |
| Finance journal entries (all sources) | 128 |

The schema contains requisition create/transition, PO receiving, supplier-link approval, supplier-invoice three-way match, and independent invoice approval RPCs. The current Edge Function exposes invoice list/match/approve actions, but no procurement invoice posting-to-AP, supplier payment, or procurement payment-to-journal action was found. The current 128 journal entries are POS sources; no procurement AP/payment source was present in the source-type inventory. There are no fiscal-period rows and no observed Accounts Payable account usage in the current journal sample.

**Acceptance:** Procurement–Finance is not E6. The existing requisition → PO → GRN → invoice match → independent approval pieces are schema/RPC-level only and have no staging business rows. AP posting and supplier payment are missing integration steps. Do not fabricate payment or journal rows. Before posting implementation, Finance must define the tenant/account mapping for inventory or expense debit, input-tax treatment, AP liability, and settlement cash/bank account; the code must use that explicit mapping and an open fiscal period rather than hardcoding an assumed chart of accounts.
