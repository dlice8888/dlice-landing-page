# Staging migration and authenticated tenant A/B acceptance runbook

Status: **PREPARED — NOT AUTHORIZED / NOT EXECUTED**  
Target: Supabase staging project `higoadrzxnhzbbwhdbmh` only  
Source: PR #181, branch `feat/hq-manual-payment-pos-20261130`  
Current source head at preparation: `d5328e5a53d76c21bb04e485969b4d8c257de09e` (exact-head CI and disposable replay completed; subsequent CSV evidence documentation commit is being revalidated)

## Hard safety gates

- No production project, secrets, database, deployment, or data changes.
- Do not merge PR #181, run `db push`, edit `schema_migrations`, or apply any migration until the user separately approves the staging execution window.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.
- Do not weaken RLS, tenant/branch checks, function ACLs, Auth, audit logs, idempotency, or immutable receipt/ledger behavior.
- Never expose service-role credentials to browser code, logs, test output, or the client.
- Do not mutate legacy Midtrans transactions without authoritative provider/merchant evidence and QA/bank evidence.

## Gate 0 — exact-head evidence

Required before staging planning can become execution:
- All workflows must complete against the exact PR head, not a prior commit.
- Disposable replay must apply all repository migrations from a clean database.
- pgTAP and all feature/domain contract tests must pass.
- Archive workflow run IDs, commit SHA, test file/assertion counts, and logs.
- Re-run if any source, test, migration, manifest, or workflow file changes.

Previous fully validated code head: `ba4df488b8dc1be4ee03c9ca485c66306df61a1d` (9/9 workflows PASS; 22 pgTAP files / 1,801 assertions). This does not validate subsequent migration or Edge retirement changes.
- New retirement handler and tests are added under `supabase/functions/pos-midtrans-payment/`; `quality-checks.yml` now runs Deno type-check and unit tests.
- Migration `20261129133000` was corrected to remove direct tender insertion, eliminating the intermediate duplicate-tender state before `20261130121103`; a contract asserts this invariant.
- At source head `d5328e5a53d76c21bb04e485969b4d8c257de09e`, all nine PR workflows completed successfully, including disposable migration replay and CRM disposable replay. This does not validate the subsequent documentation-only CSV reconciliation commit; exact-head workflows must be checked again.
- CI/disposable evidence is not authenticated staging acceptance.

## Gate 1 — migration inventory and history

Reconcile repository source against staging history before any migration:
- 112 repository source migrations, 111 staging history rows.
- 94 exact version matches.
- 17 history alias versions across 14 source files; compare exact stored SQL bytes, not names or current schema alone.
- 4 source-only migrations; 0 unmatched staging-only history versions.
- Preserve the read-only reconciliation manifest and exact stored SQL evidence. Never repair history rows by hand.

Source-only migration order for review:
1. `20261129133000_pos_single_cash_tender_allocation.sql` — POS atomic checkout/cash tender behavior. Recheck dependencies on POS checkout, recipe/modifier, stock and tender schema; verify later cash-finalization migration supersedes the tender allocation path without double insertion.
2. `20261130121101_pos_hq_manual_payment_cross_tenant.sql` — HQ manual bank-transfer/QRIS authorization and approval; removes new Midtrans intent/Snap creation RPCs but retains historical provider ledgers/applier. **Blocked until payment-creation Edge Function retirement is prepared and pending Midtrans records have evidence-backed terminal dispositions.**
3. `20261130121102_harden_owner_branch_assignment_json_boolean.sql` — requires Owner Auth Admin metadata to be JSON boolean true and service-role-only audited mutation. Verify current Owner identity and assignment path before applying.
4. `20261130121103_pos_cash_tender_single_atomic_finalize.sql` — replaces cash checkout routine to avoid duplicate tender allocation; depends on checkout/cash tender functions from prior source. Recheck one and only one cash tender and exact drawer delta after modifiers.

All four must be replayed together in repository order on a fresh disposable database. Migration `20261129133000` is corrected so it does not directly insert into `pos_sale_tenders`; both the first and final migration rely on the single `pos_record_tender_atomic` call in the checkout wrapper. Apply the four files in a controlled window with application writes paused or otherwise proven safe across intermediate migration commits. Capture function definition, ACL, SECURITY DEFINER/search_path, triggers, indexes, FK/check constraints, RLS/policies, and tenant/branch scope. See `FOUR_SOURCE_ONLY_MIGRATIONS_DEPENDENCY_AUDIT_20261130.md`.

## Gate 2 — legacy Midtrans disposition (blocking)

Read `MIDTRANS_LEGACY_DISPOSITION_20261130.md` and `MIDTRANS_EVIDENCE_REQUEST_20261130.md` (18 provider order IDs + four orphan POS sale references). Current staging snapshot:
- 2 paid sales (Rp120,000): sale-level reconciled by verified/applied capture, exact tender and Finance journal; no payout settlement row.
- 18 pending intents (Rp1,080,000): no verified provider events, tenders or Finance journals.
- 4 pending orphan sales (Rp240,000): no intent/provider event/tender/journal.
- No Midtrans settlement rows.

Required external evidence:
- Authoritative Midtrans status response and merchant-portal export for all 18 provider order IDs.
- QA cashier/session and bank evidence for the 4 orphan sales.
- Provider payout/bank statement for the 2 paid sales before any settlement record is created.

Do not cancel, expire, void, mark failed, settle, delete, or rewrite these records on inference alone. Keep the webhook applier and historical intent/event ledgers until pending records have auditable terminal outcomes and a retention/settlement decision.

Retirement source is now prepared in `supabase/functions/pos-midtrans-payment/` with exact-origin CORS, explicit HTTP 410 for all non-preflight requests, and Deno tests. It is wired into quality checks but **not deployed**. Before applying migration `20261130121101`, deploy this handler to staging only with `verify_jwt=true` and the exact staging `DLICE_ALLOWED_ORIGINS`; verify POST returns 410, unapproved origins fail closed, and `midtrans-pos-webhook` remains active and applies signed historical events. Never disable or redeploy the webhook as part of payment-creation retirement.

## Gate 3 — preflight and backup evidence

After Gate 0–2 and explicit staging approval:
1. Confirm project ref exactly `higoadrzxnhzbbwhdbmh` and environment label staging.
2. Export schema/catalog snapshot and migration history; record row counts and checksums for affected POS/Finance ledgers.
3. Confirm recoverable backup/PITR point and rollback owner/window.
4. Verify staging secrets are sourced only from GitHub Environment `staging`; never print secret values.
5. Verify Owner Auth account, `app_metadata.platform_owner` JSON boolean, active HQ Finance position/assignment, permissions, start/end dates, and active profile. Do not edit Auth metadata using SQL.
6. Verify bank transfer is configured; QRIS remains disabled until approved Storage asset exists in the expected private bucket and the asset's ACL/path is verified.
7. Verify the four source-only migration files and all dependent versions are present at the approved exact commit.

Abort on project mismatch, drift, missing backup, unexplained history mismatch, unexpected ACL/RLS delta, unresolved Midtrans disposition, or failed disposable replay.

## Gate 4 — staging migration execution (requires separate approval)

- Apply only the reviewed source migrations in repository order using the approved Supabase migration workflow.
- Do not manually insert/update migration history.
- Capture each migration result and compare post-migration schema/function/ACL/RLS/trigger/index/constraint state with the disposable baseline.
- Run read-only smoke checks before enabling any payment method.
- Do not turn on release flags or public tenant routing.

## Gate 5 — authenticated tenant A/B acceptance

Use the existing staging tenant fixtures only; never create guessed accounts:
- Tenant A: `dlice-default` (Standard, active), branch `QA-DLICE-A` (active; 2 active tenant members).
- Tenant B: `qa-reseller-e6-20261130` (Reseller, trial), branch `QA-RESELLER-E6` (active; 52 active tenant members).
- `QA-TENANT-B` belongs to `dlice-qa-isolation-b`, which is also Standard (trial); retain it as a separate Standard-vs-Standard negative isolation fixture, not as the Reseller test tenant.
- Use two independent authenticated browser sessions and actual assigned users. Never paste passwords/tokens into logs or report output.

Required positive/negative matrix:
1. A user reads/writes only A; B user reads/writes only B.
2. A cannot read or mutate B records; B cannot read or mutate A records.
3. Branch-scoped cashier can create and settle cash only in assigned branch.
4. HQ Finance without tenant membership can review/approve valid A and B manual proofs only with active Head Office Finance assignment.
5. Tenant Finance, Branch Finance, cashier submitter, expired/inactive HQ assignment, and string-valued Owner metadata are denied global approval.
6. Submitter cannot approve own proof; tenant/branch/sale identifiers cannot be rebound.
7. Duplicate idempotency key replays same response; altered payload with same key is rejected.
8. Bank transfer/QRIS remain pending until valid HQ approval; no automatic paid status on proof upload.
9. Verify immutable receipt, exactly one tender, exact sale total, one Finance journal, audit actor/tenant/branch and no duplicate ledger rows.
10. Cash tender equals final sale total after modifiers/discount; cash drawer expected balance changes once only.
11. Verify stock movement/recipe consumption, KDS ticket dispatch/status, fulfillment and order timeline remain transactionally consistent.
12. Offline/retry/replay and concurrent approval tests do not double-create tenders, receipts, stock issues, journals or audit decisions.

Capture request/response correlation IDs, database row IDs, actor IDs (redacted as appropriate), timestamps, SQL reconciliation queries and browser screenshots. No skipped, blocked, or `executed:false` acceptance row may be reported as PASS.

## Gate 6 — POS/Finance E6 reconciliation

For each accepted transaction, reconcile:
- Sale header and line-item subtotal/discount/total.
- Tender method, allocation count and sum; cash drawer movements and shift close.
- Stock movements and recipe consumption.
- KDS ticket and fulfillment/order state.
- Immutable receipt snapshot and hash/immutability behavior.
- Finance journal debit/credit balance and source linkage.
- Settlement batch/item and provider/bank evidence where applicable.
- Approval decision, idempotency record and immutable audit events.

E6 is PASS only when all linked records agree, debit equals credit, tender sum equals sale total, no duplicate side effects exist, and the two-tenant isolation tests pass in authenticated runtime. CI/disposable results alone cannot establish E6.

## Latest exact-head CI and disposable replay evidence

At PR head `d5328e5a53d76c21bb04e485969b4d8c257de09e` (2026-11-30 UTC):
- Disposable local Supabase migration replay workflow `46452185734`: PASS.
- All repository migrations applied to a clean disposable local database, including the four previously source-only versions:
  - `20261129133000_pos_single_cash_tender_allocation.sql`
  - `20261130121101_pos_hq_manual_payment_cross_tenant.sql`
  - `20261130121102_harden_owner_branch_assignment_json_boolean.sql`
  - `20261130121103_pos_cash_tender_single_atomic_finalize.sql`
- 22 pgTAP files, 1,801 assertions: PASS.
- Free quality checks `46452186073`: PASS.
- CRM disposable replay `46452185799`: PASS.
- Feature acceptance + HQ manual-payment contracts `46452185585`: PASS.
- KDS offline, runtime CORS, stock-transfer tenant boundary, procurement requisition and receiving workflows: PASS.
- This evidence validates disposable CI only; it is not a staging migration or authenticated staging acceptance.

## Uploaded Midtrans CSV cross-check and latest read-only staging preflight refresh

- Uploaded `transaction-report-M652909249-30-11-2026.csv` contains two successful Rp60,000 transactions; both match the two already-paid staging sales, including exact provider transaction IDs, verified/applied provider events, tenders and posted Finance journals. This CSV does not cover or resolve any pending sales.
- Pending Midtrans POS sales: 22.
- Pending Midtrans payment intents: 18.
- Paid Midtrans POS sales: 2.
- Active HQ Finance profiles/assignments: 0.
- Edge Functions remain: `pos-midtrans-payment` ACTIVE v9 (`verify_jwt=true`); `midtrans-pos-webhook` ACTIVE v5 (`verify_jwt=false`); `pos-manual-payment` ACTIVE v8 (`verify_jwt=true`).
- No staging mutation or Edge deployment was performed.

## Current decision

**Do not execute staging migration or authenticated staging acceptance yet.** Midtrans external evidence is still missing; payment-creation retirement is source-prepared but not deployed; HQ Finance assignment count is zero; bank transfer/QRIS remain disabled; and the CSV covers only the two already-paid sales and does not resolve the 22 pending transactions. The documentation-only commit adding this CSV evidence still requires exact-head CI confirmation. Staging has not been written by this runbook.
