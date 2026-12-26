import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const script = readFileSync(new URL("../staging/hr-onboarding-positive.mjs", import.meta.url), "utf8");

test("inlined HR staging E6 is manual-only on trusted Staging after every prerequisite passes", () => {
  assert.ok(workflow.slice(0, workflow.indexOf("permissions:")).includes("workflow_dispatch:"));
  const lines = workflow.split("\n");
  const start = lines.findIndex((line) => line === "  authenticated-e6:");
  let end = start + 1;
  while (end < lines.length && !/^  [A-Za-z0-9_-]+:\s*$/.test(lines[end])) end += 1;
  assert.ok(start >= 0 && end > start, "authenticated-e6 job must exist");
  const hrJob = lines.slice(start, end).join("\n");
  for (const guard of [
    "github.ref == 'refs/heads/staging'",
    "github.event_name == 'workflow_dispatch'",
    "inputs.confirm_staging_mutations == true",
    "environment: staging",
    "timeout-minutes: 30",
    "name: Upload sanitized HR E2E evidence",
    "https://higoadrzxnhzbbwhdbmh.supabase.co",
    "STAGING_OWNER_USER_ID",
    "STAGING_BRANCH_MANAGER_USER_ID",
    "kds-pos-stock-positive.mjs",
  ]) assert.ok(hrJob.includes(guard), "missing HR E6 guard/evidence: " + guard);
  for (const forbidden of [
    "refs/heads/chore/",
    "head_commit.message",
    "[run-hr-onboarding-e2e]",
    "[confirm_staging_mutations=true]",
  ]) assert.ok(!hrJob.includes(forbidden), "legacy candidate mutation bypass remains: " + forbidden);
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
