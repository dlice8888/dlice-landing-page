# Midtrans read-only reconciliation query — 2026-11-30

## Purpose and safety

This audit artifact provides a repeatable, read-only database snapshot for the unresolved QA Midtrans records. It does not call Midtrans, issue or retry a payment request, change payment status, or write reconciliation rows.

Run from a trusted operator workstation against the staging database only:

```sh
psql -X -v ON_ERROR_STOP=1 "$STAGING_DATABASE_URL" \
  -f scripts/audits/midtrans-pending-reconciliation-20261130.sql
```

The SQL opens a `READ ONLY` transaction and rolls it back after the SELECT statements. Do not replace the read-only transaction with a writable session.

## Snapshot verified against staging

Read-only queries against project `higoadrzxnhzbbwhdbmh` returned:

| Record group | Count | Amount |
|---|---:|---:|
| Pending Midtrans intents | 18 | Rp1,080,000 |
| Pending intents with Snap token + redirect URL | 8 | Rp480,000 |
| Pending intents without Snap token + redirect URL | 10 | Rp600,000 |
| Pending Midtrans orphan sales without an intent | 4 | Rp240,000 |
| Paid Midtrans sales with a verified/applied provider event and exact tender | 2 | Rp120,000 |

For all 18 pending intents, the database currently has zero provider events, zero tenders, and zero receipts. The 4 orphan sales have no matching intent and must be reconciled against QA records and bank evidence; do not invent provider order IDs.

The two paid sales are distinct from the 18 pending intents. Their local evidence includes one provider event, one exact-value tender, and one receipt per sale. The uploaded CSV contains those two successful rows; it is not an export of the 18 pending intents and is not payout/bank settlement proof.

## Interpretation rules

- `UNVERIFIED_EXTERNAL_STATUS_SNAP_METADATA_PRESENT`: Snap token and redirect URL are stored locally, but no provider event has been applied. This does not establish whether the customer paid, whether the payment expired, or whether funds settled.
- `UNVERIFIED_EXTERNAL_STATUS_NO_SNAP_METADATA`: no Snap token/redirect URL is stored locally. This does not prove Midtrans never created a transaction; a provider response may have been rejected before persistence.
- `ORPHAN_SALE_REQUIRES_QA_BANK_EVIDENCE`: local Midtrans sale has no payment intent. Do not infer an external order ID or terminal payment state.
- `LOCAL_PAYMENT_EVIDENCE_RECONCILED`: local event/tender evidence reconciles at sale level. It does not establish payout/bank settlement.

The Supabase unified function logs examined for 2026-11-30 contained Edge runtime boot/shutdown and request metadata but no application payload or order-ID correlation. Therefore, per-order HTTP response classifications must not be asserted from those logs alone. No raw credential, Server Key, or authorization header is requested or emitted by this audit.

## Required next evidence

1. Use the official Midtrans merchant API/status lookup for each of the 18 exact `order_id` values, from a controlled operator environment with the existing secret held only in an environment variable or secret manager. Do not log request headers, credentials, or full raw response bodies.
2. Persist only a sanitized evidence artifact outside the database containing `order_id`, `transaction_id`, `transaction_status`, `fraud_status`, `gross_amount`, `settlement_time`, HTTP/result classification, and export/check timestamp.
3. Treat provider `404/not found` as “not found at check time”, not as proof the request was never created or as a terminal failed/expired state.
4. Keep the historical webhook active until every pending intent and orphan sale has an auditable disposition.
5. Do not cancel, expire, void, delete, rewrite, or recreate any of the 22 pending sales/intents without authoritative provider evidence and QA/bank approval.
6. Record payout/bank settlement separately. A successful transaction CSV row is not payout evidence.

## Execution status

- SQL source added to the audit branch; the underlying equivalent SELECT statements were executed read-only against staging and returned the counts above.
- No staging writes, migrations, Edge Function deployments, payment requests, merge, or production changes were performed.
- This artifact is a reconciliation aid, not E6 acceptance evidence.
