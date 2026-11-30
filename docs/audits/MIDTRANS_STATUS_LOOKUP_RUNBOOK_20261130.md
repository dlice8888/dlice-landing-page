# Midtrans sandbox status lookup runbook — 2026-11-30

## Goal

Query the official Midtrans GET Status API for the 18 exact pending QA order IDs without creating, changing, canceling, expiring, or refunding transactions. This utility is intentionally sandbox-only and emits a sanitized CSV.

## Official API contract

- Method: `GET`
- Endpoint: `https://api.sandbox.midtrans.com/v2/{order_id}/status`
- Authentication: HTTP Basic using `ServerKey:` (empty password)
- Required result fields captured: `order_id`, `transaction_id`, `transaction_status`, `fraud_status`, `gross_amount`, `currency`, `settlement_time`, plus `checked_at`, HTTP status, and a local result classification.
- Official docs: https://docs.midtrans.com/docs/get-status-api-requests
- API reference: https://docs.midtrans.com/reference/get-transaction-status
- Authorization details: https://docs.midtrans.com/docs/api-authorization-headers

The official API supports a status lookup by `order_id` or provider `transaction_id`. This script uses the exact local `order_id` values.

## Run safely

Reuse the already-configured staging Midtrans Server Key from its existing secure secret store. Do not create a duplicate secret, ask the operator to paste it into chat, or copy it into source code, command history, issue comments, or CI logs. The runner must receive the existing secret as `STAGING_MIDTRANS_SERVER_KEY` (preferred) or `MIDTRANS_SERVER_KEY` only at process runtime.

```sh
export MIDTRANS_SERVER_KEY="$(your-secret-manager-command-to-read-the-sandbox-key)"
export MIDTRANS_ENV=sandbox
node scripts/audits/midtrans-status-check.mjs > midtrans-status-evidence.csv
```

The execution environment must inject the existing secret as `STAGING_MIDTRANS_SERVER_KEY` or `MIDTRANS_SERVER_KEY`; the script does not read a `.env` file and does not persist the key. If the secret currently exists only in Supabase Edge Function secrets, it is not automatically available to a GitHub Actions runner; reuse it through the approved secure secret bridge rather than copying or exposing it.

## Safety behavior

- Only the sandbox endpoint is hard-coded; the utility rejects `MIDTRANS_ENV` values other than `sandbox`.
- Requests are sequential GET calls with a 10-second timeout and no automatic retries.
- The script never prints the Authorization header, Server Key, `signature_key`, or raw provider response/error body.
- A matching HTTP 200 response is accepted only when the returned `order_id` equals the requested order ID, `gross_amount` equals the expected Rp60,000, and `currency` is `IDR`.
- HTTP 404 is recorded as `NOT_FOUND_AT_CHECK_TIME`. It must not be interpreted as proof that the transaction never existed or as a terminal failed/expired state.
- HTTP 401 is recorded as `AUTHENTICATION_ERROR`; confirm sandbox key/environment and required read permission without exposing the key.
- Other HTTP, network, timeout, and response mismatch outcomes remain unresolved and require review.
- This is a status lookup only. Do not call cancel, expire, refund, charge, Snap create, or any other write endpoint as part of this reconciliation.

## Interpretation and next actions

1. Match each result by exact `order_id`; verify amount and currency from the official response before accepting it as evidence.
2. Keep `pending`, `capture`, `settlement`, `deny`, `cancel`, `expire`, `failure`, and refund statuses distinct. Do not map all non-settlement responses to “failed”.
3. Treat `capture` and `settlement` as successful payment states according to the payment method and Midtrans status semantics; `settlement` is the explicit settled state.
4. If a response is missing, mismatched, or not found, retain the D’Lice local row as unresolved pending manual review. Do not retry payment creation or alter local status.
5. Store the sanitized CSV and export/check timestamp as external evidence. Do not create a payout/bank settlement record from transaction status alone.
6. Preserve the legacy webhook until all 18 intents and four orphan sales have an auditable disposition.

## Current execution status

- Script and unit tests are committed to the audit branch for review.
- No status API calls were made from ChatGPT: connected tools cannot read secret values or execute arbitrary code inside the existing Supabase/GitHub secret environment.
- No staging database writes, migration, Edge Function deployment, secret changes, transaction mutation, merge, or production changes were performed.
