# Staging security remediation — 2026-12-13

## Scope and isolation
- Repository: `dlice8888/dlice-landing-page`, branch `staging`.
- Supabase target: staging project `higoadrzxnhzbbwhdbmh`.
- Production was not modified; Production remains audit-only.
- Tenant isolation and public tenant routing release gates remain closed.

## Baseline and repository exposure
- Repository visibility is Public; this remains an unresolved source-exposure risk.
- The current staging tree contains no tracked `.env`, credential, or secret-named files.
- Targeted GitHub code searches found four references to `SUPABASE_SERVICE_ROLE`; inspected matches are environment-variable names/references in a script and GitHub Actions secrets contexts, not embedded key values.
- A private-key marker search returned one file, but inspection of that exact migration content found no PEM/private-key material; the search hit was a lexical false positive.
- No service-role value was exposed in the inspected source. This is not a complete Git-history secret scan; historical leaked credentials cannot be ruled out.
- GitHub secret-scanning/push-protection settings were not accessible through the available read interface.
- Staging branch protection is disabled. Repository settings show `private=false` / `visibility=public`.

## Database baseline
- 237 public tables were reported with RLS enabled in the earlier catalog check.
- 74 tables have explicit deny-all policies for direct anon/authenticated access.
- 30 of those tables still carried redundant table grants for client roles.
- 57 public SECURITY DEFINER functions were found.
- Initially, 52 had an empty search_path; five stock workflow functions used `search_path=public, pg_temp`.
- No SECURITY DEFINER function was executable by anon. One function was executable by authenticated: `public.pos_resolve_tenant_account_type(uuid)`.
- Three tables have RLS enabled but no policy: `products`, `procurement_purchase_order_approval_policies`, and `procurement_purchase_order_transitions`. They remain default-deny; no policy was invented without determining intended access.

## Applied staging migrations
1. `20261212190957_security_grant_and_definer_hardening.sql`
   - Revokes anon/authenticated table privileges only from tables that already have explicit deny-all RLS policies.
   - Hardens `pos_resolve_tenant_account_type(uuid)` with an empty search_path and schema-qualified `auth.uid()` / `auth.jwt()`.
   - Preserves authenticated EXECUTE because the resolver performs an active tenant membership or platform-owner check and the API contract still requires runtime validation. Supabase Advisor warning remains open until authenticated cross-tenant runtime tests pass.
2. `20261212191158_stock_service_definer_search_path_hardening.sql`
   - Sets an empty search_path on the five service-role-only stock SECURITY DEFINER functions.
   - Their public table references were confirmed schema-qualified before changing the function setting.

## Regression evidence after application
- Explicit deny-all tables with anon/authenticated table grants: `0` (was 30).
- SECURITY DEFINER functions with empty search_path: `57/57`.
- SECURITY DEFINER functions executable by anon: `0`.
- SECURITY DEFINER functions executable by authenticated: `1` (the tenant account resolver).
- SQL regression contract `supabase/tests/20261212190957_security_grant_and_definer_hardening.test.sql`: PASS.
- SQL regression contract `supabase/tests/20261212191158_stock_service_definer_search_path_hardening.test.sql`: PASS.
- Applied migration history records versions `20261212190957` and `20261212191158`; source filenames were aligned to those applied versions.

## Vercel environment scope review
- `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` for Preview/Development only.
- Separate `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` for Production only.
- No Vercel service-role environment variable appeared in the metadata listing.
- Vercel reported no securityIssues for the four listed variables. Values were not decrypted or exposed.

## Remaining blockers
- Repository is Public and staging branch is unprotected. Change repository visibility and branch protection using an authorized GitHub admin workflow; this connector did not expose settings mutation.
- Complete Git-history secret scanning (e.g. gitleaks/trufflehog on all refs) and secret rotation assessment remain outstanding. Current code search is not proof of absence.
- Authenticated browser/API tests must prove the tenant resolver rejects cross-tenant and inactive-member access; the Advisor warning is still present.
- The three no-policy tables need intended-access mapping before any policy is added.
- Supabase Auth leaked-password protection remains disabled and requires Auth configuration remediation.
- No full authenticated E2E, browser regression, or production test was run in this pass.
- Do not open tenant isolation or public tenant routing release gates.
