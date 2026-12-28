# Verified supplier settlement evidence — release notes

## Scope

The Domain 07 Staging candidate adds byte-verified evidence for supplier payment settlement. The verifier authenticates the caller, resolves tenant and branch scope from the supplier payment record, bounds request and evidence size, validates file signatures/MIME, hashes the actual bytes, and stores the object in the private `dlice-supplier-invoice-proofs` bucket.

The database RPC accepts only the service-role path after Edge Function authorization. It binds the evidence object path to tenant, branch, idempotency key and digest; checks payment/invoice/AP-posting amount and provider-reference consistency; enforces active Finance permission and branch assignment; and rejects self-reconciliation by payment execution, invoice approval, AP preparation or AP posting actors.

The legacy caller-supplied-hash reconciliation RPC is revoked by the candidate migration.

## Migration

- Candidate migration: `20261228120000_procurement_supplier_settlement_verified_evidence.sql`
- Migration is pending hosted Staging reconciliation.
- No hosted migration dry-run or apply is authorized by this document.
- No Production schema or data changes are included.

## Rollout sequence

1. Rebase the candidate onto the current Staging head and preserve the migration filename/version.
2. Run exact-head disposable PostgreSQL 17/Supabase migration replay.
3. Run pgTAP settlement tests and Deno proof-byte validation tests.
4. Deploy the Edge Function only after the Staging function configuration and required secrets are verified.
5. Verify private bucket behavior, invalid MIME/signature/oversize rejection, tenant/branch isolation, idempotent retry and conflicting retry rejection.
6. Reconcile supplier invoice, AP posting, supplier payment, settlement evidence metadata and immutable audit event.
7. Keep the PR draft until the above evidence is attached and the separately approved hosted migration process completes.

## Explicit non-goals

This is manual bank-statement evidence verification, not a live bank API integration. It does not activate Midtrans/Xendit provider calls, initiate payouts, fabricate supplier transactions, or authorize Production rollout.
