# Procurement supplier settlement proof verification — 2026-12-12

## Scope
This candidate implements a server-side byte-verification and independent Finance review flow to replace the previous caller-supplied SHA-256 settlement evidence contract. The SQL is retained as a draft until a repository checkout can generate the migration filename with `supabase migration new`; it is not yet an applied or replayed migration.

## Runtime flow
1. A Finance Controller/Clerk with active Finance permission and branch assignment authenticates with Supabase Auth and submits the supplier payment ID, idempotency key, confirmed bank-statement amount/reference, and proof file to `procurement-settlement-byte-verify`.
2. The Edge Function resolves the actor from the bearer token and resolves tenant, branch, invoice, AP posting, amount, and payment reference from the stored payment record. It does not accept tenant or branch IDs from the browser.
3. The Edge Function independently verifies active Finance membership, branch/job assignment, and separation-of-duties before storing proof bytes. The SQL RPC repeats the authorization, scope, and SoD checks.
4. The uploaded private object is bounded to 5 MiB, its MIME is detected from file signatures, and SHA-256 is computed from the actual byte stream. The deterministic object path includes tenant, branch, idempotency key, and computed digest.
5. The Edge Function uploads to the existing private `dlice-supplier-invoice-proofs` bucket and calls the service-role-only `procurement_reconcile_supplier_payment_verified` RPC. The RPC validates the deterministic path, file metadata, confirmed amount/reference, active Finance scope, and maker-checker separation; it records the evidence metadata and audit event before marking the invoice paid.
6. Duplicate retries re-download and re-hash an existing deterministic object before allowing the idempotent RPC retry. A failed new database reconciliation attempts to remove only the object uploaded by that request.

## What this does and does not prove
- It proves that the evidence bytes stored in private Storage are the bytes whose SHA-256, MIME, and size are recorded by the server.
- It requires an independent Finance reconciler to attest that the amount and provider/bank reference read from the bank statement match the executed supplier payment.
- The current system does **not** integrate directly with a bank or payment-provider settlement API. The recorded method is explicitly `manual_bank_statement`; do not describe it as provider-confirmed settlement.
- The old caller-hash RPC is revoked for `service_role`, `authenticated`, `anon`, and `public`; the new verified RPC is executable only by `service_role`. The service-role key remains server-only.

## Storage and data safety
- Reuses the existing private `dlice-supplier-invoice-proofs` bucket; no public bucket or client Storage policy is added.
- Object prefix: `tenants/{tenant_id}/branches/{branch_id}/settlement-proofs/{idempotency_key}-{sha256}.{extension}`.
- Accepted formats: PDF, JPEG, PNG, WebP; maximum 5 MiB.
- The migration refuses to proceed if legacy settlement rows exist, because they require explicit evidence review rather than automatic promotion to verified status.
- No staging or production migration has been applied by this source change.

## Acceptance required
- Exact-head Free quality checks and disposable migration replay, including the expanded pgTAP settlement ACL/SoD/path assertions.
- Deno type-check and adversarial proof-byte tests (oversize stream, empty body, malformed signature, MIME mismatch, deterministic path, duplicate retry).
- Authenticated staging E2E with an Owner-provisioned independent Finance Controller/Clerk and a separate payment executor/AP poster/invoice approver.
- Reconcile private Storage object metadata/hash, settlement row, invoice paid status, AP posting, payment row, and audit event.
- No provider settlement E6 until an authoritative bank/provider API integration is implemented and independently verified.

## Migration generation status
- SQL source is currently in `docs/implementation/sql/PROCUREMENT_SETTLEMENT_EVIDENCE_VERIFICATION_DRAFT.sql`, not in `supabase/migrations/`.
- The working environment has GitHub file APIs but no repository checkout or Supabase CLI executable. To comply with the repository's migration provenance rule, do not invent a migration filename or copy this draft into the migrations directory manually.
- Before merge, create the migration with the official Supabase CLI in the repository checkout, copy this reviewed SQL into the generated file, add the pgTAP assertions to `supabase/tests/procurement_supplier_payment_settlement.test.sql`, and run exact-head disposable replay.
- Until that step is completed, the new Edge Function's RPC is intentionally unavailable in staging and this branch must remain draft. No staging migration or Edge Function deployment has been performed.
