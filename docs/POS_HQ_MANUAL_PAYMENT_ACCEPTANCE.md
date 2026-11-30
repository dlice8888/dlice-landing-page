# POS–Finance: HQ bank transfer and static QRIS

## Decision
POS accepts cash, bank transfer and static QRIS. Bank account details and QRIS assets are owned centrally by D’Lice HQ and are resolved by a trusted server-side resolver. Tenant-local payment destinations are not accepted. This policy applies to Standard and Reseller tenants; tenant account type is still resolved from the trusted tenant record and never from request input.

Midtrans is not an accepted POS checkout method in this flow. No gateway call, provider credential, payment link or automated payment notification is used.

## Lifecycle
1. Cashier creates a server-priced sale/order. The POS returns the active HQ payment instructions for the selected manual method.
2. The sale remains pending / awaiting payment. Displaying instructions does not allocate a tender, issue a paid receipt, or post Finance.
3. Customer transfers funds or scans the static HQ QRIS and submits the reference plus proof image.
4. pos_submit_manual_payment_atomic records the submission with tenant, branch, sale, amount, proof storage path and idempotency key. Proof submission is not payment confirmation.
5. An authorized HQ Finance reviewer verifies the bank/QRIS evidence. The reviewer must be different from the submitter; this separation-of-duties rule must be enforced inside the database RPC, not only in the UI.
6. pos_decide_manual_payment_atomic records approve/reject, reviewer, reason and audit event. Rejection leaves the sale unpaid and creates no tender.
7. Only an approved submission may call pos_record_tender_atomic, with the approval ID and approver identity. It must be idempotent and reject amount, sale, branch or tenant mismatches.
8. Only after the approved tender fully covers the sale may POS issue an immutable receipt and Finance post the corresponding journal. Partial payments remain pending and require explicit allocation policy.
9. HQ Finance reconciles bank statement / QRIS acquirer statement against approved manual tenders. Cash drawer reconciliation remains separate.

## Source contract implemented in this branch
- src/pos-payment-policy.mjs validates trusted HQ-owned bank account / QRIS configuration and fails closed when no HQ resolver is configured.
- src/supabase-pos-workflow-adapter.mjs returns HQ instructions during manual checkout, blocks Midtrans checkout selection, and refuses manual tender posting without approval metadata.
- Contract tests cover Standard and Reseller policy, tenant-owned config rejection, missing HQ resolver, pending checkout, and missing approval.
- .github/workflows/hq-manual-payment-contracts.yml runs the manual-payment and POS adapter contract suite.

## Required database and runtime evidence — not claimed complete
The branch does not apply migrations or write to Supabase. Before any manual method is enabled in staging, verify the actual definitions and grants for:
- HQ payment configuration source and read authorization (Owner/HQ only; branches read-only).
- pos_submit_manual_payment_atomic and pos_decide_manual_payment_atomic.
- pos_record_tender_atomic enforcement of an approved submission, reviewer != submitter, exact amount/sale/tenant/branch match, idempotency and audit.
- immutable receipt issuance after successful full allocation only.
- Finance journal posting and bank/QRIS settlement reconciliation, including fees, refunds and variance handling.
- authenticated RLS tests for cross-tenant and cross-branch denial.

## Six-gate acceptance
1. Source/UI: manual method selector, HQ instructions, proof upload, approval queue and rejection reason.
2. Migration/database: HQ configuration ownership, payment submissions, approval records, tender constraints and Finance linkage.
3. Auth/RLS: cashier submit only; HQ Finance approve/reject; submitter cannot approve own submission; tenant/branch isolation.
4. Automated tests: policy, idempotency, duplicate submission, rejection, wrong amount, wrong branch, duplicate approval, immutable receipt.
5. Authenticated E2E: Standard and Reseller cashier → customer proof → HQ Finance decision → POS paid state.
6. Reconciliation/audit: bank/QRIS statement → approved tender → immutable receipt → balanced Finance journal → audit trail.

A green contract workflow is source/test evidence only. It is not database persistence, authenticated RLS/E2E, bank settlement proof or Finance E6. No feature may be marked DONE until all six gates have exact evidence for the same commit and staging run.
