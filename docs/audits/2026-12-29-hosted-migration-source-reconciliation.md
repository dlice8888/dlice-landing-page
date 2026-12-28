# Hosted Staging migration source reconciliation — 2026-12-29

## Scope and safety

- Supabase project: `higoadrzxnhzbbwhdbmh` (`dlice-staging`, `ap-southeast-1`, PostgreSQL 17.11.0.003, `ACTIVE_HEALTHY`).
- Git source branch: `staging`, current candidate at audit time: `9f836e3329a1ab69051304df7c370694728b2db3`.
- Source inventory: 185 SQL migration files in `supabase/migrations`.
- Hosted migration history: 180 applied versions; latest applied version `20261222144721` (`dlc_hq_shared_daily_sku_capacity`).
- Source/history delta: exactly five source migrations are not present in hosted migration history; remote-only versions: 0; missing-required source versions: 0 (based on the complete source and hosted version inventories).
- No hosted dry-run was performed and no hosted migration was applied. No business data was changed. Production was not accessed or modified.

## Exact five pending migrations

| Version | Source file | Blob SHA | Intended scope |
|---|---|---|---|
| 20261129170000 | `20261129170000_catalog_publication_active_product_guard.sql` | `8ab407168f28a2bfb731ee74875390c20fca432f` | Owner-approved catalog publication must reject inactive/mismatched global products; server-only global product master grants. |
| 20261223160000 | `20261223160000_reseller_payment_lifecycle_settlement_finance.sql` | `bd81e5a8b34e76c90b207e5dcab3ef22b7e77534` | Separate reseller payment ledger, idempotency, settlement linkage, immutable receipt snapshots and Finance posting boundaries. |
| 20261224120000 | `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql` | `d3463e17ccb76f14b3d1b8fa5b0cdb9ce8611805` | Delivery proof-of-delivery, branch recognition and reseller fulfillment accounting contracts. |
| 20261227162100 | `20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql` | `958b06e93bb038a8ea197c59d1950830639230fa` | Strict JSON-boolean Platform Owner claim handling and hardened Owner branch-assignment authorization. |
| 20261228120000 | `20261228120000_procurement_supplier_settlement_verified_evidence.sql` | `f28e8d38a303f21c22b4d977d1c9fedbfc79a3b9` | Private supplier invoice evidence object, byte-verification metadata, and verified settlement RPC; disables legacy caller-supplied-hash reconciliation path. |

## Security finding confirmed against live Staging

Read-only SQL inspection of `public.pos_resolve_tenant_account_type(uuid)` shows the hosted function currently evaluates:

`coalesce(auth.jwt() -> 'app_metadata' ->> 'platform_owner', 'false') = 'true'`

The function is `SECURITY DEFINER`, has empty `search_path`, and ACLs are currently `anon=false`, `authenticated=true`, `service_role=false`. The active tenant membership check is present. However, the text extraction accepts a JSON string `"true"`, not only the trusted JSON boolean `true`. This is a real hosted Staging source/history gap until version `20261227162100` is applied after a reviewed dry-run.

The pending forward migration changes the check to require `jsonb_typeof(...)= 'boolean'` and equality to `'true'::jsonb`. A new pgTAP runtime regression was added in commit `9f836e3329a1ab69051304df7c370694728b2db3` to test:
1. JSON string `"true"` cannot bypass active tenant membership.
2. JSON boolean `true` bypasses membership but still requires an active/trial tenant.
3. Missing `auth.uid()` is rejected before tenant lookup.

Exact-head disposable replay for that commit is queued behind the prior staging acceptance run. These new runtime assertions are not yet reported PASS.

## Remaining security warning

Supabase Security Issues reports leaked-password protection disabled. This is an Auth configuration setting, not one of the five SQL migrations; it remains a separate staging configuration gap. The authenticated SECURITY DEFINER lint warning for the tenant resolver is intentional only while its authenticated-only ACL and internal caller/membership checks remain verified.

## Release decision

- Source inventory: 185.
- Hosted applied: 180.
- Pending: 5.
- Remote-only: 0.
- Hosted dry-run: NOT RUN (separate explicit approval required).
- Hosted apply: NOT RUN (separate explicit approval required).
- Authenticated E6: NOT READY.
- Tenant/public routing release gates: remain closed.
- Do not mark this migration delta DONE until a dry-run is explicitly authorized, reviewed, and then the exact approved apply is separately authorized and reconciled.
