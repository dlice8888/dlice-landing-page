import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const script = await readFile("tests/staging/provision-qa-finance-controller.mjs", "utf8");
const workflow = await readFile(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");
test("provisioning is Staging-only and requires explicit confirmation", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /qa-finance-controller-provisioning:/);
  assert.match(workflow, /run: node tests\/staging\/provision-qa-finance-controller\.mjs/);
  assert.match(workflow, /inputs\.confirm_qa_finance_controller_provisioning == true/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
});
test("provisioning verifies identity, Owner actor and cross-tenant isolation", () => {
  assert.match(script, /email_confirmed_at/);
  assert.match(script, /app_metadata\?\.platform_owner !== true/);
  assert.match(script, /app_metadata\?\.platform_owner === true/);
  assert.match(script, /hr_onboard_employee_atomic/);
  assert.match(script, /qa_finance_identity_has_conflicting_or_cross_tenant_state/);
});
test("provisioning reconciles profile, membership, assignment, HR and audit records", () => {
  assert.match(script, /idempotencyKey/);
  assert.match(script, /qa_finance_onboarding_reconciliation_failed/);
  assert.match(script, /qa_finance_audit_event_reconciliation_failed/);
  assert.match(script, /admin_audit_logs/);
  assert.match(script, /hr_employee_lifecycle_events/);
  assert.match(script, /select: "id,tenant_id,employee_user_id,employee_number,display_name_snapshot,primary_branch_id,job_position_id,employment_status"/);
});
test("Finance permissions remain tenant-scoped, never global profile permissions", () => {
  assert.match(script, /priorProfiles\[0\]\.permissions\.length === 0/);
  assert.match(script, /profile\[0\]\.permissions\.length === 0/);
  assert.match(script, /priorMemberships\[0\]\.permissions\.includes\(p\)/);
  assert.match(script, /memberships\[0\]\.permissions\.includes\(permission\)/);
});

test("source contains no credential literal or Production endpoint", () => {
  assert.doesNotMatch(script, /eyJ[A-Za-z0-9_-]{20,}\./);
  assert.doesNotMatch(script, /prod(uction)?\.supabase\.co/i);
});
