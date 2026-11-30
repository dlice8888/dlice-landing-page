# POS–Finance: HQ bank transfer and static QRIS

## Decision
POS accepts cash, bank transfer and static QRIS. Bank account details and QRIS assets are owned centrally by D’Lice HQ and are resolved by a trusted server-side resolver. Tenant-local payment destinations are not accepted. The policy applies to Standard and Reseller tenants; tenant account type is resolved from the trusted tenant record, never request input.

Midtrans is not an accepted POS checkout method in this flow. No gateway call, provider credential, payment link or automated payment notification is used.

## Lifecycle
1. Cashier creates a server-priced sale/order. POS returns active HQ payment instructions for the selected manual method.
2. Sale remains pending. Displaying instructions does not allocate a tender, issue a paid receipt, or post Finance.
3. Customer transfers funds or scans static HQ QRIS and submits reference plus proof image.
4. pos_submit_manual_payment_atomic records submission with tenant, branch, sale, amount, proof storage path and idempotency key. Proof submission is not payment confirmation.
5. Authorized HQ Finance reviewer verifies bank/QRIS evidence. Reviewer must differ from submitter; database RPC must enforce separation of duties.
6. pos_decide_manual_payment_atomic records approve/reject, reviewer, reason and audit event. Rejection leaves sale unpaid and creates no tender.
7. Only an approved submission may call pos_record_tender_atomic, with approval ID and approver identity. It must be idempotent and reject amount, sale, branch or tenant mismatches.
8. Only after approved tender fully covers sale may POS issue immutable receipt and Finance post journal. Partial payments remain pending until an explicit allocation policy exists.
9. HQ Finance reconciles bank statement / QRIS acquirer statement against approved manual tenders. Cash drawer reconciliation remains separate.

## Source contract in this branch
- src/pos-payment-policy.mjs validates trusted HQ-owned bank account / QRIS configuration and fails closed without HQ resolver.
- src/supabase-pos-workflow-adapter.mjs returns HQ instructions during manual checkout, blocks Midtrans checkout selection, exposes manual submission/decision RPCs and refuses manual tender posting without approval metadata.
- Contract tests cover Standard and Reseller tenants, tenant-owned config rejection, missing HQ resolver, pending checkout, missing approval and invalid decision.
- .github/workflows/hq-manual-payment-contracts.yml runs the manual-payment and POS adapter contract suite.

## Required database and runtime evidence — not claimed complete
No migration or Supabase write is performed by this branch. Before enabling manual methods in staging, verify:
- HQ payment configuration source and read authorization (Owner/HQ write; branch read-only).
- pos_submit_manual_payment_atomic and pos_decide_manual_payment_atomic definitions, grants and RLS.
- pos_record_tender_atomic enforces approved submission, reviewer != submitter, exact amount/sale/tenant/branch match, idempotency and audit.
- immutable receipt is issued only after full approved allocation.
- Finance journal posting and bank/QRIS settlement reconciliation, including fees, refunds and variance handling.
- authenticated RLS tests deny cross-tenant and cross-branch access.

## Six-gate acceptance
1. Source/UI: manual method selector, HQ instructions, proof upload, HQ approval queue and rejection reason.
2. Migration/database: HQ configuration ownership, payment submissions, approval records, tender constraints and Finance linkage.
3. Auth/RLS: cashier submit only; HQ Finance approve/reject; submitter cannot approve own submission; tenant/branch isolation.
4. Automated tests: policy, idempotency, duplicate submission, rejection, wrong amount, wrong branch, duplicate approval and immutable receipt.
5. Authenticated E2E: Standard and Reseller cashier → proof → HQ Finance decision → POS paid state.
6. Reconciliation/audit: bank/QRIS statement → approved tender → immutable receipt → balanced Finance journal → audit trail.

Green contract CI is source/test evidence only, not database persistence, authenticated RLS/E2E, bank settlement proof or Finance E6. Do not mark DONE until all six gates have exact evidence for the same commit and staging run.
