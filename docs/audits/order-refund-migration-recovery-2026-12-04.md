# Order and refund migration source recovery

Date: 2026-12-04  
Target: `staging`  
Status: source recovery candidate; **not approved for application to Supabase staging or production**.

## Scope

This change restores the original SQL source bodies for the two migration versions already recorded in the staging migration ledger:

- `20261129104922_20261129100000_order_management_workflows.sql`
- `20261129104925_20261129153000_refund_request_atomic.sql`

The files are restored to make the repository source tree auditable and to support deterministic replay/provenance comparison. Restoring a source file does not authorize applying it again, creating a replacement migration, or changing the applied migration ledger.

## Release and safety gates

1. Compare each recovered source body with the archived/applied SQL and record raw and normalized checksums.
2. Verify dependencies, FK/index definitions, grants, RLS policies, function ownership, and SECURITY DEFINER search paths.
3. Replay the full migration set against a disposable local PostgreSQL/Supabase environment.
4. Run focused order cancellation, refund idempotency, separation-of-duties, tenant isolation, and Finance compensation tests.
5. Obtain independent review and exact-head CI success before considering any staging mutation.

No staging migration is executed by this PR. Production remains audit-only. Tenant-isolation and public-routing release flags remain disabled.
