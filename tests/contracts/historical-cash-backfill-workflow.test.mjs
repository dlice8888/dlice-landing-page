import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const workflow = await readFile(".github/workflows/staging-historical-cash-backfill.yml", "utf8");
const runner = await readFile("tests/staging/run-historical-cash-tender-backfill.mjs", "utf8");
const implementation = await readFile("tests/staging/historical-cash-tender-backfill.mjs", "utf8");

test("historical cash backfill is manual, staging-only and protected by two explicit approvals", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.doesNotMatch(workflow, /^\s*(push|pull_request):/m);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /secrets\.STAGING_SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /confirm_staging_mutations/);
  assert.match(workflow, /finance_periods_authorized/);
  assert.match(workflow, /persist-credentials: false/);
  assert.match(workflow, /if-no-files-found: ignore/);
});

test("runner fixes project, tenant, branch and exact seven-sale allowlist", () => {
  assert.match(runner, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(runner, /00000000-0000-4000-8000-000000000001/);
  assert.match(runner, /90000000-0000-4000-8000-000000000001/);
  assert.equal((runner.match(/POS-QA-DLICE-A-2026/g) || []).length, 7);
  assert.match(runner, /isServiceRoleKey\(key\)/);
  assert.match(runner, /FINANCE_PERIODS_AUTHORIZED/);
});

test("all seven original-date fiscal periods and snapshot RPC are checked before importing mutator", () => {
  assert.match(runner, /starts_on: `lte\.\$\{sale\.business_date\}`/);
  assert.match(runner, /ends_on: `gte\.\$\{sale\.business_date\}`/);
  assert.match(runner, /periods\.length,\s*1/);
  assert.match(runner, /periods\[0\]\.status, "open"/);
  assert.match(runner, /await rpcProbe\(\)/);
  assert.ok(runner.indexOf("await preflight()") < runner.indexOf('await import("./historical-cash-tender-backfill.mjs")'));
  assert.match(runner, /--preflight-only/);
});

test("mutator retains stable idempotency keys and verifies payment and cash evidence", () => {
  assert.match(implementation, /historical-cash-v1-\$\{sale\.id\}/);
  assert.match(implementation, /pos_backfill_historical_cash_tender_atomic/);
  assert.match(implementation, /pos_reconcile_historical_cash_shift_atomic/);
  assert.match(implementation, /pos_historical_cash_tender_backfilled/);
  assert.match(implementation, /pos_historical_cash_reconciliation_reconstructed/);
  assert.match(implementation, /financeJournalCount/);
  assert.match(implementation, /cash_reconciliation/);
});
