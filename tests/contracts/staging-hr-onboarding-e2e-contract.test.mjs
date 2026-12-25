import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const script = readFileSync(new URL("../staging/hr-onboarding-positive.mjs", import.meta.url), "utf8");

test("inlined HR staging E6 is manual on staging and marker-gated on the exact QA candidate branch", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /confirm_staging_mutations:[\s\S]*?default: false/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /inputs\.confirm_staging_mutations == true/);
  assert.match(workflow, /refs\/heads\/chore\/staging-role-account-identifiers/);
  assert.match(workflow, /\[run-hr-onboarding-e2e\]/);
  assert.match(workflow, /\[confirm_staging_mutations=true\]/);
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /timeout-minutes: 30/);
  assert.match(workflow, /name: Upload sanitized HR E2E evidence/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
  assert.match(workflow, /STAGING_OWNER_USER_ID/);
  assert.match(workflow, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(workflow, /kds-pos-stock-positive\.mjs/);
});

test("HR E2E derives the active branch from Branch Manager and provisions a new Cashier position", () => {
  assert.match(script, /STAGING_BRANCH_MANAGER_USER_ID/);
  assert.match(script, /managerProfiles/);
  assert.match(script, /managerMemberships/);
  assert.match(script, /managerAssignments/);
  assert.match(script, /cashierPositions/);
  assert.match(script, /code=eq\.cashier/);
  assert.match(script, /role === "branch_manager"/);
  assert.match(script, /branch_worker/);
  assert.match(script, /default_permissions/);
  assert.match(script, /erp-hr-onboard-employee/);
  assert.match(script, /appendFile\(process\.env\.GITHUB_ENV/);
  assert.match(script, /STAGING_CASHIER_USER_ID=/);
  assert.doesNotMatch(script, /STAGING_HR_TEST_BRANCH_ID|STAGING_HR_TEST_POSITION_ID/);
});

test("HR E2E authenticates Platform Owner with a short-lived passwordless session", () => {
  assert.match(script, /tokenForExistingUser/);
  assert.match(script, /revokeLocalSession/);
  assert.match(script, /auth\/v1\/user/);
  assert.doesNotMatch(script, /STAGING_OWNER_USERNAME|STAGING_OWNER_PASSWORD|admin-login/);
});

test("HR E2E never writes credentials to artifacts and uses one idempotency key for safe retries", () => {
  assert.match(script, /idempotency_key: idempotencyKey/);
  assert.match(script, /\[502, 503, 504\]/);
  assert.match(script, /employee_user_id/);
  assert.doesNotMatch(script, /writeFile\([^\n]*(password|serviceKey|accessToken)/i);
  assert.doesNotMatch(workflow, /echo .*STAGING_OWNER_PASSWORD/);
  assert.ok(!workflow.includes('uses: ./.github/workflows/staging-hr-onboarding-e2e.yml'));
});
