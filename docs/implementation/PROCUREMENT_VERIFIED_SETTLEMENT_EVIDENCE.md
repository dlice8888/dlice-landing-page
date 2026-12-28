# Verified supplier settlement evidence — release notes

## Scope

The Domain 07 Staging source includes byte-verified evidence for supplier payment settlement. The verifier authenticates the caller, resolves tenant and branch scope from the supplier payment record, bounds request and evidence size, validates file signatures/MIME, hashes the actual bytes, and stores the object in the private `dlice-supplier-invoice-proofs` bucket.

The database RPC accepts only the service-role path after Edge Function authorization. It binds the evidence object path to tenant, branch, idempotency key and digest; checks payment/invoice/AP-posting amount and provider-reference consistency; enforces active Finance permission and branch assignment; and rejects self-reconciliation by payment execution, invoice approval, AP preparation or AP posting actors.

The legacy caller-supplied-hash reconciliation RPC is revoked by the source migration.

## Migration

- Candidate migration: `20261228120000_procurement_supplier_settlement_verified_evidence.sql`
- This migration is present in the Staging source tree but remains pending in hosted Staging migration history.
- No hosted migration dry-run or apply is authorized by this document.
- No Production schema or data changes are included.

## Rollout sequence

1. Reconcile the current source migration against hosted Staging migration history and preserve its exact version/blob identity.
2. Run exact-head disposable PostgreSQL 17/Supabase migration replay.
3. Run pgTAP settlement tests and Deno proof-byte validation tests.
4. Verify Staging Edge Function configuration and required secrets before any approved deployment.
5. Verify private object storage, invalid MIME/signature/oversize rejection, tenant/branch isolation, idempotent retry and conflicting retry rejection.
6. Reconcile supplier invoice, AP posting, supplier payment, settlement evidence metadata and immutable audit event.
7. Keep hosted apply and release acceptance blocked until the separately approved migration process and runtime evidence complete.

## Explicit non-goals

This is manual bank-statement evidence verification, not a live bank API integration. It does not activate Midtrans/Xendit provider calls, initiate payouts, fabricate supplier transactions, or authorize Production rollout.
