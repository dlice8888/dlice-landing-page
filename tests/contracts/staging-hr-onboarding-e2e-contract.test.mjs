import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(new URL("../../.github/workflows/staging-hr-onboarding-e2e.yml", import.meta.url), "utf8");
const script = readFileSync(new URL("../staging/hr-onboarding-positive.mjs", import.meta.url), "utf8");

test("HR staging E2E is manual, staging-only, and requires explicit mutation confirmation", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_staging_mutations:[\s\S]*?default: false/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /inputs\.confirm_staging_mutations == true/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_CASHIER_USER_ID/);
});

test("HR E2E derives the active branch and Cashier position from STAGING_CASHIER", () => {
  assert.match(script, /STAGING_CASHIER_USER_ID/);
  assert.match(script, /cashierProfiles/);
  assert.match(script, /cashierMemberships/);
  assert.match(script, /cashierAssignments/);
  assert.match(script, /branch_assignments/);
  assert.match(script, /job_positions/);
  assert.match(script, /role === "cashier"/);
  assert.match(script, /branch_worker/);
  assert.match(script, /erp-hr-onboard-employee/);
  assert.doesNotMatch(script, /STAGING_HR_TEST_BRANCH_ID|STAGING_HR_TEST_POSITION_ID/);
});

test("HR E2E never writes credentials to artifacts and uses one idempotency key for safe retries", () => {
  assert.match(script, /idempotency_key: idempotencyKey/);
  assert.match(script, /\[502, 503, 504\]/);
  assert.match(script, /employee_user_id/);
  assert.doesNotMatch(script, /writeFile\([^\n]*(password|serviceKey|accessToken)/i);
  assert.doesNotMatch(workflow, /echo .*STAGING_OWNER_PASSWORD/);
});
