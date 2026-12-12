# D’lice staging-to-production release gate

This checklist is mandatory for PRs that touch orders, payments, authentication, database policies, Edge Functions, secrets, or environment routing.

## Non-negotiable environment boundaries

| Surface | Staging | Production |
| --- | --- | --- |
| Supabase | `higoadrzxnhzbbwhdbmh` | `gdjlkrmlsurcdbwnmqgg` |
| Website | Vercel Preview URL only | `https://dlice.vercel.app/` |
| Database migrations | Apply and verify here first | Only after Owner approval and successful staging acceptance |
| Auth security settings | Test-account validation first | Repeat only during approved release |
| Secrets | Staging-only values | Production-only values; never copied to Preview/Development |

The Edge Function must fail closed if its required URL/key variables are missing. Never use a production URL as a fallback. Frontend code must not contain service-role/secret keys.

## Required PR evidence

- [ ] GitHub Actions `Free quality checks` passes on the exact head commit.
- [ ] SQL migrations are reviewed in order, are additive/backwards-compatible where possible, and include a rollback or forward-fix plan.
- [ ] Staging Supabase migrations and Edge Function version match the branch under test.
- [ ] RLS is enabled for exposed tables; sensitive data access is mediated by Edge Functions and service-role grants only where intended.
- [ ] No broad RLS policy is added merely to silence an advisor. Confirm table grants and row policies together.
- [ ] Advisor findings are triaged with reasons; do not delete indexes only because `idx_scan=0` on a small/young database.
- [ ] Checkout/payment/fulfillment E2E checklist is completed on staging with test data.
- [ ] Mobile landing, product image loading, checkout summary, upload errors, and tracking are checked at narrow viewport widths.
- [ ] Request/response logs do not include passwords, tokens, full payment proof, full WhatsApp numbers, or other unnecessary customer data.
- [ ] Tenant-isolation runtime workflow uses only the six canonical staging secrets, verifies each role-based identity and its active job/branch scope, and records all nine required probes with identity, tenant/branch scope, operation, expected/actual result, HTTP status, sanitized evidence, duration, and `PASS`/`FAIL`/`BLOCKED` status. No required probe may be skipped or blocked.
- [ ] No new paid service, billing-enabled API, or paid Vercel feature was introduced.

## Staging acceptance sequence

1. Enable Supabase Auth leaked-password protection manually in staging (Authentication → Security/Password Security); use test credentials only.
2. After independent review, run the protected role-based P01–P09 acceptance workflow from the trusted `staging` branch or reviewed candidate branch. It uses `STAGING_OWNER`, `STAGING_BRANCH_MANAGER`, and `STAGING_IT`; verify each Auth identity and its required scope before probes. `STAGING_IT` must have zero operational profiles, tenant memberships, and branch assignments. The gate must fail closed on missing/empty configuration or identity mismatch, print no credentials or JWTs, and keep `TENANT_ISOLATION_RELEASED=false` until all nine probes pass.
3. Test Owner login, invalid login, account/IP rate limiting, staff permission boundaries, logout and expired session behavior.
4. Test valid/invalid order tracking by transaction code + full WhatsApp number and by private token. Invalid lookups must not reveal order data.
5. Create a multi-item order. Check server-calculated prices, receipt version, transaction code format, date/time (WITA), pickup/delivery, and address validation.
6. Test capacity conflict and simultaneous checkout; one capacity slot must not be oversold.
7. Test receipt confirmation, bank/QRIS instructions, proof upload/re-upload, proof version matching, payment verification, and notification idempotency.
8. Test each allowed operational status transition. Unpaid orders cannot enter fulfillment; cancellation/delivery issue needs a reason; required notification must be marked sent before fulfillment transitions.
9. Confirm customer tracking reflects payment and operational statuses separately.
10. Confirm privacy-safe daily funnel counts change and no customer identifiers appear in analytics rows.
11. Re-run Supabase security/performance advisors and review Vercel preview response headers.

## Promotion procedure

1. Keep the PR in draft until all mandatory tests pass; attach results and the exact tested commit SHA.
2. Owner reviews the diff, migrations, environment matrix, security findings, and rollback plan.
3. Owner explicitly approves production release. Do not merge or deploy to production automatically based on a preview's READY status.
4. Apply production migrations in version order only after confirming they are backward compatible and backed by a tested recovery plan.
5. Deploy the reviewed code, verify production health and order flow, and retain the previous working deployment for rollback.
6. If any critical order/payment/tracking test fails, stop rollout and revert code or apply a reviewed forward-fix. Never try untested schema rollback against live orders.

## GitHub Actions staging identities

Use the six canonical role/channel identities. Account identity follows the workflow or job function and is not derived from tenant naming:

| Identity | Required scope |
| --- | --- |
| `STAGING_OWNER` | Platform Owner / HQ |
| `STAGING_RESELLER` | Reseller channel; not an employee job position |
| `STAGING_BRANCH_MANAGER` | Branch Manager job position and explicitly assigned branch(es) |
| `STAGING_CASHIER` | Cashier job position and assigned POS branch |
| `STAGING_FINANCE` | Finance Controller scope at Head Office |
| `STAGING_IT` | Technical verification only; no operational profile, tenant membership, branch assignment, or business permissions |

The protected GitHub `staging` Environment must contain these secrets (values must never be printed, committed, or copied into logs):

- `STAGING_SUPABASE_URL`
- `STAGING_SUPABASE_PUBLIC_KEY`
- `STAGING_SUPABASE_SERVICE_ROLE_KEY`
- `SUPABASE_ACCESS_TOKEN`
- `STAGING_OWNER_USER_ID`
- `STAGING_RESELLER_USER_ID`
- `STAGING_BRANCH_MANAGER_USER_ID`
- `STAGING_CASHIER_USER_ID`
- `STAGING_FINANCE_USER_ID`
- `STAGING_IT_USER_ID`

Provision identities only through the authenticated Owner-authorized workflow and audited Auth/database lifecycle. Never insert directly into `auth.users`, repair fixtures by SQL, reuse real staff credentials, or grant operational membership/assignment to `STAGING_IT`. Use passwordless temporary sessions for approved tests and revoke them after each run.

P01–P09 role isolation contract:

- P01: `STAGING_OWNER` authenticates and has the active Owner profile plus boolean `app_metadata.platform_owner=true` and server allowlist match.
- P02: `STAGING_BRANCH_MANAGER` authenticates with active Branch Manager profile, active membership, and valid job-position/branch assignment.
- P03: `STAGING_IT` authenticates as a technical identity with no operational profile.
- P04: Branch Manager can read inventory only for an assigned active branch.
- P05: Branch Manager is denied access to an unassigned same-tenant branch and a foreign-tenant branch.
- P06: IT has zero tenant memberships and zero branch assignments; membership API and database postconditions confirm the absence.
- P07: IT is denied operational inventory actions.
- P08: IT is denied direct REST/RLS branch-data access.
- P09: IT cannot invoke server-only stock-transfer RPCs.

The P01–P09 workflow is read-only against business data. Missing identity IDs, inactive/mismatched profile or assignments, unexpected IT access, skipped probes, or blocked probes must fail acceptance. Never enable `TENANT_ISOLATION_RELEASED` or `PUBLIC_TENANT_ROUTING_RELEASED` from this workflow alone; positive business E2E and database reconciliation remain separate gates.

## Environment variable policy

- `SUPABASE_URL`: environment-specific Supabase project URL; staging must point to staging and production to production.
- `SUPABASE_PUBLISHABLE_KEY` / legacy `SUPABASE_ANON_KEY`: public client key only; never a service-role key.
- `SUPABASE_SERVICE_ROLE_KEY` or `SUPABASE_SECRET_KEYS`: Edge Function secrets only, configured separately in each Supabase project.
- `DLICE_OWNER_BOOTSTRAP_SECRET`: short-lived bootstrap secret; do not print, commit, paste into issue/PR, or reuse between environments. Rotate/remove after bootstrap.
- `VERCEL_TOKEN`: never add to repository variables accessible to untrusted PRs; use only a protected environment secret if a future deployment workflow requires it.

Before changing Vercel env targets, list variable names and target scopes without decrypting values. Do not remove or replace a variable until the affected deployment's code path and environment have been verified. Keep production settings untouched during staging work.

## Monitoring and cost

Use the existing Supabase advisor/logging, Vercel deployment/build/runtime logs, and the aggregate funnel dashboard. Do not add paid telemetry, scheduled jobs, external analytics SDKs, or a billing-based Google Places API. Review quotas periodically; "free" still consumes included request, storage, database, and build quotas.

## Outstanding account-level controls

Some controls cannot be enforced by repository code alone:
- Leaked-password protection requires a Supabase Auth dashboard toggle in each environment.
- Platform Owner authorization requires a server-managed Auth `app_metadata.platform_owner=true` boolean and a matching `DLICE_PLATFORM_OWNER_USER_IDS` Edge Function allowlist entry; update through the authorized Auth Admin path, never by direct SQL against `auth.users`.
- GitHub branch protection / required status checks need repository settings or permissions not exposed by this workflow.
- Vercel preview deployment protection must be enabled/verified in project settings. Do not turn on a protection mode that blocks the Owner's testing without configuring a safe access path first.
- Five-star Google Maps review carousel is intentionally not fabricated; only show reviews from a verified, permitted source. The existing Google Maps link is the no-cost fallback.

## 2026-11-14 — Command Center summary foundation

- Migration `20261120110000_command_center_summary.sql` adds a service-role-only, read-only summary RPC. It groups paid POS sales and open orders by each branch's configured timezone and reports current shift, stock, KDS, requisition, purchase-order, and expense queues. Disposable local replay of all 46 migrations and five database contract tests passed; the tests cover role grants, period bounds, empty scopes, and a seeded branch.
- The ERP dashboard calls the RPC only after the Edge Function verifies the Platform Owner identity and validates the requested date range and optional branch against the server-loaded branch list. Query failures are surfaced; no empty-success fallback is used.
- `TENANT_ISOLATION_RELEASED` remains `false`; this does not certify tenant isolation or grant dashboard access to tenant members. The PR must pass disposable migration replay and review before any staging application. No staging or production migration/deployment was performed as part of this change.
- Branch region data is absent from the current schema; the dashboard shows city/province and does not infer a region.
- The migration creates only a function and grants; it does not mutate operational data. If a reviewed staging release must be rolled back, roll back the Edge/UI caller first, then use a reviewed forward migration to drop `public.dlice_get_command_center_summary(uuid[], date, date)`.

## 2026-10-25 — POS idempotency fingerprint fix

- Staging runtime found SQLSTATE 42883 in `erp_create_pos_sale_idempotent`: `digest(text, text)` is installed under the Supabase `extensions` schema, but the RPC pins `search_path = public`.
- Migration `20261025115812_fix_pos_idempotency_digest_schema.sql` qualifies the call as `extensions.digest(...)` without relaxing transaction idempotency or authorization.
- Applied and recorded on staging project `higoadrzxnhzbbwhdbmh`; a SHA-256 smoke query passed.
- Production was not changed. Staging E2E must pass the POS/payment → KDS → recipe stock → offline replay → report reconciliation checks before acceptance.


## 2026-11-28 — Immutable POS receipt trigger ACL correction

- Forward-only migration `20261128040000_revoke_service_role_receipt_trigger_execute.sql` revokes direct `EXECUTE` on `public.prevent_pos_sale_receipt_mutation()` from `PUBLIC`, `anon`, `authenticated`, and `service_role`.
- PostgreSQL invokes this function through the receipt trigger binding; API roles do not require direct invocation rights. The existing pgTAP ACL contract asserts that all four roles lack direct `EXECUTE`.
- Applied to `dlice-staging` on 2026-11-28 as migration version `20261128083515` (Supabase-generated migration history version). Disposable local migration replay passed on PR #156 merge candidate. Direct staging verification: `proacl={postgres=X/postgres}`; `anon`, `authenticated`, and `service_role` all have `EXECUTE=false`; the immutable `BEFORE UPDATE OR DELETE` trigger remains attached to `public.pos_sale_receipts`. The migration source filename in this PR is aligned to the applied version.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged. No production changes or operational data mutations are authorized by this PR.

## 2026-12-09 — Role-based staging identity and Branch Manager permission boundary

- PR #247 establishes the six canonical role/channel identities; P01–P09 explicitly require `STAGING_IT` to have zero tenant memberships and zero branch assignments.
- Branch Manager and Cashier acceptance resolves active branches from their job assignments; Finance Controller resolves Head Office scope from its approved assignment. Reseller remains a business-channel identity and is not assigned an employee job position. IT receives no operational profile, membership, branch assignment, or permissions.
- Migration `20261209010000_branch_manager_remove_finance_permission.sql` removes the `finance` permission from the active Branch Manager job-position defaults and fails closed if the position is missing, duplicated, or has an invalid permission-array shape.
- The migration source has been corrected to match the live `job_positions` schema (which has no `updated_at` column). Disposable migration replay and all required CI must pass before application.
- This migration is not yet applied to staging. The live staging value remains unchanged until role provisioning, P01–P09, positive-path E2E, database reconciliation, and independent review pass. Both tenant/public routing release gates remain `false`; production remains audit-only.
- Do not activate or assign any role from an unreviewed fixture. All provisioning must use authenticated Owner-authorized Auth Admin and audited database onboarding paths; never write directly to `auth.users`.


## 2026-12-10 — Owner-audited Branch Manager provisioning migration provenance

- Supabase staging records `owner_audited_existing_branch_manager_provisioning` at migration version `20261210140511`.
- The canonical repository source is `supabase/migrations/20261210140511_owner_audited_existing_branch_manager_provisioning.sql`.
- The previous `20261210150000_...` source filename was removed to prevent source/history drift. Do not reapply this migration; it is already applied once.
- The migration only installs the audited atomic RPC. It does not create an Auth user or provision operational access until the authenticated Platform Owner invokes the Edge action.
- The staging-label retirement is applied under remote version `20261210172847`; its exact SQL source is tracked at `supabase/migrations/20261210172847_retire_legacy_staging_tenant_branch_labels.sql`. The former pending source `20261209030000` is archived as superseded and must not be executed.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain mandatory until E6 evidence is complete.


## 2026-12-11 — Staging label provenance and Head Office job onboarding

- Supabase staging already records the QA-label retirement under migration version `20261210172847`. This PR restores the exact executable source under that remote version and archives the superseded, still-pending `20261209030000` source. Do not execute either label mutation again.
- Canonical staging labels are `staging-isolation`, `staging-reseller`, `STAGING-OPS-01/02/03`, `STAGING-ISOLATION-01`, and `STAGING-RESELLER-01`. Tenant and branch UUIDs, memberships, assignments, and foreign-key relationships are preserved.
- The source baseline is 135 executable migration files. The canonical staging history is 134 applied + 1 pending + 0 remote-only. The HR migration is already applied and tracked as `20261211002331`; only `20261129133000_pos_single_cash_tender_allocation.sql` remains intentionally pending. Do not apply it because the live POS function already enforces the Finished Goods boundary.
- The HR migration confines Head Office job positions to active `DLC-HQ`, maps `finance_controller` to the dedicated `finance` membership role, and stores position-derived permissions in the staff profile and tenant membership.
- IT is deliberately not an HR job position: its P01–P09 identity remains Auth-only, with no tenant membership, branch assignment, HR employee record, or operational permissions. Create that identity only through the Owner-controlled staff/Auth path with an empty permission array.
- No Auth users, memberships, or branch assignments are created by this migration. Actual employee onboarding remains an explicit Platform Owner action using confirmed Auth identities and unique idempotency keys. The existing Branch Manager identity still needs an HR employee record; Cashier, Finance Controller, and the Auth-only IT identity are not yet provisioned. Reseller is a business-channel account, not an employee job position, and requires a separate Reseller identity.
- `dlice-default` remains the canonical Standard seller tenant because checkout and pricing still resolve that slug. Do not rename it without a separately reviewed resolver refactor.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged. P01–P09 and authenticated E2E acceptance are still required before any release-gate change. Production remains audit-only.


## 2026-12-11 — Chronological replay guard for pending POS migration

- PR #270 updates the still-pending historical migration `20261129133000_pos_single_cash_tender_allocation.sql` so a chronological replay does not replace the current POS function when the active Finished Goods consumption trigger is already installed.
- The guard preserves the historical function definition only on databases that have not yet installed the Finished Goods trigger; on upgraded staging, the newer POS function remains intact. The migration retains the restricted `service_role` execute grant.
- Disposable local Supabase replay completed successfully on candidate commit `0f827bba9e5eeb6a1d8f87ec1ede5f1173a51df5`. This is migration-replay evidence only, not staging application or operational E6 acceptance.
- The candidate's static-check job still fails only because this required release note was absent from the PR diff; this entry addresses that documentation contract. Re-run all PR checks after the documentation commit.
- Do not apply the pending migration to staging until the updated candidate passes all required checks and is merged. Afterward, verify the remote migration history and POS function/trigger behavior before any staging migration application. No production changes are authorized.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged.


## 2026-12-11 — Forward-port supplier AP and historical cash approval gate (#279)

- Candidate PR #279 is based on frozen staging HEAD `6abb78ef2a6dc88a01280eabead9db81ad66bc66`; keep it draft until disposable migration replay, SQL/security review, and operational acceptance gates pass.
- The candidate forward-ports supplier invoice intake, three-way AP matching, supplier payment settlement, and the canonical historical cash Finance approval gate. The already-applied procurement PO approval migration is intentionally not repeated.
- The historical cash legacy RPC `pos_backfill_historical_cash_tender_atomic` is intentionally revoked from all API roles. Only `pos_backfill_historical_cash_tender_approved_atomic` is callable by `service_role`, subject to approval, Finance Controller assignment, SoD, source evidence, idempotency, and OPEN fiscal period checks.
- The ACL contract test explicitly verifies the legacy RPC is denied to service_role/anon/authenticated and the approved RPC is executable only by service_role. Do not restore a grant to the legacy RPC to satisfy aggregate ACL checks.
- The first replay applied all candidate migrations but failed one aggregate ACL assertion because the test treated the intentionally disabled legacy RPC as a callable RPC. The assertion was corrected without weakening client-role restrictions; rerun exact-head checks are required.
- The subsequent pull-request static-check run also found the required migration release-note entry missing. This entry satisfies the documentation coverage requirement; rerun exact-head checks and inspect the new run conclusions before acceptance.
- Staging currently has zero OPEN fiscal periods, zero active Cashier assignments, zero active Finance Controller assignments, zero HR employee records, and zero Reseller sales orders. The supplier payment/settlement tables are not yet present in staging because these migrations have not been applied.
- Do not fabricate Auth identities, memberships, branch assignments, approval authority, or OPEN periods. Do not mutate staging or production as part of disposable replay. Use legitimate Owner-provisioned staging identities and approved operational records for acceptance.
- Required acceptance remains: Finance Controller/Cashier authority and SoD; POS atomic tender through Finance E6; Reseller order through Procurement settlement; HR onboarding; tenant isolation P01–P09 with positive and negative cases; migration-history and transaction reconciliation.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` remain unchanged. Merge only after every required gate is PASS and exact staging provenance is reconciled.

## Supplier invoice proof and tenant-scoped AP COA gate (PR #281)

- Supplier invoice proof intake must use the `procurement-invoice-byte-verify` Edge Function. The function resolves the actor from the verified Supabase Auth JWT, downloads the private Storage object server-side, enforces the 5 MiB stream limit, detects MIME from magic bytes, computes SHA-256 from actual bytes, and validates the tenant/branch/idempotency/digest object path before calling the service-role-only intake RPC.
- The Storage metadata digest supplied by a browser is never treated as evidence. Replacing an object with different bytes must fail the digest-path check; runtime acceptance must also test MIME mismatch, malformed signatures, oversized streamed bodies, cross-tenant paths, and idempotent retries.
- AP account mapping must use `finance_chart_of_accounts` IDs scoped by tenant. Expense debit and Liability credit must both be active and postable. Composite tenant/account foreign keys protect mappings and AP journal rows.
- COA creation and AP mapping create/approve operations are exposed through the `finance-coa-admin` Edge Function. It resolves the actor from Supabase Auth, then invokes service-role-only RPCs; the SQL layer independently verifies active tenant Owner or HQ Finance Controller membership/assignment and maker-checker separation. Account creation and mapping transitions are audited. Legacy journal rows without branch provenance are preserved; new supplier AP journal rows require tenant and both COA IDs.
- Both `finance-coa-admin` and `procurement-invoice-byte-verify` are server-to-server endpoints only. They are not browser APIs and must not be invoked directly from web/mobile clients. Trusted backend callers forward the user's Supabase Auth bearer token; Edge Functions verify the token and SQL RPCs enforce the actor's tenant/job authority. No browser CORS/preflight contract is promised or enabled for these endpoints. Do not add frontend invocation paths without a separate CORS allowlist, preflight implementation, and browser security review.
- AP posting revalidates tenant, COA nature, active/postable state, account-code snapshots, invoice, and open fiscal period at finalization. Preparation and finalization remain service-role RPCs with independent approval/poster separation.
- Do not merge/apply until exact-head disposable replay, quality/type/unit tests, runtime byte-adversarial tests, COA/AP transaction reconciliation, Owner Auth UID verification, operational E6, and P01–P09 all pass. Keep both tenant-isolation and public-routing release gates false until separately certified.

## PR #281 staging application checkpoint (2026-12-12)

- The five candidate migrations were applied to the staging project in dependency order from the exact PR head `7ff4e70913d03f80b6c901b149fda2ef0d85ec9d`; the Supabase migration tool recorded five new migration entries (staging total 140).
- `finance-coa-admin` and `procurement-invoice-byte-verify` are deployed ACTIVE with `verify_jwt=true`. Retrieved deployed source was byte-for-byte equal to the GitHub source for both entrypoints and the invoice proof-validation helper.
- Remaining operational gates: valid Owner/Finance user and branch assignment, tenant-specific COA and AP mapping, an authorized OPEN fiscal period, real invoice/payment/settlement evidence, adversarial Storage byte tests, and E6 reconciliation. Do not set either release flag true until the applicable tenant-isolation and public-routing gates are separately certified.

## Tenant Owner approval for supplier AP mapping (2026-12-12)

- Migration `procurement_ap_owner_mapping_approver` is applied to staging. An active `tenant_owner` membership on the exact mapping tenant may approve a draft AP COA mapping, alongside the existing active HQ Finance Controller path.
- Maker-checker remains mandatory: the creator cannot approve their own mapping. The RPC remains service-role-only; approval revalidates tenant-scoped active/postable Expense and Liability COA accounts and writes an audit event including the approver class.
- Staging verification confirms the Owner authorization branch, maker-checker guard, and dual approver path in the deployed RPC definition. This migration does not provision the Finance Auth identity, create COA records, create an AP mapping, or create a fiscal period.
- Operational acceptance remains blocked until the existing confirmed Finance Auth identity is provisioned through the audited Owner HR onboarding flow with the required Auth username/idempotency metadata, then tenant-scoped COA/mapping records and an authorized OPEN period are supplied and reconciled. No identities, account codes, amounts, or periods are fabricated.
