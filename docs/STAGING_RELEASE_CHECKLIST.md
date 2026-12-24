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

## 2026-12-16 — canonical migration provenance and Procurement implementation port

- Migration source restoration PRs #311, #312 and #313 are merged to Staging. The canonical source filenames now match the actual recorded Staging versions, including resolver ACL version `20261215190335` and the five historical Procurement/AP versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063335`, and `20261212070155`.
- These are provenance restorations for versions already recorded in `supabase_migrations.schema_migrations`; do not reapply them and do not edit migration history.
- The new Procurement implementation PR ports the latest `dlice-orders` Edge Function, supplier invoice proof-byte verification Edge Function and unit tests, tenant-scoped requisition/receiving pgTAP contracts, runtime tenant-isolation fixture, and explicit Staging acceptance workflows. The five AP migration sources and the Inventory/Finished Goods/Kitchen migration sources are inherited from Staging and are not re-added.
- The procurement receiving positive-path workflow is explicitly gated by `confirm_staging_mutations=true`. Do not run it until the required QA Finance identity, active permissions, Owner-approved QA policy, and branch receiving setup have been verified. A PR contract-test pass is not evidence that a QA account was provisioned or that a PO/receipt/stock ledger transaction was executed.
- The PR #308 read-only tenant acceptance workflow remains a read-only probe. Do not interpret its successful contract tests as an authenticated browser E6 transaction.
- Production remains audit-only. No manual edits to `schema_migrations`, no fabricated operational records, and no release gate changes. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until authenticated positive/negative E2E and source-to-ledger reconciliation pass.


## 2026-12-17 — Finance migration source/history version parity

- PR #342's Finance migration was applied to Staging by the controlled migration operation. Supabase recorded applied version `20261216191513` with recorded migration name `20261216100000_harden_historical_cash_backfill_source_evidence`.
- PR #346 renames the repository source file to `supabase/migrations/20261216191513_harden_historical_cash_backfill_source_evidence.sql`. The SQL blob is unchanged (`096ff7715546cf97e3442e4dfd0def1b259524a8`); this is a filename/history provenance correction only, not a new migration or database mutation.
- Require exact-head quality checks and disposable PostgreSQL migration replay before merging the rename. Never edit `schema_migrations` manually or reapply this migration.
- The Finance migration introduced a service-role-only adjustment-posting RPC and revoked execution from the obsolete tender-backfill RPC. No historical Cash transactions were posted; Finance Controller approval and OPEN fiscal period remain prerequisites.


## 2026-12-17 — Domain 15 default ACL canonical owner port (Staging base refresh)

- Canonical owner: Admin & Access Control, issue #336, PR #348.
- Source PRs #215 and #285 contain byte-distinct but SQL-equivalent default ACL migrations; stale candidate PRs #343 and #347 are superseded.
- One forward-only migration, `20261216110000_admin_default_table_sequence_acl_hardening.sql`, revokes postgres-owned public-schema DEFAULT privileges on tables and sequences from PUBLIC, anon and authenticated. Existing object grants are unchanged; service_role defaults are preserved.
- Four pgTAP assertions cover the client-role denies and service_role preservation. Require exact-head CI and disposable full migration replay before merge.
- Staging history does not contain version `20261216110000`; do not manually edit migration history or apply source versions from #215/#285.


## 2026-12-17 — Admin default ACL migration source/history parity

- PR #348 merged the canonical Domain 15 migration and applied it to Staging. Supabase recorded applied version `20261216193020` with name `20261216110000_admin_default_table_sequence_acl_hardening`.
- PR #351 renames the repository source to `supabase/migrations/20261216193020_admin_default_table_sequence_acl_hardening.sql` without changing SQL content (blob `874f366c23f9769795d9d160323c2a0cd664b24c`).
- This is a filename-only provenance correction. The migration is already applied; do not reapply it or manually edit `schema_migrations`.
- Exact-head quality checks and disposable PostgreSQL migration replay are required before merging the rename.


## 2026-12-17 — Domain 03 Order Management canonical port

- Canonical owner issue #324; fresh current-Staging owner PR #350.
- Ported the 24-path file manifest from #344 head `ef227af88667fe7ee7744ee6127ef23411ab7f44` onto Staging head `1770fd4c5a195c178d5cdd2cb2f3211e8e4d3575`.
- Four Order migrations are byte-identical to their #284 source predecessors; one executable source per behavior is retained under the forward `2026121612/13/14` versions.
- Staging history does not yet contain those four versions. No Order migration was applied as part of this port.
- Exact-head CI and disposable PostgreSQL full migration replay are mandatory before merge.


## 2026-12-17 — Order Management migrations applied and source/history parity

- Canonical Order Management owner PR #350 merged to Staging at `a483c3d2dbde965b49ba3559313bdc19c85e614c`.
- Exact-head PR checks all passed: quality, stock transfer boundary, KDS offline, feature/Midtrans, CORS, Procurement requisition/receiving, CRM replay, and full disposable PostgreSQL migration replay.
- QA Finance provisioning contract-tests passed but the actual `provision-qa-finance-controller` job was skipped.
- Four Order migrations applied sequentially to Staging. Supabase history records:
  - `20261216194403` — `order_queue_stable_keyset_cursor`
  - `20261216194408` — `order_branch_failover_primary_preference`
  - `20261216194411` — `atomic_online_order_idempotency_forward`
  - `20261216194413` — `order_status_notification_outbox_enqueue`
- PR #352 renames the four source files to those exact history versions. Each source blob is preserved byte-for-byte; SQL is not reapplied and migration history is not edited.
- Live checks: `online_order_idempotency` has RLS enabled; anon/authenticated SELECT denied; service_role SELECT allowed. The Order RPCs deny anon/authenticated EXECUTE and allow service_role EXECUTE.
- Staging history now has 163 rows. Migration replay and file/history parity are separate checks from authenticated P01–P09 and E6 runtime acceptance.

## 2026-12-20 — Online reservation expiry migration source/history parity

- Staging migration history records version `20261220161300` with name `order_reservation_expiry_and_late_payment_guard`; the hosted migration is already applied and must not be replayed against Staging.
- Canonical repository source is `supabase/migrations/20261220161300_order_reservation_expiry_and_late_payment_guard.sql`, matching the applied history version.
- The former source filename `20261220180000_order_reservation_expiry_and_late_payment_guard.sql` is retained byte-identically under `docs/migration-source-archive/20261208/` for provenance only; it is not a pending migration and must never be replayed.
- The contract test verifies the canonical filename against migration history and checks the old filename as an archived duplicate pair.
- No hosted DDL, migration-history edits, or operational data mutations are part of this source-parity correction. Exact-head quality, disposable migration replay, and CRM replay are required before merge.

## 23 December 2026 — Buyer catalog pricing and migration provenance

- Restored `20261222144721_dlc_hq_shared_daily_sku_capacity.sql` from the applied PR #452 source so the Staging migration directory contains all 180 versions recorded in `supabase_migrations.schema_migrations`.
- The Landing Page `list-products` action resolves only the Owner-controlled `standard` price through `dlice_resolve_customer_product_price`; it returns the resolved price and policy version, never reseller quantity tiers.
- Price resolution fails closed if a published product has no valid standard price.
- The dedicated `login.html` operational entry point exchanges credentials through the existing server `admin-login` action and redirects to the authenticated ERP workspace.
- This is a Staging PR change. Public routing and tenant-isolation release gates remain closed until protected P01–P15 and authenticated E2E acceptance are certified. No Production migration or deployment is authorized by this change.

## 23 December 2026 — Reseller payment lifecycle and Finance settlement

- Added a dedicated reseller_order_payment_records ledger. Reseller payments do not create synthetic rows in orders or payment_records.
- Payment submission is scoped to the authenticated reseller branch, final approved order, exact immutable order total, proof object under the order path, and an idempotency key.
- Payment verification/rejection is a SECURITY DEFINER atomic decision RPC with seller-tenant Finance/Owner authorization and submitter/approver separation of duties. Verification does not mark the order paid; only successful settlement reconciliation does.
- Settlement items now support exactly one source: standard payment, POS sale, or reseller payment. Reseller settlement is matched through reseller_reconcile_settlement_atomic.
- Finance COA mapping is tenant-scoped and requires explicit Platform Owner approval of active, postable accounts with the correct account nature. No default accounts are seeded.
- Owner/Finance-approved recognition policy (2026-12-24): payment receipt is a customer advance / contract liability; recognize revenue only when trusted fulfillment/delivery is proven; gateway fees are separate expense; refunds/reversals must be atomic, idempotent, tenant-scoped, and auditable.
- Settlement posts net bank receipt and gateway fee expense against the reseller customer-advance liability (not receivable or revenue). COA mapping requires asset/liability/revenue/expense account nature checks and an audited idempotent RPC.
- A separate immutable fulfillment-recognition ledger/RPC is present in source for partial/full revenue recognition, but it is NOT release-ready: it currently accepts caller-supplied amount/reference, has no canonical FK to the existing delivery dispatch/POD model, does not validate branch assignment, and writes Finance journal entries with NULL branch_id. Do not use it to recognize revenue until those gaps are fixed and positive/negative E2E tests pass.
- Refund, reversal, return-after-fulfillment, and their balanced journal compensation are still outstanding acceptance requirements. Direct client table grants are revoked for anon/authenticated.
- Disposable runtime probes check RPC execution/negative guards, RLS denial, and unauthenticated Edge API denial. They do not fabricate bank evidence, COA accounts, reseller payment fixtures, or claim a positive financial reconciliation.
- Protected P01–P15 and authenticated Staging E6 remain separate release gates. Do not merge, apply the migration to hosted Staging, open tenant/public routing gates, or consolidate PR/workflows until the protected Staging runs and positive E6 reconciliation are evidenced.