# Midtrans sandbox status lookup runbook — 2026-11-30

## Goal
Query the official Midtrans GET Status API for the 18 exact pending QA order IDs without creating, changing, canceling, expiring, or refunding transactions. The primary execution path is the dedicated **Midtrans Status Audit** view inside the authenticated D’Lice Owner workspace. It calls the staging Edge Function with the existing Owner session; the function uses the existing Supabase Edge runtime secret.

## Primary execution path: Supabase staging Edge Function
- Project: `higoadrzxnhzbbwhdbmh`
- Function: `midtrans-status-audit`
- Status: ACTIVE v8; `verify_jwt=true`
- Secret: existing `MIDTRANS_SERVER_KEY` in the Supabase Edge runtime; never retrieve or copy it into GitHub, a local shell, source code, or chat.
- Authorization: current Supabase session for Platform Owner; `app_metadata.platform_owner` must be JSON boolean `true`.
- Scope: function-owned fixed allowlist of the exact 18 order IDs; no caller-supplied IDs.

Preferred: open **Midtrans Status Audit** in the D’Lice Owner workspace, select **Periksa 18 order**, confirm the read-only prompt, wait for the 18 results, and use **Unduh CSV hasil audit** to export the evidence. The view requires both the Owner application profile and `app_metadata.platform_owner === true` in the current session.

Fallback: invoke from the authenticated Owner application using its existing Supabase client:

```ts
const { data, error } = await supabase.functions.invoke(
  "midtrans-status-audit",
  {
    body: {
      confirm: "READ_ONLY_STATUS_LOOKUP_18_FIXED_ORDERS",
    },
  },
);

if (error) throw error;
console.table(data.rows);
```

The function performs only Midtrans sandbox GET status requests. It returns sanitized provider fields and does not write to D’Lice or Midtrans. Export the returned 18 rows and provide them as reconciliation evidence; do not include credentials or session tokens.

## Official API contract
- Method: `GET`
- Endpoint: `https://api.sandbox.midtrans.com/v2/{order_id}/status`
- Authentication: HTTP Basic using `ServerKey:` (empty password)
- Captured fields: `order_id`, `transaction_id`, `transaction_status`, `fraud_status`, `gross_amount`, `currency`, `settlement_time`, `checked_at`, HTTP status, and local result classification. `FOUND` requires currency `IDR` to be present and match.
- Official docs: https://docs.midtrans.com/docs/get-status-api-requests
- API reference: https://docs.midtrans.com/reference/get-transaction-status
- Authorization details: https://docs.midtrans.com/docs/api-authorization-headers

## Optional operator-runner fallback
The Node utility in `scripts/audits/midtrans-status-check.mjs` is retained for a separately approved operator environment that already has a secure secret injection path. It is not the primary route and must not be used to copy the Supabase Edge secret into GitHub Actions or a developer shell. The attempted GitHub Environment route did not inject the key and was removed before any provider request.

If an approved external secret manager already supplies `STAGING_MIDTRANS_SERVER_KEY` to an isolated runner, the utility can be used there with `MIDTRANS_ENV=sandbox`. Never pass the key as a command-line argument or commit it to a file.

## Safety and interpretation
- Only the sandbox endpoint is hard-coded; the utility rejects `MIDTRANS_ENV` values other than `sandbox`.
- Requests are GET only, sequential, with a 5-second per-request timeout and no automatic retries; this bounds the 18-order batch to about 95 seconds plus provider processing.
- The script/function never prints the Authorization header, Server Key, `signature_key`, or raw provider response/error body.
- A matching HTTP 200 is accepted only when exact `order_id`, expected Rp60,000 gross amount, and `IDR` currency match.
- HTTP 404 is `NOT_FOUND_AT_CHECK_TIME`; it is not proof the transaction never existed and is not a terminal failed/expired state.
- HTTP 401 is `AUTHENTICATION_ERROR`; verify the configured sandbox credential through its secret manager without exposing it.
- Other HTTP, network, timeout, and response mismatch outcomes remain unresolved and require review.
- Keep `pending`, `capture`, `settlement`, `deny`, `cancel`, `expire`, `failure`, and refund statuses distinct. Do not map every non-settlement response to “failed”.
- A transaction status is not payout/bank settlement evidence. Do not create a payout or bank settlement record from it.
- Preserve the legacy webhook until all 18 intents and four orphan sales have auditable dispositions.

## Current execution status
- The staging Edge Function is deployed and active as v4; its JWT verification is enabled and its CORS allowlist supports the Supabase client's `x-client-info` header.
- A first authenticated Owner invocation returned 18 HTTP 200 rows classified RESPONSE_MISMATCH with blank provider fields. Staging v8 adds sanitized mismatch diagnostics; rerun from the latest Preview once available.
- No local pending row has been changed, no migration was run, and no production resource was modified.
