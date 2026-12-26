# Midtrans legacy evidence request — staging

Target project: staging `higoadrzxnhzbbwhdbmh` only  
Snapshot: 2026-11-30, read-only  
Status: **AWAITING MERCHANT / BANK / QA EVIDENCE — NO TRANSACTION MUTATIONS**

## What to export from Midtrans

Please export the sandbox merchant portal transaction report or provide the authoritative transaction-status response for each of the 18 order IDs below. Include, where available:
- order_id, transaction_id, transaction_status, status_code, fraud_status, gross_amount, currency;
- transaction_time, settlement_time, expiry_time, payment_type, refund status;
- merchant account/environment identifier and export timestamp.

Do not share Server Key, Client Key, Signature Secret Key, access tokens, or credentials. Redact cardholder/bank personal data. A merchant-portal CSV/PDF export or sanitized status JSON is sufficient.

All 18 intents are recorded as pending at Rp60,000 each (Rp1,080,000 total). Eight have Snap token/redirect metadata; ten do not. Database state alone is not proof that any provider transaction is failed, expired, unpaid or cancelled.

## 18 pending provider order IDs

| # | Midtrans order ID | Amount (IDR) | Snap metadata |
|---:|---|---:|---|
| 1 | `DLC-2693a73e36bf4248a5107fdc11df8478` | 60,000 | absent |
| 2 | `DLC-7561d83298944312b481cca27f3b52e5` | 60,000 | absent |
| 3 | `DLC-9273865698434d9a9d339e68f507e613` | 60,000 | absent |
| 4 | `DLC-353bc660a92e44fe9914a7bceeabb154` | 60,000 | absent |
| 5 | `DLC-82306c973ed64af59ed9a0b2aa8e5426` | 60,000 | absent |
| 6 | `DLC-49e749569eb84bd9857a31dc0acdd347` | 60,000 | absent |
| 7 | `DLC-2f4d8be74fe74b96978ccd3c472bef93` | 60,000 | absent |
| 8 | `DLC-ce681511a413458d9b648228f482ca5b` | 60,000 | absent |
| 9 | `DLC-d4bfc604d681443fa5b80c2e3ec6f3de` | 60,000 | absent |
| 10 | `DLC-6e3ed2a8d3844d749c7fdee5300da090` | 60,000 | absent |
| 11 | `DLC-1e0c32201eb94fb6b21842f005d5ee0c` | 60,000 | present |
| 12 | `DLC-7afc9ef21f78465bac77f273b7225164` | 60,000 | present |
| 13 | `DLC-af8de95b4c7b4846a25f5a3c3c36a124` | 60,000 | present |
| 14 | `DLC-b3517caac96f446da61f13ddd75e25bd` | 60,000 | present |
| 15 | `DLC-f55ecbb577df463eb59ba3ee9b35755e` | 60,000 | present |
| 16 | `DLC-1e1aabd223804dd1b158aba921d3c447` | 60,000 | present |
| 17 | `DLC-9ea64345196c44aead3bf8625358e5c9` | 60,000 | present |
| 18 | `DLC-d6ac1b7d85e24fc28ed46c4767f95203` | 60,000 | present |

## Four orphan POS sales — no provider order ID / intent

These four sales are pending at Rp60,000 each (Rp240,000 total), with no Midtrans intent row. Supply cashier/QA session evidence and bank/payment evidence, or explicitly confirm they were synthetic QA fixtures and provide the test-run correlation.

| Sale ID | POS transaction code | Amount (IDR) |
|---|---|---:|
| `caf3ec3b-86fb-490f-b950-349780d94487` | `POS-QA-RESELLER-E6-20261130-7E17E3` | 60,000 |
| `6558469f-39cb-4ead-ae27-03b1588387f7` | `POS-QA-RESELLER-E6-20261130-78936C` | 60,000 |
| `cd08b3f0-087e-4ae3-b7a7-2da1a2116eca` | `POS-QA-RESELLER-E6-20261130-1EC30B` | 60,000 |
| `f74f63a9-3b57-427e-9817-818d34396790` | `POS-QA-RESELLER-E6-20261130-D39B19` | 60,000 |

## Two paid rows — payout/settlement evidence still required

The two paid POS sales each have one signature-verified and applied provider event, one tender equal to the sale total, and one Finance journal. There are no provider settlement rows yet. Supply Midtrans payout/settlement export and corresponding bank statement before creating or reconciling any settlement batch.

## Disposition rules

- `settlement/capture`: verify authoritative status, amount, currency, fraud status, transaction ID, tender, Finance journal and payout/bank receipt.
- `expire/cancel/deny/failure`: verify terminal provider status and absence of successful capture/refund before recording a terminal disposition.
- `pending`: retain pending; do not mark failed/expired.
- `refund`: require provider refund evidence and matching refund ledger/Finance compensation.
- Any mismatch or missing provider order ID: quarantine for manual investigation; do not mutate.

No transaction may be deleted, cancelled, expired, voided, settled, marked paid/failed, or otherwise rewritten based only on this snapshot.
