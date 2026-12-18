import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const script = await readFile("tests/staging/provision-qa-finance-controller.mjs", "utf8");
const workflow = await readFile(".github/workflows/staging-qa-finance-controller-provisioning.yml", "utf8");
const migration = await readFile("supabase/migrations/20261218125450_hr_onboard_finance_controller_atomic.sql", "utf8");

test("provisioning is Staging-only and requires role-specific confirmation", () => {
  assert.match(workflow, /workflow_dispatch:/);
  assert.match(workflow, /inputs\.confirm_qa_finance_controller_provisioning == true/);
  assert.match(workflow, /github\.ref == 'refs\/heads\/staging'/);
  assert.ok(workflow.includes("refs/heads/ops/hr-head-office-onboarding"));
  assert.ok(workflow.includes("[run-finance-controller-provisioning]"));
  assert.ok(workflow.includes("[confirm_qa_finance_controller_provisioning=true]"));
  assert.ok(workflow.includes("[confirm_staging_mutations=true]"));
  assert.match(workflow, /environment: staging/);
  assert.match(workflow, /https:\/\/higoadrzxnhzbbwhdbmh\.supabase\.co/);
});

test("provisioning verifies confirmed Auth identity, Platform Owner actor and cross-tenant isolation", () => {
  assert.match(script, /email_confirmed_at/);
  assert.match(script, /app_metadata\?\.platform_owner !== true/);
  assert.match(script, /app_metadata\?\.platform_owner === true/);
  assert.match(script, /hr_onboard_finance_controller_atomic/);
  assert.doesNotMatch(script, /rpc\/hr_onboard_employee_atomic/);
  assert.match(script, /qa_finance_identity_has_conflicting_or_cross_tenant_state/);
});

test("provisioning reconciles exact role scope and idempotent lifecycle", () => {
  assert.match(script, /idempotencyKey/);
  assert.match(script, /hr_atomic_onboarding_idempotent_replay_not_confirmed/);
  assert.match(script, /qa_finance_onboarding_reconciliation_failed/);
  assert.match(script, /qa_finance_audit_event_reconciliation_failed/);
  assert.match(script, /admin_audit_logs/);
  assert.match(script, /hr_employee_lifecycle_events/);
});

test("Finance Controller RPC is invoker-only and restricted to DLC-HQ finance scope", () => {
  assert.match(migration, /security invoker/i);
  assert.match(migration, /set search_path = ''/i);
  assert.match(migration, /slug = 'dlice-default'/i);
  assert.match(migration, /code = 'DLC-HQ'/i);
  assert.match(migration, /code = 'finance_controller'/i);
  assert.match(migration, /\["finance","reports","audit"\]/);
  assert.match(migration, /hr_finance_onboard_hq_finance_controller_already_assigned/);
  assert.match(migration, /revoke all on function[\s\S]*from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function[\s\S]*to service_role/i);
});

test("source contains no credential literal or Production endpoint", () => {
  assert.doesNotMatch(script, /eyJ[A-Za-z0-9_-]{20,}\./);
  assert.doesNotMatch(script, /prod(uction)?\.supabase\.co/i);
});
