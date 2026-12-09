import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(".github/workflows/staging-historical-cash-backfill.yml", "utf8");
const runner = await readFile("tests/staging/run-historical-cash-tender-backfill.mjs", "utf8");
const implementation = await readFile("tests/staging/historical-cash-tender-backfill.mjs", "utf8");
const submitWorkflow = await readFile(".github/workflows/staging-historical-cash-adjustment-submit.yml", "utf8");
const submitter = await readFile("tests/staging/submit-historical-cash-adjustment-requests.mjs", "utf8");
const edgeFunction = await readFile("supabase/functions/dlice-orders/index.ts", "utf8");
const erpUi = await readFile("erp.html", "utf8");
const releaseDoc = await readFile("docs/release/2026-12-04-historical-cash-tender-backfill-workflow.md", "utf8");

test("historical cash backfill is manual, staging-only and protected by two explicit approvals", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /group: staging-pos-acceptance/);
  assert.match(submitWorkflow, /group: staging-pos-acceptance/);
  assert.doesNotMatch(workflow, /^\s*(push|pull_request):/m);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /secrets\.STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /confirm_staging_mutations/);
  assert.match(workflow, /finance_adjustments_authorized/);
  assert.match(workflow, /persist-credentials: false/);
  assert.match(workflow, /if-no-files-found: ignore/);
});

test("runner fixes project, tenant, branch and exact seven-sale allowlist", () => {
  assert.match(runner, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(runner, /00000000-0000-4000-8000-000000000001/);
  assert.match(runner, /90000000-0000-4000-8000-000000000001/);
  assert.equal((runner.match(/POS-QA-DLICE-A-2026/g) || []).length, 7);
  assert.match(runner, /isServiceRoleKey\(key\)/);
  assert.match(runner, /FINANCE_ADJUSTMENTS_AUTHORIZED/);
});

test("all seven Finance Controller approvals and adjustment periods are checked before importing mutator", () => {
  assert.match(runner, /finance_prior_period_adjustments/);
  assert.match(runner, /executive_approval_requests/);
  assert.match(runner, /executive_approval_decisions/);
  assert.match(runner, /finance_controller/);
  assert.match(runner, /period\.status,"open"/);
  assert.match(runner, /pos_backfill_historical_cash_adjustment_atomic/);
  assert.match(runner, /await rpcProbe\("pos_backfill_historical_cash_adjustment_atomic"/);
  assert.ok(runner.indexOf("await preflight()") < runner.indexOf('await import("./historical-cash-tender-backfill.mjs")'));
  assert.match(runner, /--preflight-only/);
});

test("posting gate requires an aggregate immateriality assessment and blocks material errors", () => {
  assert.match(runner, /aggregateAmountIdr[\s\S]*?700/);
  assert.match(runner, /decision\.reason/);
  assert.match(runner, /AGGREGATE_AMOUNT_IDR/);
  assert.match(runner, /MATERIALITY\\s\*=\\s\*IMMATERIAL/);
  assert.match(runner, /FINANCIAL_STATEMENTS_ISSUED/);
  assert.match(runner, /TREATMENT\\s\*=\\s\*ADJUSTMENT_PERIOD_POSTING/);
  assert.match(runner, /MATERIALITY_BASIS/);
  assert.match(submitter, /Finance Controller must document MATERIALITY=IMMATERIAL/);
});

test("mutator retains stable idempotency keys and verifies payment and cash evidence", () => {
  assert.match(implementation, /historical-cash-adjustment-v1-\$\{sale\.id\}/);
  assert.match(implementation, /pos_backfill_historical_cash_adjustment_atomic/);
  assert.match(implementation, /pos_reconcile_historical_cash_shift_atomic/);
  assert.match(implementation, /pos_historical_cash_prior_period_adjustment_posted/);
  assert.match(implementation, /pos_historical_cash_reconciliation_reconstructed/);
  assert.match(implementation, /financeJournalCount/);
  assert.match(implementation, /cash_reconciliation/);
  assert.match(implementation, /pendingSales\.length, 0/);
});

test("prior-period adjustment is Finance-Controller approved and posts only to its OPEN adjustment period", async () => {
  const migration = await readFile("supabase/migrations/20261204173137_finance_prior_period_adjustment_approval_and_posting.sql", "utf8");
  const pgTap = await readFile("supabase/tests/finance_prior_period_adjustment_approval_posting.test.sql", "utf8");
  const materialityMigration = await readFile("supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql", "utf8");
  const sourceEvidenceMigration = await readFile("supabase/migrations/20261205120000_harden_historical_cash_backfill_source_evidence.sql", "utf8");
  assert.match(migration, /finance_prior_period_adjustment/);
  assert.match(migration, /array\['finance_controller'\]::text\[\]/);
  assert.match(migration, /allow_self_approval\)\s*values[\s\S]*?finance_prior_period_adjustment[\s\S]*?false/);
  assert.match(migration, /executive_approval_decisions/);
  assert.match(migration, /POS_HISTORICAL_ADJUSTMENT_APPROVAL_NOT_APPROVED/);
  assert.match(migration, /POS_HISTORICAL_ADJUSTMENT_PERIOD_NOT_OPEN_OR_DATE_OUTSIDE_PERIOD/);
  assert.match(migration, /POS_HISTORICAL_ADJUSTMENT_SHIFT_RECONCILIATION_MISMATCH/);
  assert.match(materialityMigration, /POS_HISTORICAL_ADJUSTMENT_MATERIALITY_EVIDENCE_INVALID/);
  assert.match(materialityMigration, /POS_HISTORICAL_ADJUSTMENT_BATCH_MATERIALITY_GATE_FAILED/);
  assert.match(materialityMigration, /AGGREGATE_AMOUNT_IDR/);
  assert.ok(materialityMigration.includes("~ '^[0-9]{1,18}$' then (tm.permissions->>'approval_limit_idr')::bigint else 0::bigint"), "approval limit input is validated before bigint cast");
  assert.match(migration, /financeEntryDate',v_adjustment\.posting_date/);
  assert.match(migration, /original_business_date/);
  assert.match(pgTap, /posting requires approved decision and OPEN adjustment period/);
  assert.match(sourceEvidenceMigration, /POS_HISTORICAL_ADJUSTMENT_SHIFT_HAS_PENDING_SALES/);
  assert.match(sourceEvidenceMigration, /POS_HISTORICAL_ADJUSTMENT_KDS_EVIDENCE_MISSING/);
  assert.match(sourceEvidenceMigration, /POS_HISTORICAL_ADJUSTMENT_STOCK_EVIDENCE_MISMATCH/);
  assert.match(sourceEvidenceMigration, /revoke all on function public\.pos_backfill_historical_cash_tender_atomic[\s\S]*?from public, anon, authenticated, service_role/);
  assert.match(pgTap, /legacy unapproved historical cash RPC is revoked from every API role/);
  assert.match(sourceEvidenceMigration, /hashtextextended\(v_adjustment\.tenant_id::text\|\|':'\|\|btrim\(p_idempotency_key\),0\)/);
  assert.match(pgTap, /posting requires exactly two source stock movements/);
});

test("release evidence records current staging blockers and the legacy RPC revocation gate", () => {
  assert.match(releaseDoc, /Staging snapshot verified 2026-12-05/);
  assert.match(releaseDoc, /OPEN fiscal periods: 0/);
  assert.match(releaseDoc, /pos_backfill_historical_cash_tender_atomic[\s\S]*?service_role/);
  assert.match(releaseDoc, /candidate forward migration revokes it from all API roles/);
});

test("Finance prior-period adjustments are selectable in the authenticated approval inbox", () => {
  assert.match(edgeFunction, /\["procurement","finance","finance_prior_period_adjustment","hr","branch_ops"\]/);
  assert.match(erpUi, /categories:\[\x27procurement\x27,\x27finance\x27,\x27finance_prior_period_adjustment\x27,\x27hr\x27,\x27branch_ops\x27\]/);
});

test("adjustment submission is manual, period-bound and idempotent before Finance approval", () => {
  assert.match(submitWorkflow, /workflow_dispatch:/);
  assert.match(submitWorkflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(submitWorkflow, /environment: staging/);
  assert.match(submitWorkflow, /adjustment_period_id/);
  assert.match(submitter, /FINANCE_ADJUSTMENT_PERIOD_ID/);
  assert.match(submitter, /FINANCE_ADJUSTMENT_POSTING_DATE/);
  assert.match(submitter, /submit_finance_prior_period_adjustment/);
  assert.match(submitter, /closed/);
  assert.match(submitter, /No tender, receipt, Finance journal/);
});
