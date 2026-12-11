import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const migration = await readFile(new URL("../../supabase/migrations/20261211002331_hr_job_position_head_office_onboarding.sql", import.meta.url), "utf8");

test("IT remains Auth-only and is excluded from HR employee onboarding", () => {
  assert.match(migration, /IT remains an Auth-only identity/);
  assert.doesNotMatch(migration, /'it_support'|insert into public\.job_positions/i);
  assert.match(migration, /never create its tenant membership, branch assignment/);
});

test("HR onboarding confines Head Office and branch positions to the correct branch class", () => {
  assert.match(migration, /v_position\.is_head_office and v_branch\.code<>'DLC-HQ'/);
  assert.match(migration, /not v_position\.is_head_office and v_branch\.code='DLC-HQ'/);
  assert.match(migration, /HR_ONBOARD_POSITION_BRANCH_SCOPE_MISMATCH/);
});

test("Finance Controller receives the dedicated Finance membership role", () => {
  assert.match(migration, /when 'finance_controller' then 'finance'/);
  assert.match(migration, /permissions=v_permissions/);
  assert.match(migration, /true,v_permissions,now\(\),now\(\)/);
});

test("onboarding RPC remains service-role-only and preserves atomic audit", () => {
  assert.match(migration, /coalesce\(auth\.jwt\(\)->>'role',''\)<>'service_role'/);
  assert.match(migration, /pg_advisory_xact_lock/);
  assert.match(migration, /hr_employee_lifecycle_events/);
  assert.match(migration, /admin_audit_logs/);
  assert.match(migration, /revoke all on function public\.hr_onboard_employee_atomic[\s\S]*from public,anon,authenticated/);
  assert.match(migration, /grant execute on function public\.hr_onboard_employee_atomic[\s\S]*to service_role/);
});
