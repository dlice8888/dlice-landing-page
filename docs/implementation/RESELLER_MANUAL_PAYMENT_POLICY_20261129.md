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

The first staging migration is now applied and verified: `tenants.account_type` defaults to `standard`, the allowed values are constrained to `standard|reseller`, and `set_tenant_account_type_atomic` requires service_role plus an active tenant_owner/tenant_admin or active Platform Owner. Every change is recorded in immutable `tenant_account_type_events` and `admin_audit_logs`. Existing staging tenants remain `standard`; no tenant has been classified as Reseller without an explicit HQ decision. Before enabling any manual payment option, the remaining database work must:
1. Add a controlled `account_type` attribute with a safe default of `standard` and an explicit `reseller` value.
2. Enforce the policy inside the authoritative POS payment intent / tender RPCs (not only in UI or this JavaScript policy module).
3. Ensure a manual approval record is durable, tenant/branch scoped, immutable, and separation-of-duties checked in the RPC.
4. Restrict HQ payment-instruction configuration to authorized HQ roles and reseller-only retrieval to the matching tenant.
5. Add authenticated negative tests proving standard tenants cannot create or approve manual tenders, and cross-tenant/branch access is denied.

The account-type migration versions are `20261129144343` and `20261129144700` and are mirrored in `supabase/migrations/`. The eight payment/refund/settlement RPCs, Midtrans webhook persistence, settlement-to-Finance posting, migration replay, and authenticated E6 reconciliation remain separate required gates. This branch does not apply a staging migration, deploy an Edge Function, change credentials, alter historic sales, or enable production payments.

 
## Unified POS payment lifecycle — staging update (2026-11-29)

- Cash continues to allocate a `cash` tender and affect the cash drawer only.
- Standard tenants may use cash or Midtrans; bank transfer and static QRIS remain server-denied for Standard.
- Reseller tenants may use cash, Midtrans, and HQ-published bank transfer/static QRIS. Manual methods require proof upload and a separate authorized approver; approval atomically finalizes the method-specific tender, immutable receipt, Finance sale-payment journal, and audit record.
- Settlement reconciliation now accepts Midtrans plus Reseller bank-transfer/QRIS settlements. It validates exact sale amount, tenant, method, tender, approval evidence (manual methods), or verified provider event (Midtrans), and posts net settlement/fee journals to the correct clearing account.
- The settlement RPC is service-role only; anon/authenticated EXECUTE remains revoked. A follow-up migration hardens the membership check so missing actor membership fails closed.
- No tenant was reclassified, no payment was fabricated, and no historical sale was changed. Staging still has only Standard tenants, so Reseller E2E remains pending an explicitly authorized disposable Reseller tenant.
- E6 remains unproven until authenticated POS payment, manual approval, actual settlement evidence, and end-to-end Finance reconciliation pass on staging. PR #179 remains open and unmerged pending review and release gates.

 
## QA Reseller E6 fixture and cash finalizer — 2026-11-30

- Created disposable staging tenant `qa-reseller-e6-20261130` through `dlice_create_tenant_with_owner`, classified it as Reseller through `set_tenant_account_type_atomic` with HQ actor and audit reason, and created branch `QA-RESELLER-E6`.
- Invited a dedicated QA branch-manager identity and assigned it using the audited branch-assignment RPC. QA A/B tenant classifications were not changed.
- Added cash finalization to `pos_create_order_with_fulfillment_atomic`: cash checkout now calls `pos_record_tender_atomic` in the same transaction, producing cash tender, immutable receipt, Finance payment journal, and audit event.
- Fixed KDS ticket dispatch to populate mandatory `tenant_id` and `branch_id` on POS and Order kitchen-ticket items. This fixed a real staging failure where the deferred KDS trigger aborted a paid POS sale due to NULL tenant scope.
- Staging SQL verification for one QA cash sale: paid 60,000 IDR; cash tender 60,000; one receipt; one Finance payment journal; one KDS ticket and item; expected drawer cash 60,000 from zero opening balance.
- Added an authenticated staging workflow to create isolated test cashier/approver identities via Supabase Auth Admin, publish a clearly labelled non-payment QRIS fixture, submit bank/QRIS proof through the Edge Function, approve using a different tenant admin, reconcile settlement, and verify Finance/KDS/tender/receipt and cross-tenant denial. It also attempts Midtrans Sandbox Snap/card flow and requires an applied provider event before E6.
- QA QR image and proof image are explicitly labelled not valid for payment; settlement records are test fixtures, not real bank/QRIS credits.
- Midtrans E6 remains pending until a sandbox transaction is accepted and a real Midtrans webhook event is verified and applied. No synthetic provider event is inserted.

 
## Authenticated QA E2E iteration — 2026-11-30

- The disposable Reseller tenant is present in staging: `qa-reseller-e6-20261130` (`account_type=reseller`); QA-A and QA-B remain Standard. Staging tenant count is now 2 Standard / 1 Reseller.
- First authenticated runner attempt exposed a missing privilege boundary in tenant invite RPCs. Fixed by making only the service-role-only invite/accept/branch-assignment RPCs SECURITY DEFINER with empty search_path; no broad SELECT grant on `auth.users` was added. Verified anon/authenticated EXECUTE=false and service_role EXECUTE=true.
- Second authenticated run successfully created authenticated QA cashier and independent tenant-admin approver, submitted bank-transfer proof through the Edge Function, and approved it using the separate approver. Staging confirms one paid bank-transfer sale for 60,000 IDR, one matching tender, one immutable receipt, one submission, and one approval decision.
- The runner then exposed a fixture-only schema mismatch: `payment_settlements.net_amount_idr` is GENERATED ALWAYS from gross minus fee. Removed the invalid explicit insert value; the next exact-head run will exercise both bank transfer and QRIS settlement reconciliation.
- The first QA run also verified cash checkout finalization: one paid cash sale, one cash tender, one receipt, one Finance journal, and one KDS ticket/item with tenant/branch scope. The cash sale was already verified at 60,000 IDR.
- This is QA fixture evidence only. It does not represent a real bank credit, QRIS payment, Midtrans payment, or production transaction. Midtrans still requires a genuine sandbox payment and signed provider webhook before E6.

 
## Authenticated reseller/cash QA result — 2026-11-30 00:30 WIB

- Exact-head authenticated workflow completed its manual and cash paths. For bank transfer and static QRIS, authenticated cashier submitted a labelled QA proof, a separate tenant-admin approver approved it, and the atomic finalizer produced the method-specific tender, immutable receipt, sale-payment Finance journal, audit record, and KDS ticket/item.
- Both manual settlement fixtures were matched by `pos_reconcile_settlement_atomic`; each produced a settlement item and Finance settlement journal. These settlement fixtures and proof images are explicitly QA-only and do not assert that funds were received from a real bank or QRIS provider.
- Cash checkout was paid as `cash`, with a matching cash tender, immutable receipt, Finance sale-payment journal, KDS ticket/item, and cash drawer expected balance of IDR 160,000 (IDR 100,000 opening float + IDR 60,000 cash sale).
- Cross-tenant POS creation was denied as expected.
- The same run attempted Standard/Reseller Midtrans integration but the deployed staging Edge Function returned HTTP 503 `midtrans_sandbox_credentials_not_configured`. No Snap token, sandbox payment, webhook event, or Midtrans settlement was created. Configure `MIDTRANS_SERVER_KEY` and `MIDTRANS_CLIENT_KEY` as Supabase Edge Function secrets in `dlice-staging`; configure `MIDTRANS_SIGNATURE_SECRET_KEY` for webhook verification. Do not send secret values in chat.
- Current QA tenant count is 2 Standard / 1 Reseller. The two original QA Standard tenants were not changed.
- Full E6 remains blocked: Midtrans sandbox credentials/payment/webhook are absent; this catalog product has no active recipe, so this run does not establish stock-consumption reconciliation; real settlement evidence and final cross-ledger reconciliation remain outstanding. No release flag or production resource was changed.
