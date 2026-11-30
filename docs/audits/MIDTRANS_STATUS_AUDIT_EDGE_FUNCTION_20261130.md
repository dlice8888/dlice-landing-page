# Midtrans status reconciliation through the staging Edge runtime

## Why this route is used

The Midtrans Server Key already exists in the Supabase staging Edge Function environment as `MIDTRANS_SERVER_KEY`. GitHub Actions' `staging` Environment did not inject a corresponding Midtrans key, so the attempted GitHub-runner path was stopped before any Midtrans request. No secret was copied or recreated.

The read-only lookup is therefore hosted inside Supabase staging, where the existing `MIDTRANS_SERVER_KEY` is already available. No GitHub secret is required.

## Deployed staging function

- Project: `higoadrzxnhzbbwhdbmh`
- Function: `midtrans-status-audit`
- Version: `4`
- Status: `ACTIVE`
- Gateway JWT verification: `true`
- Midtrans environment: sandbox only
- Server Key source: existing Edge runtime secret `MIDTRANS_SERVER_KEY`
- Request method: authenticated `POST` to the function; the function itself performs only Midtrans `GET /v2/{order_id}/status` requests.
- Authorization: valid Supabase user session plus `app_metadata.platform_owner === true`.
- Scope: fixed allowlist of the exact 18 unresolved order IDs; clients cannot submit arbitrary order IDs.
- Data writes: none. The function does not access service-role credentials, the database, or any mutation endpoint.
- The authenticated Owner workspace now exposes a dedicated **Midtrans Status Audit** view. It is visible only when both the application profile is Owner and the current session has `app_metadata.platform_owner === true`; the Edge Function independently repeats the server-side check.
- Response: sanitized status fields only; no Authorization header, Server Key, signature key, or raw provider response is returned. A result is accepted only when exact `order_id`, gross amount Rp60,000, and currency `IDR` all match.
- CORS preflight allows Supabase client's `x-client-info` header in addition to authorization, apikey, and content-type, preventing browser invocation from failing before JWT validation.
- Each provider GET has a 5-second timeout to keep the fixed 18-order batch within a bounded Edge request duration.

## Invoke from the authenticated D'Lice Owner application

Use the existing authenticated Supabase client from the Owner session. Do not create a new key and do not copy the Server Key.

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

The call requires the logged-in Platform Owner account whose `app_metadata.platform_owner` is the JSON boolean `true`. It returns 18 sanitized rows with `order_id`, `transaction_id`, `transaction_status`, `fraud_status`, `gross_amount`, `currency` (when supplied by provider), `settlement_time`, `checked_at`, HTTP status, and result classification.

The confirmation string is an explicit guard against accidental invocation. The function will reject any other body.

## Interpretation

- `FOUND`: exact order ID and expected Rp60,000 gross amount matched. Use provider status/fraud fields as returned.
- `NOT_FOUND_AT_CHECK_TIME`: Midtrans returned HTTP 404 at the check timestamp. This is not proof the transaction never existed and is not a terminal failed/expired status.
- `AUTHENTICATION_ERROR`, `HTTP_ERROR`, `REQUEST_ERROR`, `RESPONSE_MISMATCH`: unresolved; do not change the D'Lice transaction.
- No local intent/sale status is updated by this function. No tender, receipt, Finance journal, settlement, or webhook event is created.

## Verification and outstanding work

- Supabase confirms the function is ACTIVE v8 with `verify_jwt=true`; v4 additionally allows the Supabase client metadata header and v2 rejects provider responses whose currency is not `IDR`.
- The existing `midtrans-pos-webhook` remains ACTIVE and unchanged.
- The existing `pos-midtrans-payment` function remains unchanged.
- GitHub Actions runner path was removed after its staging GitHub Environment was confirmed not to inject a Midtrans key; its failed guard stopped before calling Midtrans.
- A first authenticated Owner invocation returned 18 HTTP 200 rows classified RESPONSE_MISMATCH with blank provider fields. Staging v8 adds sanitized mismatch diagnostics. Repeat the audit from the latest Preview after it is available; the ChatGPT connector does not possess the Owner JWT.
- This status lookup is not payout/bank settlement evidence and does not complete E6 reconciliation.
