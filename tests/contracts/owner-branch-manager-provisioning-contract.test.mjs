import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync("supabase/migrations/20261210140511_owner_audited_existing_branch_manager_provisioning.sql", "utf8");
const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const ui = readFileSync("erp.html", "utf8");

test("existing Branch Manager provisioning is atomic, Owner-guarded, least-privilege and audited", () => {
  assert.match(migration, /security definer/i);
  assert.match(migration, /auth\.jwt\(\)\s*->>\s*'role'\s*\)\s+is distinct from\s+'service_role'/i);
  assert.match(migration, /raw_app_meta_data\s*->\s*'platform_owner'\s*=\s*'true'::jsonb/i);
  assert.match(migration, /role\s*=\s*'branch_worker'/i);
  assert.match(migration, /'branch_manager'/i);
  assert.match(migration, /v_position\.default_permissions\s*\?\s*'finance'/i);
  assert.match(migration, /branch_inventory bi[\s\S]*?bi\.on_hand\s*>\s*0/i);
  assert.match(migration, /insert into public\.admin_profiles[\s\S]*?insert into public\.tenant_memberships[\s\S]*?insert into public\.branch_assignments[\s\S]*?insert into public\.admin_audit_logs/i);
  assert.match(migration, /'before'[\s\S]*?'after'/i);
  assert.match(migration, /revoke all on function[\s\S]*?from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function[\s\S]*?to service_role/i);
  assert.match(migration, /existing_target_operational_state_conflicts_with_provisioning/i);
  assert.match(migration, /target_must_be_unprovisioned_for_atomic_branch_manager_setup/i);
  assert.match(migration, /v_membership_count\s*=\s*1[\s\S]*?v_assignment_count\s*=\s*1/i);
});

test("Edge provisioning requires authenticated Platform Owner and an existing eligible Auth user", () => {
  const start = edge.indexOf('if (action === "admin-provision-existing-branch-manager")');
  const end = edge.indexOf('if (action === "admin-create-staff")', start);
  assert.ok(start >= 0 && end > start);
  const handler = edge.slice(start, end);
  assert.match(handler, /if \(!isPlatformOwner\)/);
  assert.match(handler, /admin\.auth\.admin\.getUserById/);
  assert.match(handler, /dlice_provision_existing_branch_manager_audited/);
  assert.doesNotMatch(handler, /createUser|deleteUser|updateUserById/);
});

test("Owner ERP panel exposes the audited provisioning workflow", () => {
  assert.match(ui, /branchManagerProvisionForm/);
  assert.match(ui, /admin-provision-existing-branch-manager/);
  assert.match(ui, /branchManagerProvisionBranch/);
  assert.match(ui, /loadAssignments\(\)/);
});
