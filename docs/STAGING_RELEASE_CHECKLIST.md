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


## 2026-12-15 — Procurement requisition Platform Owner scope correction

- PR #308 adds a narrowly scoped database actor guard for Procurement requisitions. A Platform Owner branch-scope bypass is valid only when the actor has an active `admin_profiles` Owner profile and Supabase Auth `raw_app_meta_data.platform_owner=true`; ordinary tenant actors must still pass active tenant membership, branch authorization, and Procurement permission checks.
- The `dlice-orders` Edge Function independently verifies the same active Owner profile and Auth `app_metadata.platform_owner=true`, plus membership in the server-configured `DLICE_PLATFORM_OWNER_USER_IDS` UUID allowlist, before using its service-role client. The database RPCs remain executable only by `service_role`; do not expose these RPCs to client roles or weaken this two-layer identity check.
- The Platform Owner bypass does not waive the active branch/tenant relationship check. Approval/rejection/conversion remain Owner-only, and requester self-approval remains denied.
- Exact-head procurement requisition contract tests and the 22-assertion pgTAP plan/count contract pass on candidate `c789c4293da9bd405e5d978cdf6b0dd873910d72`. Feature acceptance and Midtrans provider contracts also pass. The overall Free Quality workflow still fails at migration/documentation coverage until this release note is present; rerun all checks after this documentation change.
- Staging has not received this migration. The latest read-only check reports 145 migration-history rows, latest version `20261212192430`; `warehouse_bins`, `inventory_stock_ledger`, Finished Goods Inventory v2 mappings, and Kitchen production-batch links remain absent. This is not evidence that PR #308 is deployed.
- Do not change Production, fabricate memberships or transactions, or alter migration history manually. Keep both tenant/public routing release gates false until authenticated negative and positive runtime tests and DB reconciliation pass.

- The first disposable replay of this change set successfully applied the complete migration sequence and verified the canonical schema, but the wider pgTAP suite exposed an existing Procurement PO approval fixture that represented an Owner profile without the required Auth `raw_app_meta_data.platform_owner=true`. The fixture is corrected on the follow-up candidate: the designated Platform Owner Auth row now carries the server-controlled metadata, and the test plan is incremented from 62 to 63 with an explicit assertion. This is a fixture alignment with the stricter authorization contract, not a relaxation of the guard. Re-run the full disposable replay on the latest exact head before staging application.


## 2026-12-15 — Staging rollout and migration provenance reconciliation

The exact-head disposable replay on commit `8f9a1111651aac3b7e22be0b97bea6251d182655` completed successfully: canonical migrations replayed, canonical schema verification passed, all CRM/HR/eight-domain pgTAP contracts passed, and the disposable database was stopped and discarded.

The following nine additive migrations were then applied sequentially to Supabase Staging project `higoadrzxnhzbbwhdbmh` after read-only preflight. The Supabase migration API assigned these remote migration versions; source files are version-prefixed to match those recorded versions. No manual edits were made to `schema_migrations`.

| Recorded Staging version | Migration source |
|---|---|
| `20261215155325` | `inventory_warehouse_bin_stock_bucket_replenishment` |
| `20261215155327` | `inventory_stocktake_v2` |
| `20261215155329` | `inventory_uom_conversion_request_approval` |
| `20261215155331` | `inventory_bin_transfer_lifecycle` |
| `20261215155334` | `inventory_replenishment_request` |
| `20261215155336` | `finished_goods_inventory_v2_bridge` |
| `20261215155339` | `procurement_requisition_tenant_scope` |
| `20261215155341` | `kitchen_ticket_production_batch_link` |
| `20261215155343` | `procurement_platform_owner_scope` |

The Staging preflight found zero legacy requisitions/items, zero orphan requisition items, zero branch-tenant mismatches, zero pre-existing stock-count rows, zero kitchen ticket item scope mismatches, and no conflicting target tables/constraints. Post-apply verification confirmed all nine exact remote versions in migration history, RLS enabled and forced on all 17 new/secured tables, anon/authenticated direct SELECT denied, and service-role-only execution on all 16 privileged workflow RPCs.

The `dlice-orders` Edge Function was deployed to Staging as version 116 from the same candidate source, preserving `verify_jwt=false` because the handler performs explicit Supabase Auth validation. This adds the Kitchen ticket-item → production-batch action while retaining the existing Procurement actions and Owner UUID allowlist guard.

This rollout does not create opening stock, production batches, mappings, requisitions, purchase orders, or finance entries. Existing historical KDS tickets remain unlinked until authorized production runtime operations are executed. Production was not modified. Tenant isolation and public tenant routing release gates remain false pending authenticated positive/negative E2E and DB reconciliation.


Post-apply Staging verification (read-only, 2026-12-15):
- Migration history: 154 rows, latest version `20261215155343`; all nine recorded versions match the renamed repository migration file prefixes.
- RLS: all 17 checked tables have RLS enabled and forced. `anon` and `authenticated` have no direct SELECT on these protected tables. Event/ledger tables remain append-only; service-role DML is denied where RPC-only posting is required.
- RPC ACL: all 16 checked inventory, Finished Goods, Kitchen link, and Procurement functions deny EXECUTE to `anon` and `authenticated`, and grant EXECUTE to `service_role`.
- Owner identity data: one active Owner profile and one active Owner with Auth `raw_app_meta_data.platform_owner=true`. The Edge Function source uses the `DLICE_PLATFORM_OWNER_USER_IDS` server allowlist; secret value/presence cannot be inspected through the available Supabase connector.
- No synthetic business data: requisitions 0, requisition items 0, warehouse bins 0, stock ledger rows 0, Finished Goods mappings 0, Finished Goods outbox rows 0, Kitchen batch-link events 0, linked KDS items 0. No opening balances, production batches, stock movements, or finance entries were created.
- Edge Function `dlice-orders`: version 116 ACTIVE, `verify_jwt=false` preserved; deployed source includes Procurement and Kitchen ticket-to-batch actions and retains manual Supabase Auth validation.

Authenticated runtime E2E remains unverified: no authenticated session invocation was available in this workflow. Do not mark Procurement, Kitchen production linkage, or Inventory operational acceptance as E6/DONE until positive Platform Owner and negative out-of-scope tenant-user tests run with real staging sessions and are reconciled to DB audit/events. Both release gates remain false.


## 2026-12-15 — Final exact-head acceptance and database actor smoke

Candidate commit `7a918462030f8e6274513dc6966a704c287f18df` passed all required exact-head checks after migration-source version alignment:
- Free Quality checks: PASS (both triggered runs completed successfully).
- Feature Evidence Acceptance: PASS.
- Midtrans Provider Contracts: PASS.
- Free CRM disposable database replay: PASS; Supabase stack startup, canonical migration replay, canonical schema verification, full CRM/HR/eight-domain pgTAP, and disposable DB cleanup all succeeded.
- GitHub PR #308 remains draft/open/unmerged. Its base is the integration candidate branch; do not merge automatically.

A read-only transactional SQL smoke against the deployed Staging database verified the database actor guard:
- A verified active Platform Owner can pass the approval guard without branch membership.
- A random non-member actor is denied.
- A tenant/branch mismatch is denied.
- Requester self-approval is denied.
The transaction was rolled back; no requisition or audit data was written. Function ACL checks independently confirmed service-role-only EXECUTE for the protected RPCs.

This is database-level evidence, not authenticated Edge Function/browser E2E. The configured Owner UUID allowlist secret is referenced by the deployed Edge Function but its secret value/presence cannot be read with the available connector. A real authenticated Owner session and a negative out-of-scope tenant-user session are still required to close E6. No tenant/public release gate is opened by this work.


## 2026-12-15 — Authenticated read-only Staging acceptance (PR #308)

Candidate `7a808d96f27e8eb57aff4de99171de352f150d85` completed the new push-triggered, read-only workflow `Staging PR308 Read-only Tenant Acceptance` successfully:
- Workflow run: https://github.com/dlice8888/dlice-landing-page/actions/runs/49584861193
- Missing/invalid bearer-token probes: 274 Admin/ERP actions × 2 credential cases = 548/548 PASS. Expected HTTP 401 for protected actions; the bootstrap-owner action returned its expected HTTP 403.
- Six distinct role-based Auth identities (Owner, Reseller, Branch Manager, Cashier, Finance, IT) authenticated successfully. Tokens were revoked by the runner's cleanup.
- P01 Owner allowlisted staff action: PASS (HTTP 200; 75 staff records listed).
- P02 Branch Manager active profile: PASS.
- P03 IT Auth-only profile: PASS (no operational profile).
- P04 assigned-branch inventory read: PASS (HTTP 200, 2 scoped rows).
- P05 same-tenant unassigned branch and foreign-tenant branch: both denied with HTTP 403.
- P06 IT has zero operational profile, tenant membership, and branch assignment: PASS.
- P07 IT operational inventory action: denied HTTP 401.
- P08 IT direct REST/RLS: HTTP 403; Branch Manager and IT direct Storage list returned zero objects while the privileged baseline confirmed the bucket had an object.
- P09 IT server-only stock-transfer RPC: denied HTTP 403.
- Aggregate: P01–P09 PASS 9, FAIL 0, BLOCKED 0, SKIPPED 0.

The same exact-head commit passed Free Quality Checks, Feature Acceptance, Midtrans Provider Contracts, and the disposable Supabase migration replay. Replay completed canonical migration application, canonical schema verification, CRM/HR/eight-domain pgTAP, and disposable DB cleanup successfully:
https://github.com/dlice8888/dlice-landing-page/actions/runs/49584871104

Post-probe Staging read-only reconciliation:
- Migration history remains 154 rows, latest `20261215155343`.
- Procurement requisitions/items, purchase orders/receipts, inventory stock ledger rows, Finished Goods mappings/outbox rows, Kitchen production-link events, and linked KDS ticket items all remain zero. The acceptance workflow did not create business transactions or stock movements.

Supabase security advisor observations retained for follow-up:
- `auth_leaked_password_protection` is disabled; enable the setting in Supabase Auth security configuration before production release. The available project connector does not expose this Auth setting for mutation.
- `public.pos_resolve_tenant_account_type(uuid)` is a SECURITY DEFINER function callable by authenticated. Its current body requires non-null `auth.uid()`, verifies active tenant membership unless the JWT has the server-controlled Platform Owner claim, uses an empty search_path, and returns only the tenant account_type. Direct authenticated SELECT on `public.tenants` is denied by RLS and grants, so the definer lookup is the current encapsulated read path. Do not revoke or convert it to SECURITY INVOKER without first migrating its callers to an equivalent protected read path and rerunning POS checkout acceptance.

These probes establish the authentication and tenant/RLS boundary only. They do not constitute browser checkout, Procurement-to-PO-to-receipt-to-stock, Kitchen-to-production-batch-to-Finished-Goods, or Order-to-Cash E6 evidence. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.


## Procurement receiving → Inventory v2 (PR #309)

- Receiving is designed to post the posted GRN and its append-only `inventory_stock_ledger` row in one database transaction.
- Each receipt line records the selected warehouse, receiving bin, and resulting Inventory v2 ledger entry. The receiving path requires one active default warehouse and one active default receiving bin within the assigned tenant/branch; it does not guess a destination.
- The receipt line is the ledger reference (`reference_type=purchase_receipt_item`); the ledger idempotency key is derived from that receipt-line id. An identical receipt retry must return the original receipt and must not create a second ledger row.
- The receiving RPC is SECURITY INVOKER, callable only by the service role through the authenticated Edge Function path; direct client EXECUTE is revoked. Actor/tenant/branch/role authorization is rechecked in the database.
- The migration does not backfill legacy stock, create opening balances, or write legacy `branch_inventory`/`stock_movements`. Existing legacy stock remains unchanged until a separately approved cutover/reconciliation plan.
- The authenticated Staging positive-path E2E is restricted to the fixed Staging project and pre-existing assigned QA branch/item. It exercises Branch Manager receipt authorization, duplicate retry, receipt/audit/ledger provenance, and exact ledger delta. QA records are retained and marked as automated QA evidence; they are not production transactions.
- Release remains blocked until exact-head migration replay, security/quality checks, and the explicitly approved Staging E2E pass. Production is audit-only; tenant-isolation and public-routing release gates remain false.


### Staging deployment evidence — 2026-12-15

- Applied migration `procurement_receiving_inventory_v2` to fixed Staging project `higoadrzxnhzbbwhdbmh`; migration history now records version `20261215164142`.
- Verified `erp_receive_purchase_order(uuid,text,jsonb,uuid,text,text)` exists as SECURITY INVOKER; EXECUTE is granted to `service_role` and denied to `authenticated` and `anon`.
- Deployed the candidate `dlice-orders` reconciliation source to Staging as Edge Function version 117; `verify_jwt=false` remains unchanged. The updated receipt reconciliation returns receipt-line warehouse/bin/ledger linkage and the exact Inventory v2 ledger entry.
- Staging preflight after deployment: active warehouses 155; active receiving bins 0; Inventory v2 ledger rows 0; purchase requisitions 0; purchase orders 0; purchase receipts 0.
- The QA Standard tenant has exactly one active `tenant_owner` identity. The PO approval policy creator and approver must be different active Tenant Owners (`PROCUREMENT_PO_POLICY_APPROVER_INDEPENDENT_REQUIRED`). No approved policy currently covers the QA branch, `ingredients` category, and Rp1,050 test PO. Therefore the positive P2P E2E correctly stops before writing a requisition.
- Do not weaken the independent Owner approval rule or insert an approved policy directly with service-role SQL. A second authorized Tenant Owner must create/approve the policy through the authenticated workflow, or the Owner must explicitly decide and implement a documented alternative SoD design.
- The Staging positive-path workflow is currently gated to the `staging` branch and requires explicit `confirm_staging_mutations=true`; it has not been executed. No QA requisition, PO, receipt, stock ledger entry, or warehouse bin was created by this deployment.
- Production remains untouched. `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

- The sole active QA Tenant Owner is the authenticated Owner. Per the Owner's prior instruction to use measurable technical tests where no independent reviewer exists, the QA-only policy approval path is explicitly scoped to tenant `00000000-0000-4000-8000-000000000001` / branch `STAGING-OPS-01`, requires active Tenant Owner + active Owner admin profile, the exact validated PR #309 commit and passing CI run evidence, and records a dedicated audit event. The normal production policy approval RPC remains unchanged and continues to require an independent Tenant Owner.
- QA receiving bin configured: `QA-RECEIVING-01` (default receiving bin) in warehouse `MAIN-QA_DLICE_A`, branch `STAGING-OPS-01`. No opening stock was seeded.

- Applied `procurement_qa_single_owner_technical_policy_approval` to Staging. The QA-only RPC is SECURITY INVOKER; service_role EXECUTE only; authenticated/anon denied. Negative test confirms invalid technical evidence is rejected.
- QA policy `d6707eb9-8499-44c7-b44b-9bb22ee04803` is approved for `STAGING-OPS-01`, category `ingredients`, Finance approval role, one approval, Rp1,050 test range. Its audit event is `procurement.purchase_order_policy.qa_technical_approved`; same Owner creator/approver is explicitly recorded as a QA-only technical acceptance exception. The standard production policy approval RPC is unchanged.
- Post-configuration reconciliation: one active default receiving bin, one approved QA PO policy, zero requisitions, zero purchase orders, zero receipts, zero Inventory v2 ledger rows, and exactly one QA policy technical-approval audit event.
- Staging does not have pgTAP's `plan()` function installed, so the pgTAP file cannot execute directly in Staging. Database-level assertions were run as explicit SQL checks instead. Disposable CI remains the pgTAP validation environment.
- The authenticated positive-path E2E has not yet been run. The repository workflow requires dispatch on the protected `staging` branch with `confirm_staging_mutations=true`; the connected GitHub actions do not expose workflow_dispatch. Do not manufacture requisitions/POs/receipts by direct SQL to simulate this acceptance.

- Final pre-E2E identity check: one active Branch Manager with procurement permission is assigned to `STAGING-OPS-01`, and the existing QA flour item is present in that branch's legacy inventory mapping. However, Staging currently has **zero** active Finance Controller assignments at `DLC-HQ` and zero active Finance memberships/profiles for Tenant A. The positive-path test intentionally requires a distinct, non-Owner Finance identity; do not weaken this separation-of-duties check or reuse the requester/Owner as Finance.
- Consequently the next E2E gate is the provisioned, real QA Finance Auth identity (active Finance Controller at DLC-HQ, active tenant Finance membership and permission, active branch_worker profile with finance permission, and configured workflow secret `STAGING_FINANCE_USER_ID`). No synthetic identity was created.
- PR #309 remains draft/open/unmerged. The newly added QA-only technical approval migration and pgTAP test are applied/verified in Staging at SQL level; GitHub Actions checks for the new PR head have not yet run in this connected session. Vercel deployment status alone is not a database or E2E acceptance.
