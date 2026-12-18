import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/staging-cashier-pos-e6.yml", "utf8");
const posScript = readFileSync("tests/staging/kds-pos-stock-positive.mjs", "utf8");

test("Cashier POS E6 workflow is manual-only and requires explicit staging mutation confirmation", () => {
  const triggers = workflow.split(/^permissions:\s*$/m, 1)[0];
  assert.match(triggers, /workflow_dispatch:/);
  assert.doesNotMatch(triggers, /^\s+(?:push|pull_request|schedule):/m);
  assert.match(workflow, /confirm_staging_mutations:/);
  assert.match(workflow, /inputs\.confirm_staging_mutations == true/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(workflow, /isServiceRoleKey/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_CASHIER_USER_ID/);
  assert.doesNotMatch(workflow, /historical-cash-tender-backfill/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_CASHIER_USER_ID/);
  assert.doesNotMatch(workflow, /historical-cash-tender-backfill/);
});

test("Cashier access acceptance must PASS before the Cashier POS transaction E2E starts", () => {
  const accessStep = workflow.indexOf("node tests/staging/cashier-access-positive.mjs");
  const accessValidation = workflow.indexOf("Validate Cashier access acceptance evidence");
  const posStep = workflow.indexOf("node tests/staging/kds-pos-stock-positive.mjs");
  assert.ok(accessStep >= 0 && accessValidation > accessStep && posStep > accessValidation);
  assert.match(workflow, /evidence\.result !== "PASS"/);
  assert.match(workflow, /const expectedTarget = cashierId\.length > 12/);
  assert.match(workflow, /evidence\.target_user_id !== expectedTarget/);
  assert.doesNotMatch(workflow, /b930897c-f8fb-443b-9056-e70c08b31446/);
});

test("Cashier POS E2E requires complete persisted reconciliation evidence and uploads sanitized artifacts", () => {
  assert.match(workflow, /evidence\.status !== "PASS"/);
  for (const key of ["cashier_user_id","sale_id","ticket_id","cash_reconciliation_id","shift_close"]) {
    assert.match(workflow, new RegExp("evidence\\." + key));
  }
  assert.match(workflow, /actions\/upload-artifact/);
  assert.match(workflow, /retention-days: 30/);
  assert.doesNotMatch(workflow, /::add-mask::|echo .*SERVICE_ROLE_KEY/);
});

test("Cashier E6 workflow checks out the trusted source before loading local key validation helpers", () => {
  assert.ok(workflow.indexOf("actions/checkout@") < workflow.indexOf("isServiceRoleKey"));
  assert.ok(workflow.indexOf("actions/setup-node@") < workflow.indexOf("isServiceRoleKey"));
});

test("Cashier access script revokes both temporary sessions even when acceptance fails", () => {
  const accessScript = readFileSync("tests/staging/cashier-access-positive.mjs", "utf8");
  assert.match(accessScript, /let ownerSession = null/);
  assert.match(accessScript, /let cashierSession = null/);
  assert.match(accessScript, /try \{/);
  assert.match(accessScript, /finally \{/);
  assert.match(accessScript, /revokeLocalSession/);
  assert.match(accessScript, /for\(const session of \[cashierSession,ownerSession\]\)/);
  assert.match(accessScript, /session\?\.accessToken/);
});

test("combined workflow skips POS artifact validation if cashier access acceptance prevented the E2E from starting", () => {
  assert.match(workflow, /id: cashier_pos_e2e/);
  assert.match(workflow, /steps\.cashier_pos_e2e\.outcome != 'skipped'/);
});

const cashierAccessWorkflow = readFileSync(".github/workflows/staging-cashier-access-acceptance.yml", "utf8");
const existingPosE2EWorkflow = readFileSync(".github/workflows/staging-kds-pos-stock-positive-e2e.yml", "utf8");

test("Cashier access, Cashier POS E6 and standalone POS E2E workflows share one concurrency lock", () => {
  for (const source of [workflow, cashierAccessWorkflow, existingPosE2EWorkflow]) {
    assert.match(source, /group: staging-pos-acceptance/);
    assert.match(source, /cancel-in-progress: false/);
  }
});

test("POS E6 requires an approved non-QA tenant catalog mapping before stock or production mutations", () => {
  assert.match(posScript, /STAGING_E6_BLOCKED:/);
  assert.match(posScript, /Owner-approved, active, non-QA tenant catalog mapping/);
  const mappingPreflight = posScript.indexOf("const currentMapping = tenantCatalog.find");
  const blockedGuard = posScript.indexOf("STAGING_E6_BLOCKED:");
  const firstStockWrite = posScript.indexOf('call("erp-stock-movement"');
  const productionBatch = posScript.indexOf('call("erp-create-production-batch"');
  assert.ok(mappingPreflight >= 0 && blockedGuard > mappingPreflight);
  assert.ok(firstStockWrite > blockedGuard);
  assert.ok(productionBatch > firstStockWrite);
});

test("POS E6 compensates raw-material seed movements only when production has not started", () => {
  assert.match(posScript, /const stockSeedMovements = \[\]/);
  assert.match(posScript, /movement_id: seeded\.movement_id/);
  assert.match(posScript, /movement_type: "adjustment_out"/);
  assert.match(posScript, /!productionBatchId/);
  assert.match(posScript, /cleanup_stock_compensations/);
});
