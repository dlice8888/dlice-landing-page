# Legacy Midtrans transaction disposition — 2026-11-30

## Scope and safety

This is a read-only evidence classification of legacy staging POS Midtrans records. New POS payment selection is manual HQ bank transfer/static QRIS; new Midtrans intent creation and Snap attachment are removed from the source migration path. This report does not authorize deleting legacy tables, disabling the webhook applier, changing payment statuses, or rewriting historical tenders.

## Staging evidence

Snapshot project: `higoadrzxnhzbbwhdbmh` (staging; read-only).

| Class | Count | Amount (IDR) | Evidence | Disposition |
|---|---:|---:|---|---|
| Paid POS sales | 2 | 120,000 | Each has one signature-verified `capture/accept` event, event applied, one tender equal to sale total, and one Finance journal | Sale-level reconciled; retain. No provider settlement row exists |
| Pending sales with payment intent | 18 | 1,080,000 | Every intent remains pending; no provider event, tender, or Finance journal | External Midtrans status verification required |
| Pending intents with Snap token + redirect | 8 | 480,000 | Snap token, redirect URL, creation timestamp and response hash present; no verified callback | Check authoritative Midtrans status API/merchant portal before disposition |
| Pending intents without Snap token/redirect | 10 | 600,000 | Provider order intent exists, but Snap attachment metadata is absent; no verified callback | Check authoritative status by provider order ID; absence of Snap token is not proof of non-payment |
| Orphan pending sales without intent | 4 | 240,000 | No payment intent, provider event, tender, or Finance journal | No provider order reference available; reconcile against QA cashier/bank evidence |
| Midtrans settlement rows | 0 | 0 | No `payment_settlements` rows with `payment_method='midtrans'` | Provider payout settlement remains unrecorded |

Totals: **24 sales**, of which **22 pending (Rp1,320,000)** and **2 paid (Rp120,000)**. The 18 pending intents total Rp1,080,000; the remaining 4 pending sales total Rp240,000.

## Uploaded Midtrans CSV reconciliation — 2026-11-30

The user-uploaded merchant transaction report `transaction-report-M652909249-30-11-2026.csv` contains exactly two successful rows, both Rp60,000:

| CSV order ID | Provider transaction ID | CSV amount/status | Staging match |
|---|---|---|---|
| `DLC-5c56750f43f84511a2d5de4b2eb32a41` | `b49b7da5-81a7-4673-b6cb-c19d2b016ee3` | Rp60,000 / success | Intent paid; POS sale paid; one matching signature-verified/applied provider event; one Rp60,000 tender; one posted Rp60,000 Finance journal |
| `DLC-b20b81e50a974a9cb415eb8cf2a2471e` | `2a787e4e-b28c-4814-aa2b-9e36465d438e` | Rp60,000 / success | Intent paid; POS sale paid; one matching signature-verified/applied provider event; one Rp60,000 tender; one posted Rp60,000 Finance journal |

The CSV rows match the two already-paid staging sales; they do **not** correspond to, reduce, or resolve any of the 22 pending staging sales. A fresh read-only staging aggregate confirms 2 paid sales (Rp120,000), 18 pending sales with pending intents (Rp1,080,000), and 4 pending orphan sales without intents (Rp240,000). The CSV is a two-row success report, not a complete export of the pending set and not payout/settlement evidence. No settlement record may be synthesized from it.

## POS/Finance E6 evidence for the two paid QA sales

A read-only linked-record reconciliation was run after the initial status summary:
- Both sales have one sale item (Rp60,000), one tender (Rp60,000), one immutable receipt snapshot (version 1), one posted Finance journal (debit `Midtrans Clearing`, credit `Sales Revenue`, Rp60,000), one KDS ticket, one fulfillment row and three audit records.
- Both sale items refer to `Es Buah Premium D’Lice` with `stock_tracking_enabled=false`; zero stock movements is therefore expected for these specific fixtures, not proof of a missing stock issue.
- Both KDS tickets remain `queued` at version 1; fulfillment remains `received/queued` at version 1. Kitchen preparation/fulfillment completion has not been evidenced.
- No Midtrans payout/settlement rows exist.

Therefore these two rows are **payment/receipt/Finance-journal reconciled at sale level**, but they are **not full E6 transactions**. They were created with QA notes stating no real customer funds; do not treat them as production cash collection or as evidence of end-to-end kitchen fulfillment.

## Required disposition rules

1. The two paid sales are retained as paid because the provider capture notification signature was verified, the event was applied, tender allocation exactly equals sale total, and one Finance journal exists. Do not synthesize a settlement row without provider payout/bank evidence.
2. The eight pending intents with Snap token/redirect must be checked against the authoritative Midtrans sandbox status endpoint or merchant portal. A callback absence is not a provider failure result.
3. The ten pending intents without Snap attachment must still be queried by provider order ID. Do not infer that the external transaction was never created solely from missing Snap fields.
4. The four orphan pending sales have no provider order ID. Reconcile against the originating QA cashier session and bank/provider evidence; do not invent a provider reference.
5. Until external evidence exists, keep the 22 pending rows unchanged and mark them operationally unresolved. Do not auto-cancel, expire, void, mark failed, delete, or rewrite them.
6. Retain `pos_payment_intents`, `pos_provider_events`, the service-role provider event applier, and the deployed webhook until all pending records have an auditable terminal disposition and paid history has a settlement/retention decision.

## Evidence needed to close the pending set

- Midtrans sandbox status results for all 18 existing provider order IDs, including order ID, transaction ID (if any), gross amount, transaction status, status code, fraud status, and settlement time.
- Midtrans merchant portal transaction export for the relevant period to independently reconcile missing callbacks.
- QA cashier/session confirmation and bank evidence for the four orphan sales.
- Provider payout/bank statement evidence for the two paid sales before creating any Midtrans settlement record.

The current deployed staging Edge Function inventory was re-read from Supabase on 2026-11-30: `pos-midtrans-payment` is ACTIVE version 9 (`verify_jwt=true`, source SHA `63cd3999ca30b9c31ca29fa48bc6ac2b1d3a7c9b588c008ac54a74c969b55e18`); `midtrans-pos-webhook` is ACTIVE version 5 (`verify_jwt=false`, source SHA `cd9520e28c70af2e104c015fd032490782caf8044d3f6928016b8369bece576c`); `pos-manual-payment` is ACTIVE version 8 (`verify_jwt=true`). The deployed `pos-midtrans-payment` source was inspected and still calls both `pos_create_payment_intent_atomic` and `pos_attach_midtrans_snap_atomic`, so it remains a live creation path. The webhook source verifies the Midtrans signature and independently fetches the authoritative sandbox status before applying the provider event. Do not retire the webhook while the pending legacy set remains unresolved. The payment-creation function can still call the two service-role RPCs while they remain in staging:
- `pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)`
- `pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)`

The source-only HQ manual-payment migration `20261130121101` drops both creation/attachment RPCs while retaining `pos_payment_intents`, `pos_provider_events`, and the legacy webhook applier. Until that migration and the Edge retirement are approved and applied, the active staging `pos-midtrans-payment` endpoint remains a live creation path for existing pending Midtrans sales. Do not invoke it or create new Midtrans intents.

Retirement source is now prepared and tracked in `supabase/functions/pos-midtrans-payment/` (index.ts + retired.ts) with exact-origin CORS, explicit 410 responses, and Deno tests wired into `quality-checks.yml`. The handler has not been deployed. Before applying the source-only migration to staging, deploy it only to the staging project with `verify_jwt=true` and the exact `DLICE_ALLOWED_ORIGINS`; verify POST returns 410 and unknown origins fail closed. Keep `midtrans-pos-webhook` ACTIVE until all 22 pending sales receive an auditable terminal disposition. Do not deploy or change the webhook during retirement.

## Final classification

- **Resolved at POS sale level:** 2 paid sales (Rp120,000).
- **Unresolved pending with provider references:** 18 intents (Rp1,080,000).
- **Unresolved orphan pending:** 4 sales (Rp240,000).
- **Provider settlement reconciliation:** 0 Midtrans settlement rows; not complete.

No staging database write, transaction status change, migration-history edit, Edge deployment, or production action was performed for this report.


## Evidence collection index

The complete list of 18 provider order IDs (including the 8 with Snap metadata and 10 without) and the four orphan POS sale references is maintained in `MIDTRANS_EVIDENCE_REQUEST_20261130.md`. No Midtrans merchant connector is currently connected to this workspace, so authoritative status and payout evidence must come from the merchant portal/API export supplied by the account owner. Never share provider secrets.

## Staging log reconstruction after merchant export confirmation — 2026-11-30

The account owner confirmed that the Midtrans merchant portal contains no additional status export or transaction updates beyond the already-uploaded two-row success CSV. No further merchant-side status file is available at this time. The CSV remains limited to the two already-paid staging sales and does not cover the 18 pending provider order IDs.

A read-only reconstruction was performed from staging database rows and Supabase unified logs:

- All 18 provider order IDs still have `pos_payment_intents.status='pending'` and linked POS sales `payment_status='pending'`. Each is Rp60,000 IDR. All 18 have zero matching rows in `pos_provider_events`, no signature-verified callback, no applied provider event, and no `paid_at` timestamp.
- Eight intents have Snap token + redirect metadata. Their creation/attachment requests returned HTTP 200 in the Edge request logs.
- Ten intents have no persisted Snap token/redirect metadata. Edge request logs show three HTTP 502 responses at 2026-11-29 18:26:24Z, 18:42:24Z and 18:48:13Z, and seven HTTP 500 responses at 18:50:58Z, 18:54:02Z, 18:55:04Z, 19:05:15Z, 19:07:39Z, 19:08:47Z and 19:11:21Z.
- PostgreSQL logs identify all seven HTTP 500 cases as `MIDTRANS_SNAP_RESPONSE_INVALID` from the Snap attachment RPC. The staging migration log at 2026-11-29 19:11:52Z shows the `pos_midtrans_snap_v4_redirect_allowlist` change, adding the Midtrans Snap v4 `/snap/v4/redirection/` URL prefix to the database-side allowlist. The preceding Edge diagnostic at 18:48:13Z records an HTTP 201 response with a token and a redirect host/path under `app.sandbox.midtrans.com/snap/v4/redirection`, but the application returned 502. This demonstrates an integration validation/persistence failure; it does not establish that the external provider transaction was absent.
- The first two 502 diagnostic cases include an HTTP 201 provider response with no usable response keys, or a rejected provider response; logs are insufficient to establish the external provider's final transaction status. The 18:26:24Z 502 has no detailed provider diagnostic in the retained function logs.
- After the database-side Snap v4 allowlist change at 19:11:52Z, the eight subsequent requests with Snap metadata returned HTTP 200. This chronology is consistent with the fixed redirect allowlist enabling token persistence.
- Two webhook endpoint POST requests are visible in Edge request logs (2026-11-29 20:01:45Z and 2026-11-30 11:33:12Z), but no provider-event row links either request to any of the 18 pending orders. Do not infer order status from the HTTP 200 alone.

### Revised interpretation and disposition

The ten records without Snap metadata are **not evidence of ten transactions that never reached Midtrans**. In particular, the seven `MIDTRANS_SNAP_RESPONSE_INVALID` failures occurred during persistence/validation after the function attempted Snap creation; some may have created external Snap transactions whose tokens were not saved. The three HTTP 502 cases also lack enough evidence to determine whether an external transaction was created. Therefore, all 18 remain `UNVERIFIED_EXTERNAL_STATUS` / operationally pending. No cancellation, expiry, failure, deletion, status rewrite, or replay of payment creation is authorized from these logs.

The source-level defect indicated by the logs is the mismatch between the Midtrans Snap v4 redirect URL and the database attachment RPC allowlist before the 2026-11-29 19:11:52Z correction. This explains the seven persistence failures and supports retaining the original provider order IDs for investigation. It does not replace a Midtrans status response, transaction export, or payout/bank evidence.

Next safe recovery step: use the original 18 provider order IDs with the configured merchant account's read-only transaction-status lookup (or ask Midtrans support to investigate these order IDs), without issuing new Snap creation requests. Do not expose Server Key or other credentials in chat, logs, tickets, or source control. Preserve the 18 intents, all provider event history, and the active webhook until every pending record has an auditable terminal disposition.

### Order-level correlation for the ten intents without Snap metadata

The order-to-request correlation below is based on the adjacent POS sale/intent creation timestamps and matching Edge request timestamps; it is an internal staging correlation, not a provider-side transaction-status result.

| Provider order ID | Intent created (UTC) | Edge request result (UTC) | Internal diagnostic |
|---|---|---|---|
| `DLC-2693a73e36bf4248a5107fdc11df8478` | 18:26:22 | 18:26:24 — HTTP 502 | No detailed provider diagnostic retained |
| `DLC-7561d83298944312b481cca27f3b52e5` | 18:42:22 | 18:42:24 — HTTP 502 | Snap response HTTP 201 but no usable response keys in diagnostic |
| `DLC-9273865698434d9a9d339e68f507e613` | 18:48:10 | 18:48:13 — HTTP 502 | Snap response HTTP 201 with token and v4 redirect URL; Edge adapter rejected it |
| `DLC-353bc660a92e44fe9914a7bceeabb154` | 18:50:55 | 18:50:58 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-82306c973ed64af59ed9a0b2aa8e5426` | 18:54:00 | 18:54:02 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-49e749569eb84bd9857a31dc0acdd347` | 18:55:02 | 18:55:04 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-2f4d8be74fe74b96978ccd3c472bef93` | 19:05:13 | 19:05:16 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-ce681511a413458d9b648228f482ca5b` | 19:07:37 | 19:07:40 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-d4bfc604d681443fa5b80c2e3ec6f3de` | 19:08:44 | 19:08:47 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC |
| `DLC-6e3ed2a8d3844d749c7fdee5300da090` | 19:11:19 | 19:11:21 — HTTP 500 | `MIDTRANS_SNAP_RESPONSE_INVALID` in database attachment RPC; allowlist correction logged at 19:11:52 |

All timestamps above are UTC on 2026-11-29. The seven database attachment errors occurred before the 19:11:52Z redirect allowlist correction. The 18:48:13Z Edge rejection occurred before that database correction and is separately attributable to the then-deployed Edge validation path. This order-level mapping helps prioritize provider support lookup but does not authorize any status transition.