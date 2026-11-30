# POS–Finance: HQ bank transfer and static QRIS

## Decision
POS checkout is being aligned to cash, bank transfer and static QRIS. The official bank account and QRIS asset are read from the global payment_settings table, which is configured by Platform Owner/HQ. Tenant-local reseller_payment_instructions are not used as the destination for this POS flow.

The POS source/UI path is prepared for Standard and Reseller tenants. Important: the currently connected staging database still has reseller-only guards in pos_create_order_with_fulfillment_atomic, pos_submit_manual_payment_atomic, pos_record_tender_atomic and pos_reconcile_settlement_atomic. Therefore Standard tenant checkout is not yet enabled end-to-end. A database migration must remove those reseller-only restrictions while preserving tenant/branch scope, separation of duties, proof validation, idempotency and audit. No staging/production migration is applied by this branch.

## Lifecycle
1. Cashier creates a server-priced sale/order. POS resolves active global HQ bank transfer or QRIS settings and returns official instructions.
2. Sale remains pending. Displaying instructions does not allocate a tender, issue a paid receipt or post Finance.
3. Customer transfers funds or scans static HQ QRIS and submits reference plus proof image.
4. erp-submit-pos-manual-payment uploads proof into dlice-payment-proofs under tenant/branch/sale path and calls pos_submit_manual_payment_atomic. The database validates proof object existence, tenant/branch scope, sale method and exact amount.
5. HQ Finance reviews the signed proof URL. Submitter cannot approve own submission. The decision RPC also requires an authorized Finance/Owner role in tenant scope; Platform Owner global-only authorization still needs an explicit DB role-path verification.
6. erp-decide-pos-manual-payment calls pos_decide_manual_payment_atomic. Approval atomically allocates the manual tender, marks the sale paid, creates immutable receipt and posts POS Finance journal; rejection records decision and leaves the sale pending.
7. HQ Finance reconciles bank statement / QRIS settlement against approved manual tenders. Cash drawer reconciliation remains separate.

## Source changes in this branch
- src/pos-payment-policy.mjs validates active HQ-owned bank account / QRIS instructions and fails closed when the resolver is unavailable or tenant-owned configuration is returned.
- src/supabase-pos-workflow-adapter.mjs returns HQ instructions for manual checkout, blocks unsupported methods, exposes manual submission/decision RPCs and refuses manual tender posting without approval metadata.
- supabase/functions/dlice-orders/index.ts resolves global HQ payment_settings, returns instructions, uploads proof to dlice-payment-proofs, lists submissions and routes HQ decisions through atomic RPCs.
- erp.html enables only cash, HQ bank transfer and HQ QRIS; displays instructions; supports proof submission and Finance review. Card and split tender remain disabled.
- Feature acceptance workflow now runs HQ manual payment policy/adapter contracts instead of Midtrans contract tests. The legacy Midtrans database objects and functions are not removed by this PR.

## Verified staging schema observations (read-only)
- payment_settings is a global table with bank_transfer and dlice_qris methods and is Owner-managed through existing actions.
- pos_manual_payment_submissions and pos_manual_payment_decisions exist with RLS enabled.
- pos_submit_manual_payment_atomic validates proof object, branch/tenant access, pending sale, exact amount and idempotency, but currently rejects account types other than reseller.
- pos_record_tender_atomic requires an approved decision, reviewer different from submitter, exact amount and tenant/branch match, idempotency, immutable receipt and Finance journal, but currently rejects non-reseller tenants.
- pos_decide_manual_payment_atomic rejects self-approval, requires an authorized tenant/branch role, and on approval calls tender finalization atomically.
- pos_reconcile_settlement_atomic still has a reseller-only restriction for manual settlements.

These observations came from read-only staging schema inspection. No table, row, migration, Auth user, Storage object, Edge Function or database function was changed in staging.

## Remaining blockers before all-tenant acceptance
1. Generate and review a migration using the repository's approved Supabase CLI workflow. Remove reseller-only gates from the four RPCs above; do not loosen service-role-only execution, branch authorization, reviewer != submitter, exact amount, proof path validation, idempotency, immutable receipt, Finance journal or audit.
2. Add explicit Platform Owner/HQ Finance approval authorization in the DB role path, if the current Owner identity is not represented by a tenant_owner/finance_head membership or branch assignment.
3. Verify Storage policy and signed proof URL visibility for HQ Finance without exposing proof objects across tenants.
4. Run disposable migration replay and SQL contract tests before requesting any staging approval.
5. Only after explicit authorization, run authenticated staging tests for Standard and Reseller, both payment methods, approval/rejection, duplicate submission/decision, wrong amount/branch/tenant, receipt immutability and Finance posting.
6. Reconcile actual bank/QRIS statement gross, fees, net, received amount and variance against tender, receipt and balanced journal.

## Six-gate acceptance
1. Source/UI: manual selector, HQ instructions, proof upload, HQ approval queue and rejection reason.
2. Migration/database: all-tenant HQ configuration ownership, manual submissions, approval records, tender constraints and Finance linkage.
3. Auth/RLS: cashier submit only; HQ Finance approve/reject; submitter cannot approve own submission; tenant/branch isolation.
4. Automated tests: policy, idempotency, duplicate submission, rejection, wrong amount, wrong branch, duplicate approval, immutable receipt and Finance posting.
5. Authenticated E2E: Standard and Reseller cashier → proof → HQ Finance decision → POS paid state.
6. Reconciliation/audit: bank/QRIS statement → approved tender → immutable receipt → balanced Finance journal → audit trail.

A green contract workflow is source/test evidence only. It is not database migration replay, authenticated RLS/E2E, actual bank/QRIS settlement proof or Finance E6. Do not mark DONE until all six gates have exact evidence for the same commit and staging run.
