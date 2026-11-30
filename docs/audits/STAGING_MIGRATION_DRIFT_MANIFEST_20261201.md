# Staging migration drift manifest — 2026-12-01

## Scope and safety

- Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only.
- Evidence collected read-only on 2026-12-01.
- No migration was applied, repaired, marked applied, or deleted.
- Production remains audit-only.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- This is a drift manifest, not an authorization to replay SQL.

## Migration inventory

- Repository branch at audited head: 112 migration SQL files (repository inventory previously collected for this candidate).
- Staging `supabase_migrations.schema_migrations`: 111 applied entries (confirmed by SQL count).
- Four source migration versions below are absent by exact version in staging history.
- Four absent versions must not be replayed until dependencies, live object definitions, policies, and data effects are reviewed.
- A matching migration name under a different applied version is not proof of identical SQL. The 14 alternate-version/name matches remain UNVERIFIED until checksums and resulting objects are compared.

| Source version | File | Blob SHA | Initial disposition |
| --- | --- | --- | --- |
| 20261129133000 | `20261129133000_pos_single_cash_tender_allocation.sql` | `c69760fe13350d739f4b7e3d95a5f7258355b0fb` | DRIFT / superseded by later checkout function revision; compare live function before deciding |
| 20261130121101 | `20261130121101_pos_hq_manual_payment_cross_tenant.sql` | `321ed6c759c8f2c83dcd4a70b527f4e8a7811dcb` | MISSING exact version; live POS payment functions materially differ |
| 20261130121102 | `20261130121102_harden_owner_branch_assignment_json_boolean.sql` | `5e9da8de51648ad06d663a67972586956cf03195` | MISSING exact version; live Owner claim check is legacy string-based |
| 20261130121103 | `20261130121103_pos_cash_tender_single_atomic_finalize.sql` | `49e3fc3695461c6e6245c1b5edb4dde6389159a8` | MISSING exact version; final cash tender allocation behavior needs replay/test proof |

## Live staging function drift observed

Read-only `pg_get_functiondef` inspection found:

1. `public.enforce_pos_tenant_payment_policy()` in staging still accepts `midtrans`, checks `account_type`, and restricts manual bank/QRIS to reseller. Source migration `20261130121101` instead permits only `cash`, `bank_transfer`, and `qris`, checks HQ payment configuration, and resets non-cash payment state to pending.
2. `public.pos_create_order_with_fulfillment_atomic(...)` in staging still contains the Midtrans payment path and the `POS_MANUAL_PAYMENT_RESELLER_ONLY` branch. Source migration `20261130121101` replaces this with the manual-payment-only method allowlist and explicit non-cash split-tender rejection.
3. `public.dlice_save_branch_assignment_audited(...)` in staging uses `coalesce(raw_app_meta_data->>'platform_owner','false') = 'true'`, which treats the claim as text. Source migration `20261130121102` requires the JSON boolean expression `raw_app_meta_data->'platform_owner' = 'true'::jsonb`.
4. `public.erp_create_pos_sale_idempotent(...)` is present in staging, but presence alone does not prove it matches either cash-allocation migration. Its full definition must be compared against the source before migration ordering is selected.

These are substantive behavior differences, not just migration-history bookkeeping. Do not mark these migrations as applied manually.

## Required next verification before staging migration

1. Retrieve and checksum every source migration and every applied migration with an alternate version/name match.
2. Build a version-to-content equivalence map; classify each as EXACT_EQUIVALENT, DIFFERENT_CONTENT, OBJECT_ALREADY_PRESENT, MISSING, or CONFLICT.
3. Compare full live definitions, triggers, grants, RLS policies, constraints, indexes, and dependent RPCs for the four missing migrations.
4. Resolve checkout function ordering between `20261129133000` and `20261130121103`; apply only the final intended definition after proving no intermediate behavior is needed.
5. Replay the exact ordered manifest against a fresh disposable database and run POS/HQ payment, cross-tenant, Owner JSON-boolean, idempotency, tender, receipt, cash drawer, stock, KDS, and audit tests.
6. Only then schedule the staging migration window; run authenticated staging E2E and reconciliation afterward.

## Other current staging advisor findings

- Security: `public.products` has RLS enabled with no policies. Do not add a permissive policy without proving intended direct-client access; deny-by-default may be intentional.
- Auth: leaked-password protection is disabled; enablement requires a deliberate Auth configuration change and verification.
- Performance: advisor reports 313 foreign keys without covering indexes. Do not mass-create guessed indexes; inspect existing indexes, query plans, and workload first.

## Merge and runtime gates

- Exact candidate commit: `b1c4e82171bb7de4194bdc348df1a03a66ec778e`.
- Three GitHub Actions workflows for this SHA completed successfully: Free quality checks, Feature acceptance + HQ manual payment contracts, and Free CRM disposable migration replay.
- GitHub commit status still reports Vercel deployment rate-limited (retry in 24 hours); therefore no current-head Preview exists for authenticated Owner runtime acceptance.
- PR #183 remains Draft. Do not merge until the Preview/authenticated runtime and Midtrans read-only diagnostics have been exercised, the 18-order evidence is reconciled, and required review/branch gates are satisfied.
