# Reseller manual-payment policy — implementation slice

## Decision

- Standard FnB tenants: cash (where the outlet accepts cash) and Midtrans only for non-cash provider payments.
- Reseller tenants: cash, Midtrans, HQ-configured manual bank transfer, and static QRIS.
- Manual bank transfer / static QRIS are never allowed for standard tenants.
- A manual reseller tender requires an approval record from an actor different from the cashier / transaction creator.
- Unknown or unresolved account types fail closed.

## Code in this branch

- `src/pos-payment-policy.mjs` defines the closed account-type and method allowlist.
- `src/pos-payment-methods.mjs` now resolves account type through a required trusted dependency before creating an intent or recording a tender.
- Midtrans is the only accepted configured provider for the legacy `card` and explicit `midtrans` method values.
- Manual reseller tenders require `manualApprovalId` and `manualApprovedBy`, with self-approval rejected.
- Contract tests cover standard-vs-reseller method denial, unknown account types, missing resolver, provider selection, and independent manual approval.

## Remaining integration gates — do not mark complete

The staging schema currently has no `tenants.account_type` column (the existing tenant columns include `plan_code` and `settings`). The server-side database policy is therefore not yet deployed. Before enabling any manual payment option, a reviewed migration must:
1. Add a controlled `account_type` attribute with a safe default of `standard` and an explicit `reseller` value.
2. Enforce the policy inside the authoritative POS payment intent / tender RPCs (not only in UI or this JavaScript policy module).
3. Ensure a manual approval record is durable, tenant/branch scoped, immutable, and separation-of-duties checked in the RPC.
4. Restrict HQ payment-instruction configuration to authorized HQ roles and reseller-only retrieval to the matching tenant.
5. Add authenticated negative tests proving standard tenants cannot create or approve manual tenders, and cross-tenant/branch access is denied.

The eight payment/refund/settlement RPCs, Midtrans webhook persistence, settlement-to-Finance posting, and authenticated E6 reconciliation remain separate required gates. This branch does not apply a staging migration, deploy an Edge Function, change credentials, alter historic sales, or enable production payments.
