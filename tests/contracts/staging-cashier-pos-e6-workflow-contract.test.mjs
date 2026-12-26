import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
const posScript = readFileSync("tests/staging/kds-pos-stock-positive.mjs", "utf8");

test("Cashier POS E6 workflow is manual-only and requires explicit staging mutation confirmation", () => {
  const jobStart = workflow.indexOf("  cashier-pos-e6:");
  const jobEnd = workflow.indexOf("  owner-import:", jobStart);
  const posJob = workflow.slice(jobStart, jobEnd);
  assert.ok(jobStart >= 0 && jobEnd > jobStart);
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(posJob, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(posJob, /github\.event_name == 'workflow_dispatch'/);
  assert.match(posJob, /inputs\.confirm_staging_pos_mutations == true/);
  assert.match(workflow, /confirm_staging_pos_mutations:/);
  assert.match(workflow, /inputs\.confirm_staging_pos_mutations == true/);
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
  const jobStart = workflow.indexOf("  cashier-pos-e6:");
  const jobEnd = workflow.indexOf("  owner-import:", jobStart);
  const posJob = workflow.slice(jobStart, jobEnd);
  const accessStep = posJob.indexOf("node tests/staging/cashier-access-positive.mjs");
  const accessValidation = posJob.indexOf("Validate Cashier access acceptance evidence");
  const posStep = posJob.indexOf("node tests/staging/kds-pos-stock-positive.mjs");
  assert.ok(posJob.includes("cashier-access-verification"));
  assert.ok(posJob.includes("needs.cashier-access-verification.result == 'success'"));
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

const existingPosE2EWorkflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");

test("Cashier access, Cashier POS E6 and standalone POS E2E workflows share one concurrency lock", () => {
  assert.match(workflow, /group: dlice-master-staging-acceptance-/);
  assert.match(workflow, /cancel-in-progress: \$\{\{ github.event_name == 'pull_request' \}\}/);
  assert.match(existingPosE2EWorkflow, /cashier-pos-e6:/);
});

test("POS E6 requires an existing Owner-approved non-QA catalog mapping before production mutations", () => {
  assert.match(posScript, /STAGING_E6_BLOCKED:/);
  assert.match(posScript, /no Owner-approved, active, published non-QA tenant catalog product exists/);
  assert.match(posScript, /const approvedMappings = tenantCatalog\.filter/);
  assert.match(posScript, /mapping_status === "approved"/);
  assert.match(posScript, /!\/qa\|test\|fixture\|sample\/i/);
  const mappingPreflight = posScript.indexOf("const approvedMappings = tenantCatalog.filter");
  const blockedGuard = posScript.indexOf("STAGING_E6_BLOCKED:");
  const inventoryPreflight = posScript.indexOf('const inventory = await call("erp-list-inventory"');
  const productionBatch = posScript.indexOf('call("erp-create-production-batch"');
  assert.ok(mappingPreflight >= 0 && blockedGuard > mappingPreflight);
  assert.ok(inventoryPreflight > blockedGuard);
  assert.ok(productionBatch > inventoryPreflight);
});

test("POS E6 never seeds raw-material inventory and requires existing balances", () => {
  assert.match(posScript, /const stockSeedMovements = \[\]; \/\/ retained for backwards-compatible artifact schema; no stock seeding is performed/);
  assert.match(posScript, /do not seed or adjust inventory for acceptance/);
  assert.match(posScript, /rawBeforeProduction\[ingredient\.inventory_item_id\] >= ingredient\.quantity_per_yield/);
  assert.doesNotMatch(posScript, /call\(["']erp-stock-movement["']/);
  assert.doesNotMatch(posScript, /movement_id: seeded\.movement_id|cleanup_stock_compensations/);
  assert.match(posScript, /productionBatchId = batchCreated\.batch\?\.id/);
});


test("Cashier POS E6 relies on tenant-scoped membership permissions, not global profile grants", () => {
  const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
  assert.ok(edge.includes("resolveTenantScopedPermissions(memberships)"));
  assert.ok(posScript.includes('assert.deepEqual(membershipRows[0].permissions, ["pos"]'));
  assert.ok(posScript.includes("Global admin_profiles.permissions must not grant tenant access"));
  assert.ok(posScript.includes("assert.deepEqual(profileRows[0].permissions, [])"));
});
