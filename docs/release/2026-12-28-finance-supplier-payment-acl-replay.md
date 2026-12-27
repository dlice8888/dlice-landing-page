# Finance supplier payment RPC ACL replay correction — 2026-12-28

## Scope

This is a source-only forward correction within migration `20261223160000` (Reseller payment lifecycle / Finance). It pins the service-role EXECUTE ACL for the Procurement AP reconciliation RPC after the complete migration chain:

- `public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)`
- `anon`: EXECUTE revoked
- `authenticated`: EXECUTE revoked
- `PUBLIC`: EXECUTE revoked
- `service_role`: EXECUTE granted

The migration fails closed if the expected function signature is absent. It does not broaden browser access or alter the function body.

## Evidence and reason

The consolidated disposable replay reported a failure in `supabase/tests/default_function_execute_acl.test.sql`: the callable function `procurement_reconcile_supplier_payment(uuid,text,text,uuid)` was missing `service_role EXECUTE` in the replayed database.

A read-only catalog query against current Staging reports the intended state: owner `postgres`, service_role EXECUTE true, anon false, authenticated false, SECURITY INVOKER, and empty search_path. The strict pgTAP assertions remain unchanged. The source-only Finance migration now explicitly reasserts this ACL after all preceding function migrations.

## Migration disposition

- Existing version retained: `20261223160000`.
- No new migration version introduced.
- No already-applied migration edited.
- No hosted SQL or migration apply performed.
- Source-only migration remains pending explicit release approval.
- Production unchanged.

## Acceptance

Require fresh exact-head CI on the PR commit:
1. static checks and migration documentation contract;
2. full disposable migration replay;
3. CRM and Branch Operations disposable replay suites;
4. PostgreSQL 17 backup/restore rehearsal;
5. 150-branch tenant-scoped concurrency test.

Protected P01–P15 and authenticated E6 are separate gates and must not be inferred from this local ACL correction.
