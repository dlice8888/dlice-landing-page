# Domain 17 — Integration Provider Release Gates

**Current state: PARTIAL / adapters and contracts only. No provider deployment or payout authorization.**

## Midtrans POS webhook

- The new `pos-midtrans-webhook` endpoint accepts POST only, rejects browser Origin, validates the raw notification signature against configured rotation keys, resolves the payment intent by provider order ID from the server database, verifies exact amount/order identity, hashes the raw body, and applies the event through `pos_apply_provider_event_atomic`.
- The webhook does not create payment intents, sales, tenders, receipts, or refunds. POS payment-intent creation remains retired/fail-closed until Domain 02 #452 has a safe retirement path and all legacy pending sales have authoritative status.
- Before deployment, set the Supabase function's `verify_jwt=false` only for this signed webhook endpoint; keep HMAC signature verification mandatory. Configure the Midtrans Signature Secret Key in Staging secrets; never put it in browser config or logs.
- Do not deploy or activate the webhook until the 22 legacy pending Midtrans sales are reconciled, the exact POS migration dependency is accepted, and an authenticated event test is approved.

## Xendit payroll payout v3

- Network dispatch is disabled by default. The adapter requires explicit test-network enablement and a development-key prefix; unit tests use mocked fetch and make no provider requests.
- One payout is emitted per approved payroll item, never one aggregate payout to a shared beneficiary. Provider event evidence is verified against server-owned tenant/payment scope and exact amount/currency/reference; mismatches are retained as exceptions.
- Payroll provider webhook exception and Finance clearing SQL remain design drafts under `docs/implementation/sql`. They are not active migrations or members of the pgTAP replay suite.
- Before activation: complete HR/Finance schema migrations through Supabase CLI, tenant A/B RLS and ACL tests, Xendit merchant onboarding and MONEY-OUT permission, development webhook callback-token configuration, exact-head disposable replay/pgTAP, and independently reconciled bank-statement evidence.
- No live payout, production key, beneficiary fixture, bank statement import, hosted DDL or production deployment is authorized by this PR.

## Shared release boundary

- This PR adds no second workflow YAML. Existing master acceptance remains the only workflow.
- No release gate is opened. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until protected P01–P15 and authenticated E6 pass on the same exact SHA.
