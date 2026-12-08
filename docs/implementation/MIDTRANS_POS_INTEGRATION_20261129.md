# Midtrans POS Integration — 2026-11-29

## Decision

Midtrans is the selected and only payment provider for D'Lice POS. Initial implementation is sandbox-only. No live endpoint, production credential, or production deployment is enabled by this change.

## Credential separation

- `MIDTRANS_SERVER_KEY`: server-side Snap/Core API authorization only.
- `MIDTRANS_SIGNATURE_SECRET_KEY`: webhook `signature_key` verification.
- `MIDTRANS_CLIENT_KEY`: public Snap.js client configuration only; never use Server Key or Signature Secret Key in browser code.
- Staging secrets must be stored in the GitHub `staging` Environment / Supabase staging Edge Function secrets. Do not commit values.

Midtrans changed notification signing on 2026-10-28: calculate SHA-512 of `order_id + status_code + gross_amount + SignatureSecretKey`. During rotation, accept both old and new Signature Secret Keys for a bounded overlap window, then remove the old key.

## Payment flow

1. Authenticated cashier requests a server-priced POS payment intent.
2. Server validates tenant, branch, sale state, remaining amount, and idempotency key.
3. Server creates a Midtrans Snap transaction using the internal order ID and IDR integer amount.
4. Browser receives only the Snap token / HTTPS redirect URL and public Client Key.
5. Midtrans notification endpoint verifies signature, fetches the authoritative transaction status when required, checks order ID, amount, currency, status code and fraud status.
6. A single atomic database operation stores provider event id/payload hash, allocates tender, transitions payment state, and writes the audit event. Duplicate notifications are acknowledged without duplicate ledger effects.
7. Finance settlement matching reconciles gross, fees, net received, and source tender rows. Refunds use a separate approval and provider reversal path.

## Current code in this branch

- `src/midtrans-provider.mjs`: sandbox Snap transaction creation, status lookup, SHA-512 signature verification, notification normalization.
- `tests/contracts/midtrans-provider.test.mjs`: deterministic provider contract tests.
- `.github/workflows/feature-acceptance-midtrans.yml`: CI checks six-gate evidence matrix and Midtrans provider contracts.
- `scripts/verify-feature-evidence-gates.mjs`: rejects DONE unless all six gates are VERIFIED with references, timestamp, and exact commit.

## Database and E6 work still required

The staging schema currently has `pos_sales`, `pos_sale_tenders`, `pos_sale_receipts`, `payment_settlements`, `payment_settlement_items`, `cash_reconciliations`, and `finance_journal_entries`, but the eight atomic POS payment/refund/settlement RPCs are not all present in staging. Do not enable non-cash checkout until the atomic intent, verified provider event, tender allocation, settlement, refund and Finance posting path exists and passes disposable migration replay.

E6 is not claimed until an authenticated staging transaction proves:
- POS total equals successful tender allocation.
- Duplicate and out-of-order notifications do not double-post.
- Immutable receipt references the paid sale and tender snapshot.
- Cash and Midtrans non-cash channels reconcile independently.
- Settlement gross - fees = net received and matches payment settlement items.
- Finance journal is balanced and traceable to sale / settlement / refund.
- Audit trail captures actor, tenant, branch, provider transaction, event hash, idempotency key and reconciliation result.
- Negative cross-tenant / cross-branch tests deny access.

## Safety

No staging migration is applied by this branch. No live payment is initiated. Production stays audit-only. Release flags remain false.
