# Domain 15 — Owner branch assignment source reconciliation

Date: 2026-12-27  
Target: Supabase Staging project `higoadrzxnhzbbwhdbmh` (read-only inspection only)

## Finding

The current Staging database function `public.dlice_save_branch_assignment_audited(uuid,uuid,uuid,uuid,text,date,date)` is:

- `SECURITY DEFINER` with `search_path=""`;
- executable by `service_role` only (no `PUBLIC`, `anon`, or `authenticated` execute grant);
- gated by an active `admin_profiles.role='owner'` profile and `auth.users.raw_app_meta_data -> 'platform_owner' = 'true'::jsonb`;
- audited through `admin_audit_logs`.

The applied source migration `20261124121124_atomic_branch_assignment_audit.sql` describes an earlier `SECURITY INVOKER` implementation and extracts the claim as text. The hosted function and source replay therefore diverge even though the migration-history count does not expose the difference.

## Forward correction

- The original PR #482 candidate `20261130121102_harden_owner_branch_assignment_json_boolean.sql` is preserved byte-for-byte under `docs/migration-source-archive/20261130/`.
- New active forward migration `20261227162100_harden_owner_branch_assignment_json_boolean_forward.sql` restores the observed hardened Owner function to disposable replay and adds explicit non-null validation for `p_starts_on`.
- New pgTAP contract verifies definer mode, empty search path, JSON boolean semantics, service-role-only ACL, required start date and audit evidence.

## Migration inventory impact

- Current Staging baseline: 182 source versions / 180 remote history rows; source-only pending versions `20261223160000` and `20261224120000`.
- This Domain 15 candidate adds one forward source version. Candidate inventory becomes **183 source / 180 remote**, with three source-only versions until a separately approved migration window.
- This is a deliberate provenance correction, not a claim of 182/182. Do not rewrite the already-applied `20261124121124` migration or edit `schema_migrations` directly.

## Safety status

No hosted DDL, migration application/repair, Auth metadata update, branch assignment, identity mutation, business fixture, Edge deployment, release-flag change or Production mutation was performed. Keep both release flags false. The new migration remains a PR candidate until exact-head disposable replay and protected acceptance pass and the user explicitly authorizes Staging execution.
