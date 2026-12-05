import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const script = readFileSync("tests/staging/historical-cash-tender-backfill.mjs", "utf8");
const requestScript = readFileSync("tests/staging/historical-cash-finance-approval-request.mjs", "utf8");
const workflow = readFileSync(".github/workflows/staging-cashier-access-acceptance.yml", "utf8");
const migration = readFileSync("supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql", "utf8");

test("cashier access acceptance cannot trigger historical Finance posting", () => {
  assert.ok(workflow.includes("workflow_dispatch"));
  const cashierJob = workflow.slice(
    workflow.indexOf("cashier-access-acceptance:"),
    workflow.indexOf("historical-cash-finance-adjustment:")
  );
  assert.ok(cashierJob.includes("operation == 'cashier_access'"));
  assert.ok(!cashierJob.includes("historical-cash-tender-backfill.mjs"));
  assert.ok(workflow.includes("historical-cash-finance-adjustment:"));
  assert.ok(workflow.includes("operation == 'historical_cash_finance_adjustment'"));
});

test("one existing dispatch workflow selects a separate manual staging Finance operation", () => {
  assert.ok(workflow.includes("type: choice"));
  assert.ok(workflow.includes("- historical_cash_finance_adjustment"));
  assert.ok(workflow.includes("confirm_staging_mutations:"));
  assert.ok(workflow.includes("default: false"));
  assert.ok(workflow.includes("finance_controller_approval_reference:"));
  assert.ok(workflow.includes("finance_controller_user_id:"));
  assert.ok(workflow.includes("fiscal_period_id:"));
  assert.ok(workflow.includes("approved_posting_date:"));
  assert.ok(workflow.includes("https://higoadrzxnhzbbwhdbmh.supabase.co"));
});

test("backfill script validates active Finance Controller assignment, approval ledger and OPEN period before writes", () => {
  for (const name of [
    "FINANCE_CONTROLLER_APPROVAL_REFERENCE",
    "FINANCE_CONTROLLER_USER_ID",
    "FINANCE_FISCAL_PERIOD_ID",
    "FINANCE_APPROVED_POSTING_DATE",
    "executive_approval_requests",
    "executive_approval_decisions",
    "finance.historical_cash_tender.adjustment_authorized",
    "fiscal_period_id,amount_idr,status,debit_account",
    "financeApprovalAudit",
    "pos_backfill_historical_cash_tender_approved_atomic",
  ]) assert.ok(script.includes(name), `missing required script contract: ${name}`);
  assert.ok(script.includes('status: "eq.approved"'));
  assert.ok(script.includes('decision: "eq.approve"'));
  assert.ok(script.includes('status: "eq.open"'));
  assert.ok(script.includes("APPROVED_POSTING_DATE >= financePeriod.starts_on"));
  assert.ok(script.includes("APPROVED_POSTING_DATE <= financePeriod.ends_on"));
  assert.ok(!script.includes('rpc("pos_backfill_historical_cash_tender_atomic"'));
});

test("database gate disables the legacy RPC and binds allowance, separation of duties, approval, period, and posting date atomically", () => {
  for (const name of [
    "revoke all on function public.pos_backfill_historical_cash_tender_atomic",
    "pos_backfill_historical_cash_tender_approved_atomic",
    "finance_controller_approval_reference",
    "POS_HISTORICAL_BACKFILL_SALE_NOT_ALLOWLISTED",
    "POS_HISTORICAL_BACKFILL_REFERENCE_NOT_ALLOWLISTED",
    "jp.code='finance_controller'",
    "public.executive_approval_requests",
    "public.executive_approval_decisions",
    "ar.amount_idr=v_sale.total_idr",
    "ar.created_by<>p_finance_controller_user_id",
    "POS_FINANCE_CONTROLLER_APPROVAL_NOT_FOUND_OR_INVALID",
    "fp.status='open'",
    "fiscal_period_id,entry_code,branch_id,source_type,source_id,entry_date",
    "p_sale_id,p_approved_posting_date",
    "p_fiscal_period_id,'POSPAY-'",
    "finance.historical_cash_tender.adjustment_authorized",
    "d.source_version=v_approval.source_version",
    "POS_HISTORICAL_SHIFT_HAS_PENDING_SALES",
    "POS_HISTORICAL_SALE_KDS_EVIDENCE_MISSING",
    "POS_HISTORICAL_SALE_STOCK_EVIDENCE_MISMATCH",
    "grant execute on function public.pos_backfill_historical_cash_tender_approved_atomic",
  ]) assert.ok(migration.includes(name), `missing required migration contract: ${name}`);
  const idempotencyLookup = migration.indexOf("from public.pos_tender_idempotency_requests");
  const mutablePeriodGuard = migration.indexOf("POS_FINANCE_BACKFILL_REQUIRES_ONE_OPEN_PERIOD");
  assert.ok(idempotencyLookup > 0 && idempotencyLookup < mutablePeriodGuard,
    "idempotent replay must be resolved before mutable Finance period validation");
});


test("Finance posting date validator accepts ISO dates and rejects malformed values", () => {
  const match = script.match(
    /assert\.match\(APPROVED_POSTING_DATE,\s*(\/[^/]+\/),\s*"Approved YYYY-MM-DD posting date is required"\)/
  );
  assert.ok(match, "posting date validation must use an explicit regular expression");
  assert.equal(match[1], "/^\\d{4}-\\d{2}-\\d{2}$/");
  const validator = new RegExp(match[1].slice(1, -1));
  assert.ok(validator.test("2026-12-05"), "valid ISO calendar date must pass the format check");
  assert.ok(!validator.test("2026/12/05"), "slash-separated date must fail");
  assert.ok(!validator.test("not-a-date"), "non-date input must fail");
});


test("historical cash Finance approval requests are a separate non-posting staging operation", () => {
  assert.ok(workflow.includes("- historical_cash_finance_request"));
  assert.ok(workflow.includes("operation == 'historical_cash_finance_request'"));
  assert.ok(workflow.includes("Submit seven historical cash requests to the Finance approval inbox only"));
  assert.ok(requestScript.includes('rpc("enqueue_executive_approval"'));
  assert.ok(requestScript.includes('p_entity_type: "historical_cash_tender_backfill"'));
  assert.ok(requestScript.includes('p_category: "finance"'));
  assert.ok(requestScript.includes('approval.required_roles.includes("finance_controller")'));
  assert.ok(requestScript.includes('approval.allow_self_approval, false'));
  assert.ok(!requestScript.includes("pos_backfill_historical_cash_tender_approved_atomic"));
  assert.ok(!requestScript.includes("pos_reconcile_historical_cash_shift_atomic"));
  assert.ok(!requestScript.includes('rpc("pos_record_tender_atomic"'));
  assert.ok(requestScript.includes("SUBMITTED_FOR_INDEPENDENT_FINANCE_APPROVAL"));
});

test("historical cash approval submission is audited only on first request creation", () => {
  assert.ok(migration.includes("executive.approval.requested"));
  assert.ok(migration.includes("if v_created and p_entity_type='historical_cash_tender_backfill'"));
});

test("staging approval request workflow uses real GitHub expressions without escaped literals", () => {
  assert.ok(!workflow.includes("\\${{"));
  assert.ok(workflow.includes("${{ secrets.STAGING_SUPABASE_URL }}"));
  assert.ok(workflow.includes("${{ secrets.STAGING_SUPABASE_SERVICE_ROLE_KEY }}"));
  assert.ok(workflow.includes("${{ inputs.confirm_staging_mutations }}"));
});
