import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const migration = await readFile(
  new URL("supabase/migrations/20261205150000_audited_branch_manager_sales_admin_activation.sql", root),
  "utf8",
);
const repair = await readFile(
  new URL("scripts/qa/repair-tenant-isolation-b-fixture.mjs", root),
  "utf8",
);

test("profile activation RPC is owner-audited, tenant-bound, and limited to an existing branch manager", () => {
  const functionStart = migration.indexOf(
    "create or replace function public.dlice_activate_branch_manager_sales_admin_audited",
  );
  const functionEnd = migration.indexOf("$function$;", functionStart);
  const body = migration.slice(functionStart, functionEnd);

  assert.ok(functionStart >= 0);
  assert.match(body, /auth\.jwt\(\)\s*->>\s*'role'.*service_role/i);
  assert.match(body, /v_actor_role\s*<>\s*'owner'[\s\S]*?v_actor_active\s+is\s+not\s+true[\s\S]*?v_actor_platform_owner\s+is\s+distinct\s+from\s+'true'::jsonb/);
  assert.match(body, /confirmed_at/);
  assert.match(body, /v_branch_code\s*<>\s*'QA-TENANT-B'/);
  assert.match(body, /status\s*=\s*'active'[\s\S]*?role\s*=\s*'branch_manager'/);
  assert.match(body, /jp\.code\s*=\s*'branch_manager'/);
  assert.match(body, /join public\.job_positions/);
  assert.match(body, /update public\.admin_profiles[\s\S]*?set role\s*=\s*'sales_admin',\s*is_active\s*=\s*true/i);
  assert.match(body, /insert into public\.admin_audit_logs[\s\S]*?previous_role[\s\S]*?previous_is_active/);
  assert.doesNotMatch(body, /update public\.admin_profiles[\s\S]*?set[^;]*\bpermissions\b/i);
  assert.match(migration, /revoke all on function public\.dlice_activate_branch_manager_sales_admin_audited[\s\S]*?from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function public\.dlice_activate_branch_manager_sales_admin_audited[\s\S]*?to service_role/i);
});

test("fixture repair activates the existing profile only after safe identity and branch preflight", () => {
  const rpcPreflight = repair.indexOf("await verifyProfileActivationRpcAvailable();");
  const assignmentRpc = repair.indexOf('request("/rest/v1/rpc/dlice_save_branch_assignment_audited"');
  const profileRpc = repair.indexOf('request("/rest/v1/rpc/dlice_activate_branch_manager_sales_admin_audited"');
  const permissionsRpc = repair.indexOf('request("/rest/v1/rpc/dlice_set_tenant_member_permissions_audited"');

  assert.ok(rpcPreflight >= 0 && rpcPreflight < assignmentRpc);
  assert.ok(permissionsRpc > assignmentRpc);
  assert.ok(profileRpc > permissionsRpc);
  assert.match(repair, /audited_profile_activation_rpc_not_deployed/);
  assert.match(repair, /target_profile_must_be_existing_non_owner/);
  assert.match(repair, /profileB\.is_active === true \|\| permissionSetsMatch/);
  assert.match(repair, /profileChangeAudited/);
  assert.match(repair, /activate_branch_manager_sales_admin/);
  assert.match(repair, /admin_profiles/);
  assert.doesNotMatch(repair, /\.from\(["']admin_profiles["']\)\.update/);
  assert.doesNotMatch(repair, /updateUserById|createUser/);
});
