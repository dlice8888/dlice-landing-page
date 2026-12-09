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
  assert.match(workflow, /STAGING_OWNER_USERNAME/);
  assert.match(workflow, /STAGING_OWNER_PASSWORD/);
});

test("HR E2E authenticates as Platform Owner and provisions only the QA-DLICE-A cashier fixture", () => {
  assert.match(script, /admin-login/);
  assert.match(script, /erp-hr-onboard-employee/);
  assert.match(script, /QA-DLICE-A/);
  assert.match(script, /hr_employee_records/);
  assert.match(script, /tenant_memberships/);
  assert.match(script, /branch_assignments/);
  assert.match(script, /hr_employee_lifecycle_events/);
  assert.match(script, /hr\.employee\.onboarded/);
});

test("HR E2E never writes credentials to artifacts and uses one idempotency key for safe retries", () => {
  assert.match(script, /idempotency_key: idempotencyKey/);
  assert.match(script, /\[502, 503, 504\]/);
  assert.match(script, /employee_user_id/);
  assert.doesNotMatch(script, /writeFile\([^\n]*(password|serviceKey|accessToken)/i);
  assert.doesNotMatch(workflow, /echo .*STAGING_OWNER_PASSWORD/);
});
