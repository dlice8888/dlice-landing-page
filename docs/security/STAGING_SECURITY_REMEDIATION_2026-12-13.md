# Staging security remediation — 2026-12-13

## Scope
- Repository: dlice8888/dlice-landing-page, branch `staging`.
- Supabase target: staging project `higoadrzxnhzbbwhdbmh`.
- Production: audit-only; no Production mutations.

## Baseline evidence
- Repository visibility is Public.
- Current staging tree search found no tracked `.env`, credential, secret, or service-role-named files.
- GitHub code-search queries for `pos_resolve_tenant_account_type` and service-role key marker returned no indexed matches; this is not equivalent to a complete secret scan of all Git history.
- Database has 74 tables with explicit deny-all RLS policies. 30 of those still carried redundant grants to anon and/or authenticated.
- Only one public SECURITY DEFINER function was executable by authenticated: `public.pos_resolve_tenant_account_type(uuid)`; anon execution was false. It validates auth.uid and active tenant membership or platform_owner metadata.

## Remediation
- Migration `20261213010000_security_grant_and_definer_hardening.sql` revokes anon/authenticated table privileges only from tables already protected by explicit deny-all policies.
- The same migration pins the tenant account resolver to an empty search_path and schema-qualifies auth.uid/auth.jwt.
- It preserves authenticated execution for the resolver because the application uses a tenant-aware account-type lookup and the function enforces membership; it is not made anonymous.
- Regression contract: `supabase/tests/20261213010000_security_grant_and_definer_hardening.test.sql`.

## Known remaining work
- Three RLS-enabled tables without policies remain default-deny; intended access must be established before adding policies.
- Repository Public visibility is an unresolved exposure risk. A full Git-history secret scan and credential rotation decision remain required; current code search is not proof of absence.
- GitHub secret-scanning / push-protection settings and Vercel env scopes need separate administrative verification.
- Do not open tenant isolation or public tenant routing release gates.
