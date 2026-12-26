# Four source-only migrations — dependency and safety audit

Date: 2026-11-30  
Project inspected: staging `higoadrzxnhzbbwhdbmh` (read-only)  
Branch: `feat/hq-manual-payment-pos-20261130`  
Status: **SOURCE REVIEW IN PROGRESS — NOT APPLIED TO STAGING**

## Staging inventory

The migration-history reconciliation has 112 source files, 111 staging history rows, 94 exact version matches, 17 SQL-content aliases over 14 unique source files, four source-only migrations and zero unmatched staging-only versions.

The four source-only files are reviewed in repository timestamp order below. Catalog/ACL checks are read-only. No staging schema or data was changed.

## Migration-by-migration dependency review

### 1. `20261129133000_pos_single_cash_tender_allocation.sql`

Changes `public.erp_create_pos_sale_idempotent(...)`.

Dependencies:
- `pos_idempotency_requests`, `pos_sales`, `pos_sale_items`, `pos_shifts`.
- Product modifier tables and recipe/substitution tables.
- `branch_inventory`, `stock_movements`, kitchen ticket and ticket item tables.
- Existing `erp_create_pos_sale` routine and extension digest/advisory lock functions.
- Caller `pos_create_order_with_fulfillment_atomic` and its single tender call to `pos_record_tender_atomic`.

**Hazard found and source corrected:** original migration body inserted a cash tender directly, while the caller also allocates tender via `pos_record_tender_atomic`. That creates a duplicate-tender interval if staging receives traffic between this migration and `20261130121103`. The source was changed to remove the direct tender insert while retaining the post-modifier cash-drawer delta. A regression contract now asserts no direct tender insert in either migration and that tender allocation remains on the atomic RPC path.

Before staging: replay all four migrations on a clean disposable database and test one cash sale with modifiers, one idempotent retry, drawer delta exactly once, tender count exactly one, tender sum exactly sale total.

### 2. `20261130121101_pos_hq_manual_payment_cross_tenant.sql`

Changes:
- `enforce_pos_tenant_payment_policy` trigger function.
- `pos_create_order_with_fulfillment_atomic`.
- Manual proof submission, decision, tender and settlement routines.
- Removes `pos_create_payment_intent_atomic` and `pos_attach_midtrans_snap_atomic` after preserving historical provider tables/events and `pos_apply_provider_event_atomic`.

Dependencies:
- `branches`, `tenants`, `payment_settings`, `storage.objects`.
- Existing manual payment submission/decision, POS sale/tender/receipt, Finance journal, settlement and audit relations.
- `pos_actor_can_access_branch`, `pos_record_tender_atomic`, active Owner or active/date-valid HQ Finance authority.
- Existing `midtrans-pos-webhook` remains required for authenticated historic provider events.

**Hard deployment dependency:** active staging `pos-midtrans-payment` v9 still calls both RPCs that this migration drops. The new repository retirement handler is in `supabase/functions/pos-midtrans-payment/index.ts` and has Deno type-check/unit tests wired into quality checks. It is not deployed. Retire the creation endpoint first in the approved staging window; keep webhook ACTIVE and verify a signed historical event can still be applied before and after the database migration. Do not drop historical tables, webhook applier, or event evidence.

### 3. `20261130121102_harden_owner_branch_assignment_json_boolean.sql`

Changes `dlice_save_branch_assignment_audited`.

Dependencies:
- `auth.users.raw_app_meta_data`, `admin_profiles`, `branches`, `tenants`.
- `job_positions`, `tenant_memberships`, `branch_assignments`, `admin_audit_logs`.
- Function remains SECURITY DEFINER, empty search_path, revoked from PUBLIC/anon/authenticated and granted only to service_role.

Acceptance: only an active Owner profile with JSON boolean `platform_owner=true` may call the service-role RPC; string `"true"` must fail. Verify tenant membership and target staff restrictions remain intact. Do not edit Auth metadata with SQL.

### 4. `20261130121103_pos_cash_tender_single_atomic_finalize.sql`

Replaces `erp_create_pos_sale_idempotent(...)` with final cash behavior:
- Modifiers and discounts determine final sale total.
- Cash drawer expected amount receives only the post-modifier delta.
- Tender allocation is performed once by `pos_create_order_with_fulfillment_atomic` through `pos_record_tender_atomic`.
- Recipe stock movement and KDS item snapshots remain in the same transaction.

Dependencies are the same POS/recipe/inventory/KDS relations as migration 1 plus the atomic tender function. It intentionally removes the direct `pos_sale_tenders` insert. Migration 1 was corrected to avoid an unsafe intermediate state; migration 3 retains a defensive regression contract.

## Read-only staging preflight findings

- `pos_create_payment_intent_atomic` and `pos_attach_midtrans_snap_atomic` still exist on staging and are service_role-only; anon/authenticated EXECUTE is false.
- `dlice_save_branch_assignment_audited` is SECURITY DEFINER with empty search_path; anon/authenticated EXECUTE is false; service_role EXECUTE is true.
- `pos_create_order_with_fulfillment_atomic`, `pos_record_tender_atomic`, and `pos_decide_manual_payment_atomic` are present; anon/authenticated EXECUTE is false; service_role EXECUTE is true.
- Bank transfer and QRIS settings are both disabled. QRIS path is null.
- Active, date-valid HQ Finance assignment count is zero.
- Existing pending Midtrans ledger: 22 pending sales (Rp1,320,000), comprising 18 intents (8 with Snap metadata, 10 without) and four orphan sales. All 22 have zero verified provider events, tenders and Finance journals.
- Two paid Midtrans sales have one verified/applied provider event, one tender equal to sale total, and one Finance journal each. No provider settlement row is recorded.

These configuration findings block authenticated HQ manual payment acceptance. Do not enable payment settings or fabricate an HQ Finance assignment as part of migration preflight.

## Staging execution prerequisites

1. Obtain and archive authoritative Midtrans merchant/status export for each of the 18 provider order IDs, plus QA/bank evidence for four orphan sales and payout evidence for the two paid sales.
2. Approve and deploy the retirement handler to staging with `verify_jwt=true` and the exact existing `DLICE_ALLOWED_ORIGINS`; test POST returns 410 and unknown Origin fails closed.
3. Verify `midtrans-pos-webhook` remains active and passes signed historical-event replay.
4. Confirm clean disposable replay and all exact-head workflows after the cash migration source correction.
5. Review backup/PITR and exact project ref; obtain separate explicit staging execution approval.
6. Apply the four migrations in repository order in one controlled window with application writes paused or otherwise proven safe across intermediate migration commits.
7. Verify schema, function definitions, ACL, SECURITY DEFINER/search_path, triggers, RLS/policies, indexes, constraints and all transaction ledgers against the disposable baseline.
8. Run authenticated Standard/Reseller A/B positive and negative tests before enabling HQ bank transfer or QRIS.

## Non-authorizations

This audit does not authorize migration push, history repair, Edge deployment, Midtrans transaction mutation, payment-setting changes, user/Owner assignment changes, PR merge, release flag changes, or production operations.

 
## 2026-12-27 canonical ownership and source status addendum

This section supersedes the historical November 30 inventory above; it does not alter the historical evidence.

- `20261129133000_pos_single_cash_tender_allocation.sql` is now an applied Staging migration. The active source is byte-identical to the applied Staging baseline; the corrected same-version draft is preserved only in the migration-source archive.
- Domain 02 POS & Checkout PR #452 owns three new forward migrations: `20261129180000_pos_atomic_receipt_persistence.sql`, `20261130121101_pos_hq_manual_payment_cross_tenant.sql`, and `20261130121103_pos_cash_tender_single_atomic_finalize.sql`.
- Domain 18 Quality / Security PR #306 owns `20261130121102_harden_owner_branch_assignment_json_boolean.sql`; it is not part of the POS PR.
- The three POS migrations and the Owner branch-assignment migration are not yet applied to hosted Staging. They require exact-head disposable replay and explicit staging approval. The current Staging source/remote baseline is 182/180 with only `20261223160000` and `20261224120000` pending.
- Midtrans intent/Snap creation remains retired; the verified historical webhook path remains service-role-only.
