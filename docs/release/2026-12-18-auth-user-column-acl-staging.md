# Staging Auth identity column ACL repair

## Applied migration

- Project: `higoadrzxnhzbbwhdbmh` (Staging only)
- Migration: `20261218134320_revoke_legacy_ordering_client_grants`
- Applied after explicit Staging mutation confirmation on 2026-12-18.
- Production was not changed.

## Scope

The migration:
1. Revokes direct `PUBLIC`, `anon`, and `authenticated` privileges on 12 server-only ordering, payment, notification, audit, and rate-limit tables.
2. Preserves `service_role` SELECT/INSERT/UPDATE/DELETE on those 12 tables.
3. Grants `service_role` column-level SELECT on only `auth.users.id`, `email`, `email_confirmed_at`, `raw_app_meta_data`, and `raw_user_meta_data`.
4. Does not grant table-wide SELECT on `auth.users`, and does not grant access to `encrypted_password`, `phone`, `phone_confirmed_at`, or `last_sign_in_at`.
5. Verifies that `anon` and `authenticated` cannot SELECT `auth.users.id`.

## Staging verification

- 12/12 target tables: direct client ACL denied.
- 12/12 target tables: service-role DML preserved.
- 12/12 target tables: RLS enabled.
- Five required Auth identity columns: service-role SELECT granted.
- Sensitive Auth columns and client Auth identity access: denied.
- Supabase migration history: 164 total rows; latest version `20261218134320`.

## Acceptance evidence

- Read-only tenant probes P01-P09: PASS 9 / FAILED 0 / BLOCKED 0 / SKIPPED 0 (workflow run 50307771805).
- Authenticated Platform Owner → HR onboarding: PASS; one active Cashier employee, membership, branch assignment, hire event, and audit event persisted (workflow run 50308004143).
- POS/KDS/Inventory/Finance E6 remains BLOCKED because the current QA-only product is intentionally rejected by tenant catalog publishing. No guard was weakened. Failed-run raw-material seed movements were compensated with audited adjustment-out movements; pre-test balances restored.
- Exact disposable migration replay and local Auth/HR runtime replay are still pending final PASS.

## Release posture

Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`. This ACL repair does not certify full tenant isolation or the POS/Finance E6 transaction path.
