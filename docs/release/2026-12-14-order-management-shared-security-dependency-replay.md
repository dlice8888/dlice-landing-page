# 14 Dec 2026 — Order Management shared security dependency replay

This note records the disposable-CI dependency sources received by the Order Management candidate branch.

## Source files received

- `20261205100000_pos_historical_cash_finance_approval_gate.sql` — Finance-owned, audited approval-gated historical Cash repair RPC and related approval-ledger transitions; sourced from Finance owner PR #216.
- `20261212164649_20261212110000_revoke_server_only_table_client_grants_and_add_pos_tenant_policy_rpc.sql` — server-only table grants and authenticated tenant account-type resolver.
- `20261212190957_security_grant_and_definer_hardening.sql` — deny-all table grant revocation and fixed-search-path tenant resolver hardening.
- `20261212191158_stock_service_definer_search_path_hardening.sql` — fixed empty search_path for service-role stock SECURITY DEFINER functions.
- Matching pgTAP contracts, including the default function EXECUTE ACL matrix and historical Cash approval gate.

## Validation

- Exact Order Management candidate HEAD `c7e3dc1fc9e532a94a541193bae1980492f17e93` is being checked through disposable local Supabase migration replay, CRM/HR/security pgTAP replay, and repository quality checks.
- The source files are included for dependency completeness and replay only. This change does **not** apply migrations to shared Supabase Staging or Production.
- Do not edit `supabase_migrations.schema_migrations` or reapply a version already recorded in Staging.
- The historical Cash RPC remains gated by Finance Controller approval, open fiscal period, separation of duties, allowlisted historical transactions and audit evidence. This is not authorization to backfill the seven historical sales.

## Scope boundaries

- Order Management remains the canonical owner of `supabase/functions/dlice-orders/index.ts`.
- The #181 cross-tenant manual-payment migration is not included. Its current implementation enables bank transfer/QRIS for Standard as well as Reseller and retires new Midtrans intent creation; that conflicts with the confirmed channel policy (Standard non-cash Midtrans; Reseller bank transfer/static QRIS with HQ approval).
- Staging CORS allowlist configuration is a separate runtime dependency and is not changed by this source-replay note.
