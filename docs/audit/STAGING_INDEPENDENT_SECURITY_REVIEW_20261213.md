# Independent staging security review — 2026-12-13

**Project:** higoadrzxnhzbbwhdbmh  
**Staging branch SHA:** 025072999bc84e23d5fa2509485ab709e45fae9b  
**Review scope:** RLS, table ACL, tenant/branch access, SECURITY DEFINER, Auth leaked-password protection, migration provenance and branch protection. Read-only review; no security settings or policies changed.

## 1. Migration provenance crosswalk

- Live Supabase migration history: 142 applied, latest version 20261212164649.
- Current staging branch source directory: 136 SQL files. Version comparison: six DB-only records, no source-only versions.
- Canonical integration candidate branch reconcile/canonical-18-domains-20261212: 142 SQL source files, 142 unique versions; exact version-set comparison to live applied history: 142/142, no candidate-only and no DB-only versions.
- Six restored SQL source files are in the candidate branch and listed in APPLIED_MIGRATION_SOURCE_PROVENANCE_20261212.md.
- This proves version/name parity, not an independent byte-for-byte comparison against SQL bodies stored by Supabase. Supabase migration history exposes version/name metadata, not the original applied SQL body. The recorded MD5/byte counts in the candidate provenance document still require independent source archive review.
- Do not reapply any of the six already-applied migrations. Do not manually edit schema_migrations.

## 2. Three RLS-enabled tables with no policies

| Table | RLS | FORCE RLS | Policies | anon table privileges | authenticated table privileges | Assessment |
|---|---|---|---:|---|---|---|
| procurement_purchase_order_approval_policies | on | on | 0 | none | none | Default-deny for direct client; define service/API-only access explicitly. |
| procurement_purchase_order_transitions | on | on | 0 | none | none | Default-deny for direct client; define service/API-only access explicitly. |
| products | on | off | 0 | none | none | Default-deny for direct client because no client table privileges; confirm server-side catalog reads use approved RPC/Edge path. |

All three findings are confirmed by Supabase Security Advisor. No client grants were found for anon or authenticated on these three tables. Do not add a permissive policy simply to silence the advisor. Record the intended server-only access contract and add a narrow policy only if direct client access is an approved requirement.

## 3. SECURITY DEFINER review

Live catalog query returned:
- 287 public functions total.
- 57 SECURITY DEFINER functions.
- 0 without a fixed search_path.
- 0 executable by anon.
- 1 executable by authenticated.
- 54 executable by service_role; the remaining 3 are not executable by anon/authenticated/service_role.

The only client-callable SECURITY DEFINER is public.pos_resolve_tenant_account_type(uuid):
- owner postgres; fixed search_path pg_catalog, public, auth.
- anon EXECUTE false; authenticated EXECUTE true; service_role EXECUTE false.
- Function requires auth.uid(); checks trusted app_metadata.platform_owner=true or active membership in the requested tenant; requires tenant status active/trial; returns only standard/reseller account_type; otherwise raises authorization/lookup errors.
- This is an intentional authenticated RPC contract based on the inspected function body, but it remains a Supabase Advisor warning and requires independent security sign-off plus negative cross-tenant tests. Do not remove the authenticated grant without first tracing callers and preserving server-side tenant account-type resolution.

The other 56 SECURITY DEFINER functions still require source-level review grouped by domain and caller. The aggregate ACL/search_path screen is not a substitute for checking authorization predicates, tenant/branch scoping, dynamic SQL, object ownership and data returned by each function.

## 4. Tenant / branch ACL

- tenant_memberships: RLS enabled; direct anon/authenticated table privileges false; deny_direct_client_access policy present.
- branch_assignments: RLS enabled; client roles have table privileges, but deny_direct_client_access policy applies to anon/authenticated for ALL with USING false and WITH CHECK false. Direct access remains denied by RLS; privilege revocation remains preferable defense-in-depth where API design permits.
- branches: RLS enabled with deny_direct_client_access for anon/authenticated.
- Related branch tables including branch_expenses, branch_inventory, branch_operation_checklist_runs, branch_product_capacity and branch_settings have explicit deny policies in the inspected policy list.
- Tenant account tables and tenant_invites have deny_direct_client_access policies.
- These policy checks are read-only metadata evidence. They do not replace authenticated positive/negative tests for Tenant A/B, same-tenant branch access, cross-tenant membership, role scope and RPC/Edge Function paths. P01–P09 must all execute and PASS; skipped, blocked or not-run tests do not count.

## 5. Auth leaked-password protection

Supabase Security Advisor currently reports auth_leaked_password_protection as disabled. This remains an open security blocker. The available Supabase connector exposes project reads and SQL/migration operations but not the Auth password-security setting update. Do not claim it is enabled. An authorized project administrator must enable leaked-password protection in Supabase Auth settings and verify the Advisor clears.

## 6. GitHub branch protection

GitHub branch read reports staging protected=false. No branch-protection write action is available through the current GitHub connection. This remains an open release-governance blocker. Repository administrator must configure staging protection with required checks, review requirements and no force-push/deletion, then verify the effective ruleset/branch-protection response. Do not infer protection from a protected Actions environment; they are different controls.

## 7. Security disposition

| Finding | Status |
|---|---|
| Three RLS/no-policy tables | Default-deny confirmed for anon/authenticated; design documentation + advisor closure remain open |
| SECURITY DEFINER search_path | 57/57 fixed |
| SECURITY DEFINER anon EXECUTE | 0 |
| SECURITY DEFINER authenticated EXECUTE | 1 intentional RPC; independent approval outstanding |
| SECURITY DEFINER service_role EXECUTE | 54 |
| Tenant/branch direct access | Explicit deny policies verified for core tenant/branch tables; full P01–P09 runtime evidence outstanding |
| Leaked-password protection | BLOCKED — disabled |
| Staging branch protection | BLOCKED — unprotected |
| Migration version parity | PASS on candidate branch 142/142; staging source itself still 136/142 |
| Migration SQL body checksum parity | NOT independently proven against applied SQL body |

No production mutation, staging business transaction, Auth setting change, RLS policy change or migration apply was performed during this review.
