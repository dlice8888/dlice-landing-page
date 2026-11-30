# POS–Finance: HQ bank transfer and static QRIS

## Decision and source of truth
POS checkout supports cash, HQ bank transfer and HQ static QRIS. The official account and QRIS asset are read from global `public.payment_settings` rows managed by Platform Owner. Tenant-local `reseller_payment_instructions` are not payment destinations for POS.

The new source and database migration remove the Standard-vs-Reseller restriction. The database independently enforces that only active global HQ payment settings can be used. Every sale remains pending until proof review is approved.

## Payment lifecycle
1. Cashier creates a server-priced sale/order. POS resolves active global HQ bank-transfer or QRIS settings and returns official instructions.
2. Sale remains pending. Displaying instructions does not allocate a tender, issue a paid receipt or post Finance.
3. Customer transfers funds or scans static HQ QRIS and submits reference plus proof image.
4. `erp-submit-pos-manual-payment` uploads proof into `dlice-payment-proofs` under tenant/branch/sale path and calls `pos_submit_manual_payment_atomic`. Database checks service-role execution, actor branch access, proof object existence, exact tenant/branch/sale/method/amount and idempotency.
5. HQ Finance reviews the signed proof URL. The submitter cannot approve their own submission. HQ authority is established by either:
   - active `admin_profiles.role='owner'` plus `auth.users.raw_app_meta_data.platform_owner` as JSON boolean `true`; or
   - active `branch_assignments` whose `job_positions.is_head_office=true`, `job_positions.is_active=true`, and `default_permissions` contains `finance`, with an active `admin_profiles` record whose permissions also include `finance`.
   Tenant/branch Finance roles cannot approve global POS proof submissions or reconcile HQ settlements. Those actions require Platform Owner or active HQ Finance.
6. `erp-decide-pos-manual-payment` calls `pos_decide_manual_payment_atomic`. Approval atomically records the decision, allocates the manual tender, marks the sale paid, creates immutable receipt, posts POS Finance journal and writes audit. Rejection records reason and leaves the sale pending.
7. HQ Finance loads active/trial tenant choices, creates a tenant-bound bank/QRIS settlement through `pos_create_settlement_atomic` (which computes net and writes the creation audit) using the actual received amount from the bank statement or QRIS report, then matches POS sale IDs through `pos_reconcile_settlement_atomic`. The Edge adapter derives `tenant_id` from the persisted settlement row; callers cannot select another tenant during matching. Each POS sale must be paid, belong to that tenant, use the same payment method and amount, and have an approved manual tender. Settlement requires exact gross, fee, net and received amounts; variances are disputed. The Finance journal and audit entries are written only by the atomic reconciliation RPC. Cash drawer reconciliation remains separate.

## Migration
`supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql`

The migration `20261130121101_pos_hq_manual_payment_cross_tenant.sql`:
- removes Reseller-only guards from `pos_create_order_with_fulfillment_atomic`, `pos_submit_manual_payment_atomic`, `pos_record_tender_atomic` and `pos_reconcile_settlement_atomic`;
- blocks new Midtrans POS checkout in the authoritative order RPC and sale-insert policy trigger;
- requires enabled global HQ bank-transfer settings or an enabled QRIS setting with an existing object in `dlice-payment-assets`;
- adds Platform Owner JSON-boolean authorization and global head-office Finance authorization to manual approval and settlement reconciliation;
- adds `pos_create_settlement_atomic`, which validates active tenant/HQ authority, permits only bank transfer/QRIS, computes net from gross minus fee, requires actual received funds, and writes an audit event;
- preserves service-role-only execution, actor branch checks, proof path validation, idempotency, reviewer != submitter, exact amount, immutable receipt, Finance journal and audit;
- drops the obsolete `pos_create_payment_intent_atomic` and `pos_attach_midtrans_snap_atomic` RPCs, preventing new Snap intents or redirect creation.


A companion hardening migration, `20261130121102_harden_owner_branch_assignment_json_boolean.sql`, ensures the Owner-managed head-office assignment RPC itself requires an active Owner profile and JSON boolean `platform_owner=true`. It does not accept the string `"true"`.

A finalization migration, `20261130121103_pos_cash_tender_single_atomic_finalize.sql`, removes the historical direct cash-tender insert from `erp_create_pos_sale_idempotent`. The sale builder retains the shift expected-cash adjustment, while `pos_create_order_with_fulfillment_atomic` allocates the tender exactly once through `pos_record_tender_atomic`.

## Legacy Midtrans retention policy
Read-only staging inventory:
- `pos_payment_intents`: 20 rows — 18 pending (Rp1.080.000) and 2 paid (Rp120.000).
- `pos_provider_events`: 2 verified capture events (Rp120.000).
- `pos_sales`: 24 Midtrans sales — 22 pending (Rp1.320.000) and 2 paid (Rp120.000).
- Of the 22 pending sales, 18 have a pending intent; 4 are orphan pending sales with no payment intent (Rp240.000).
- `pos_sale_tenders`: 2 historic Midtrans tenders (Rp120.000).
- `payment_settlements`: no Midtrans settlement rows.

The source migration drops new payment-intent creation and Snap attachment RPCs, blocks Midtrans on new POS checkout/sale insertion, and removes Midtrans from the new checkout UI. The provider-event applier remains service-role-only so the 18 already-issued pending intents can still accept verified late callbacks. The 4 orphan pending sales cannot be resolved through that callback path and require separate bank/provider evidence and an audited manual decision. Paid sale/tender rows remain immutable financial history.

**Full Midtrans object removal is not safe yet.** The intent/event tables, provider-event applier, Midtrans-aware void/refund logic, and historical `midtrans` check-constraint values must remain until all 22 pending sales are resolved and paid history is archived/retained under an approved schema. The two payment-intent creation/Snap RPCs are removed by source migration; the remaining runtime objects are deliberately retained as a bounded legacy-resolution path, not as a checkout capability. Do not drop or rewrite pending rows, and do not remove historical tender/payment-method values merely to make the schema appear Midtrans-free.

The existing settlement RPC retains a verification path for historic Midtrans settlements, but the new Finance adapter only exposes tenant-bound POS reconciliation and does not create new Midtrans settlements. The HQ settlement UI now requires a tenant, an actual received amount, and POS sale IDs (`pos_sale_id`); the legacy generic payment-record matching path is not used for POS. This is deliberate data-retention behavior, not a new Midtrans checkout capability.

## Security boundaries
- `pos_manual_payment_submissions`, `pos_manual_payment_decisions` and internal tender idempotency ledgers remain RLS-enabled and inaccessible to direct anon/authenticated table access.
- All atomic mutation RPCs continue to require `auth.jwt()->>'role'='service_role'`.
- Cashier submit still requires `pos_actor_can_access_branch`.
- Global HQ Finance requires an active `admin_profiles` record with explicit `finance` permission and an active, date-valid Head Office job assignment whose active position explicitly grants `finance`. A branch Finance role or tenant membership alone is insufficient.
- The six global HQ payment/settlement actions are narrow exceptions to the tenant-isolation pre-release gate; each independently verifies Platform Owner or HQ Finance before global reads/writes. This does not release other tenant-sensitive ERP actions.
- Platform Owner requires active owner profile plus JSON boolean app_metadata claim; string `"true"` is not accepted.
- No client-side service-role key, Midtrans secret or provider credential is introduced.


Read-only staging authorization inventory: one active Platform Owner has the strict JSON boolean claim; there are currently zero active Head Office Finance assignments. The existing active Head Office job positions `finance_clerk` (Finance Admin) and `finance_controller` are available, but have no active assignments. Until the Owner assigns an authorized Finance user to one of those positions, the global approval path is usable by Platform Owner only. Read-only payment-settings inventory: both `bank_transfer` and `dlice_qris` are currently disabled, and the QRIS Storage object is absent. Do not enable either method until HQ supplies and verifies its official bank destination and QRIS asset.

## Migration history parity warning

Read-only comparison of the current staging migration history with the PR source tree shows version drift and incomplete source/history parity. This is not safe to repair by blindly running `db push`.

- Current source tree: 110 SQL migration files.
- Staging history: 111 recorded migration rows.
- Exact timestamp/version matches: 92.
- Source migrations without an exact staging version: 18.
- Staging-only version rows: 19.
- Several source files have multiple name-similar remote candidates. Name similarity is not proof that the applied SQL is byte-for-byte or semantically equivalent.

### Source migrations with name-similar staging history

| Source migration | Staging history candidate(s) |
|---|---|
| `20261128101500_executive_sales_monitor.sql` | `20261129104905` |
| `20261128102000_executive_approval_center.sql` | `20261129104739` |
| `20261128103000_pos_shift_cash_workflow.sql` | `20261129104908` |
| `20261128103500_order_state_transition_atomic.sql` | `20261129104911` |
| `20261128104000_pos_sale_fulfillment_types.sql` | `20261129104914` |
| `20261129050000_menu_recipe_workflows.sql` | `20261129104916` |
| `20261129051000_kitchen_production_workflows.sql` | `20261129104919` |
| `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` | `20261129163650` |
| `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` | `20261129171431`, `20261129172425` |
| `20261130102500_kds_ticket_item_tenant_scope.sql` | `20261129171529`, `20261129172429` |
| `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` | `20261129172109`, `20261129172431` |
| `20261130110000_tenant_invite_auth_lookup_security_definer.sql` | `20261129172434` |
| `20261130120000_crm_customer_segmentation_atomic.sql` | `20261129190914` |
| `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` | `20261129191152` |

### Unmatched history and source migrations

- `20261129133000_pos_single_cash_tender_allocation.sql` has no name-similar staging history candidate. Its legacy implementation inserted cash tender directly in the sale builder; migration `20261130121103` now replaces that implementation so the order finalizer allocates cash exactly once. Do not mark this old migration applied or run it in isolation.
- Staging-only history rows `20261129104922` (`20261129100000_order_management_workflows`) and `20261129104925` (`20261129153000_refund_request_atomic`) have no corresponding current source file in this branch. Their source SQL must be recovered and reviewed before history cleanup.
- New source migrations `20261130121101` (cross-tenant HQ manual payment), `20261130121102` (strict Owner metadata for assignment), and `20261130121103` (single cash tender finalization) are not in staging history.

### Staging schema evidence

Read-only staging function definitions still contain the Reseller-only checks in `enforce_pos_tenant_payment_policy`, `pos_create_order_with_fulfillment_atomic`, `pos_submit_manual_payment_atomic`, and `pos_record_tender_atomic`. The staged definitions do not yet contain the new HQ global policy. The staging `erp_create_pos_sale_idempotent` currently has no direct tender insert, while the historical source migration `20261129133000` does; migration `20261130121103` makes disposable replay converge on the single-allocation design. These findings prove staging has not yet received the PR's cross-tenant migration.

### Safe migration-repair sequence

1. Recover the two staging-only source migrations and review all duplicate name-similar aliases against current schema/function definitions and their original commits.
2. Decide one canonical history version for each duplicated source migration. Do not mark multiple candidates equivalent merely because their names overlap.
3. Resolve the unmatched `20261129133000` semantics using the reviewed finalizer sequence; retain `20261130121103` after the historical migration so replay cannot double-allocate cash.
4. Prepare a version-by-version repair manifest (candidate version -> applied/reverted decision -> evidence) and run it against a disposable copy first.
5. Only after review and explicit staging approval, repair staging migration history and apply `20261130121101`–`20261130121103` in order. No migration-history repair or staging write has been executed by this PR.

Do not run `db push` while this reconciliation remains open. A clean disposable replay is useful source evidence but does not prove remote history parity.

## Six-gate acceptance
1. Source/UI: manual selector, HQ instructions, proof upload, HQ approval queue and rejection reason.
2. Migration/database: all-tenant HQ configuration ownership, manual submissions, approval records, tender constraints and Finance linkage.
3. Auth/RLS: cashier submit only; HQ Finance approve/reject; submitter cannot approve own submission; tenant/branch isolation.
4. Automated tests: policy, idempotency, duplicate submission, rejection, wrong amount, wrong branch, duplicate approval, immutable receipt and Finance posting.
5. Authenticated E2E: Standard and Reseller cashier → proof → HQ Finance decision → POS paid state.
6. Reconciliation/audit: bank/QRIS statement → approved tender → immutable receipt → balanced Finance journal → audit trail.

A green contract workflow is source/test evidence only. It is not migration replay, authenticated RLS/E2E, actual bank/QRIS settlement evidence or Finance E6. Do not mark DONE until all six gates have exact evidence for the same commit and staging run.


## Updated migration reconciliation addendum — 2026-11-30

This addendum supersedes the older migration-parity counts and the earlier statement that the two staging-only source migrations were unrecovered. The authoritative version-by-version register is `docs/audits/STAGING_MIGRATION_RECONCILIATION_20261130.md`.

### Recovered applied sources

Both original SQL files were recovered byte-for-byte from historical branch `feat/executive-pos-order-workflows-20261128` and restored to this PR branch:

- `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql` — Git blob `75f93d1919da5a23e9b153780f62e80ca64668d2`.
- `supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql` — Git blob `3bc9c0edae7dc056f0f6f85d288d0467c20e233b`.

They are original sources, not reconstructions from current catalog state or the Order Management design draft.

### Updated inventory

- Source migrations: **112**
- Staging history rows: **111**
- Exact version matches: **94**
- Source-only versions: **18**
- Staging-only versions: **17**

Name/timestamp aliases remain unverified until full SQL/schema/ACL/RLS comparison is completed. No remote history repair or staging migration is authorized by this addendum.

### Disposable replay evidence

Disposable local Supabase replay passed on source/test commit `08bd04756c7e138b11fb1ebc89361b94bc0ba0c3`: all 112 repository migrations applied and all 21 pgTAP SQL test files completed successfully. This proves disposable replay only, not remote staging parity or authenticated staging acceptance.

The later PR workflow attempt associated with source head `b85d4a22a1fca8e1e92e14da4caca2afde7e73ab` had a stale manifest-contract assertion failure and a cancelled migration replay. The contract assertion has since been corrected in follow-up test-only commits; a fresh exact-head CI/replay result is still required.

### Staging authorization and legacy Midtrans disposition

Staging has not received migrations `20261130121101`–`20261130121103`; the existing Reseller-only POS guards therefore remain. There are zero active HQ Finance assignments, global bank-transfer and QRIS settings are disabled, and the QRIS asset is absent. Do not claim cross-tenant HQ acceptance until the source migration is applied through the separately approved staging sequence and authenticated tenant A/B tests pass.

Legacy Midtrans records remain intentionally retained: 22 pending sales (18 with pending intents and 4 orphan sales), 2 paid sales/tenders, 2 verified capture events, and no Midtrans settlement rows. The remaining intent/event tables and service-role event applier must not be dropped, and historical tender values must not be rewritten, until pending transactions receive evidence-backed disposition and paid history is archived/retained safely.

No staging writes, migration-history edits, Edge deployments, production changes, merge, or release-gate changes were performed.