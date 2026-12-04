import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const script = readFileSync("tests/staging/historical-cash-tender-backfill.mjs", "utf8");
const cashierWorkflow = readFileSync(".github/workflows/staging-cashier-access-acceptance.yml", "utf8");
const financeWorkflow = readFileSync(".github/workflows/staging-historical-cash-finance-adjustment.yml", "utf8");
const migration = readFileSync("supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql", "utf8");

test("cashier access acceptance cannot trigger historical Finance posting", () => {
  assert.match(cashierWorkflow, /workflow_dispatch/);
  assert.match(cashierWorkflow, /refs\/heads\/staging/);
  assert.doesNotMatch(cashierWorkflow, /historical-cash-tender-backfill\.mjs/);
  assert.doesNotMatch(cashierWorkflow, /Backfill seven historical cash tenders/);
});

test("historical Finance workflow is manual, staging-only, and requires explicit approval inputs", () => {
  assert.match(financeWorkflow, /workflow_dispatch/);
  assert.match(financeWorkflow, /refs\/heads\/staging/);
  assert.match(financeWorkflow, /confirm_staging_mutations:[\s\S]*required: true[\s\S]*default: false/);
  assert.match(financeWorkflow, /finance_controller_approval_reference:[\s\S]*required: true/);
  assert.match(financeWorkflow, /finance_controller_user_id:[\s\S]*required: true/);
  assert.match(financeWorkflow, /fiscal_period_id:[\s\S]*required: true/);
  assert.match(financeWorkflow, /approved_posting_date:[\s\S]*required: true/);
  assert.match(financeWorkflow, /higoadrzxnhzbbwhdbmh\.supabase\.co/);
});

test("backfill script validates active Finance Controller assignment and OPEN period before writes", () => {
  for (const name of [
    "FINANCE_CONTROLLER_APPROVAL_REFERENCE",
    "FINANCE_CONTROLLER_USER_ID",
    "FINANCE_FISCAL_PERIOD_ID",
    "FINANCE_APPROVED_POSTING_DATE",
  ]) assert.match(script, new RegExp(name));
  assert.match(script, /finance_controller/);
  assert.match(script, /status: "eq\.open"/);
  assert.match(script, /APPROVED_POSTING_DATE >= financePeriod\.starts_on/);
  assert.match(script, /APPROVED_POSTING_DATE <= financePeriod\.ends_on/);
  assert.match(script, /pos_backfill_historical_cash_tender_approved_atomic/);
  assert.doesNotMatch(script, /rpc\("pos_backfill_historical_cash_tender_atomic"/);
});

test("database gate disables the legacy RPC and binds controller, period, posting date, and audit trail atomically", () => {
  assert.match(migration, /revoke all on function public\.pos_backfill_historical_cash_tender_atomic[\s\S]*service_role/);
  assert.match(migration, /pos_backfill_historical_cash_tender_approved_atomic/);
  assert.match(migration, /finance_controller_approval_reference/);
  assert.match(migration, /POS_HISTORICAL_BACKFILL_SALE_NOT_ALLOWLISTED/);
  assert.match(migration, /POS_HISTORICAL_BACKFILL_REFERENCE_NOT_ALLOWLISTED/);
  assert.match(migration, /jp\.code='finance_controller'/);
  assert.match(migration, /public\.executive_approval_requests/);
  assert.match(migration, /public\.executive_approval_decisions/);
  assert.match(migration, /ar\.amount_idr=v_sale\.total_idr/);
  assert.match(migration, /ar\.created_by<>p_finance_controller_user_id/);
  assert.match(migration, /POS_FINANCE_CONTROLLER_APPROVAL_NOT_FOUND_OR_INVALID/);
  assert.match(migration, /fp\.status='open'/);
  assert.match(migration, /fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date/);
  assert.match(migration, /p_sale_id,p_approved_posting_date/);
  assert.match(migration, /p_fiscal_period_id,'POSPAY-'/);
  assert.match(migration, /finance\.historical_cash_tender\.adjustment_authorized/);
  assert.match(migration, /grant execute on function public\.pos_backfill_historical_cash_tender_approved_atomic[\s\S]*to service_role/);
});
