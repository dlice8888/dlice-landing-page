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
   Existing tenant/branch finance roles remain scoped to their tenant/branch.
6. `erp-decide-pos-manual-payment` calls `pos_decide_manual_payment_atomic`. Approval atomically records the decision, allocates the manual tender, marks the sale paid, creates immutable receipt, posts POS Finance journal and writes audit. Rejection records reason and leaves the sale pending.
7. HQ Finance reconciles bank statement / QRIS settlement against approved manual tenders. Settlement requires exact gross, fee, net and received amounts; variances are disputed. Cash drawer reconciliation remains separate.

## Migration
`supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql`

The migration `20261130121101_pos_hq_manual_payment_cross_tenant.sql`:
- removes Reseller-only guards from `pos_create_order_with_fulfillment_atomic`, `pos_submit_manual_payment_atomic`, `pos_record_tender_atomic` and `pos_reconcile_settlement_atomic`;
- blocks new Midtrans POS checkout in the authoritative order RPC and sale-insert policy trigger;
- requires enabled global HQ bank-transfer settings or an enabled QRIS setting with an existing object in `dlice-payment-assets`;
- adds Platform Owner JSON-boolean authorization and global head-office Finance authorization to manual approval and settlement reconciliation;
- preserves service-role-only execution, actor branch checks, proof path validation, idempotency, reviewer != submitter, exact amount, immutable receipt, Finance journal and audit;
- drops the obsolete `pos_create_payment_intent_atomic` and `pos_attach_midtrans_snap_atomic` RPCs, preventing new Snap intents or redirect creation.


A companion hardening migration, `20261130121102_harden_owner_branch_assignment_json_boolean.sql`, ensures the Owner-managed head-office assignment RPC itself requires an active Owner profile and JSON boolean `platform_owner=true`. It does not accept the string `"true"`.

## Legacy Midtrans retention policy
Staging currently contains 20 `pos_payment_intents`, 2 `pos_provider_events`, 24 historical Midtrans sales and 2 Midtrans tenders. These are retained as historical financial/audit records; no historical rows or sale/tender constraints are deleted. The provider-event applier remains available for already-issued intents so a late verified callback can be recorded. New checkout cannot create Midtrans sales, new payment-intent creation and Snap attachment RPCs are removed, and the new POS UI/API does not offer Midtrans.

The existing settlement RPC retains a read-only verification path for historic Midtrans settlements. This is deliberate data-retention behavior, not a new Midtrans checkout capability.

## Security boundaries
- `pos_manual_payment_submissions`, `pos_manual_payment_decisions` and internal tender idempotency ledgers remain RLS-enabled and inaccessible to direct anon/authenticated table access.
- All atomic mutation RPCs continue to require `auth.jwt()->>'role'='service_role'`.
- Cashier submit still requires `pos_actor_can_access_branch`.
- Global HQ Finance access is based on active head-office job assignment with explicit finance permission, not merely an arbitrary `admin_profiles.permissions=['finance']` entry.
- Platform Owner requires active owner profile plus JSON boolean app_metadata claim; string `"true"` is not accepted.
- No client-side service-role key, Midtrans secret or provider credential is introduced.


Read-only staging authorization inventory: one active Platform Owner has the strict JSON boolean claim; there are currently zero active Head Office Finance assignments. The existing active Head Office job positions `finance_clerk` (Finance Admin) and `finance_controller` are available, but have no active assignments. Until the Owner assigns an authorized Finance user to one of those positions, the global approval path is usable by Platform Owner only. Read-only payment-settings inventory: both `bank_transfer` and `dlice_qris` are currently disabled, and the QRIS Storage object is absent. Do not enable either method until HQ supplies and verifies its official bank destination and QRIS asset.

## Migration history parity warning
Read-only inspection found that staging migration history records several POS/CRM/KDS migrations under timestamps different from their current source filenames. The missing migration source files have now been restored to this PR branch so a clean local replay can reconstruct the full schema. However, the recorded versions in the live staging migration history still differ from some source filename prefixes. Do not apply the new migration to staging until the version mapping is reviewed and reconciled; do not repair remote migration history as part of this PR.

## Six-gate acceptance
1. Source/UI: manual selector, HQ instructions, proof upload, HQ approval queue and rejection reason.
2. Migration/database: all-tenant HQ configuration ownership, manual submissions, approval records, tender constraints and Finance linkage.
3. Auth/RLS: cashier submit only; HQ Finance approve/reject; submitter cannot approve own submission; tenant/branch isolation.
4. Automated tests: policy, idempotency, duplicate submission, rejection, wrong amount, wrong branch, duplicate approval, immutable receipt and Finance posting.
5. Authenticated E2E: Standard and Reseller cashier → proof → HQ Finance decision → POS paid state.
6. Reconciliation/audit: bank/QRIS statement → approved tender → immutable receipt → balanced Finance journal → audit trail.

A green contract workflow is source/test evidence only. It is not migration replay, authenticated RLS/E2E, actual bank/QRIS settlement evidence or Finance E6. Do not mark DONE until all six gates have exact evidence for the same commit and staging run.
