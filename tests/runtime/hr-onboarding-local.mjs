import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import { isServiceRoleKey } from "./supabase-api-key.mjs";

const projectDir = process.env.LOCAL_SUPABASE_PROJECT_DIR;
if (!projectDir || process.env.LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes") {
  console.error(JSON.stringify({ probe: "LOCAL_HR_ONBOARDING", status: "BLOCKED", reason: "disposable_local_stack_confirmation_required", secretsPrinted: false }));
  process.exit(2);
}

const statusOutput = execFileSync("npx", ["--yes", "supabase@2.122.0", "status", "-o", "env"], { cwd: projectDir, encoding: "utf8" });
const local = Object.fromEntries(statusOutput.split(/\r?\n/).flatMap((line) => {
  const match = line.match(/^([A-Z0-9_]+)=(.*)$/);
  return match ? [[match[1], match[2].replace(/^"|"$/g, "")]] : [];
}));
const api = local.API_URL.replace(/\/$/, "");
const rest = local.REST_URL.replace(/\/$/, "");
assert.ok(["127.0.0.1", "localhost", "::1"].includes(new URL(api).hostname), "HR runtime probe requires loopback Supabase");
assert.ok(local.ANON_KEY && isServiceRoleKey(local.SERVICE_ROLE_KEY), "HR runtime probe requires valid local Supabase credentials");

const serviceHeaders = {
  apikey: local.SERVICE_ROLE_KEY,
  authorization: `Bearer ${local.SERVICE_ROLE_KEY}`,
  "content-type": "application/json",
};

async function requestJson(url, options = {}) {
  const response = await fetch(url, options);
  const text = await response.text();
  let body = null;
  try { body = text ? JSON.parse(text) : null; } catch { body = null; }
  return { response, body, text };
}

async function postAuthUser(user) {
  const { response, body } = await requestJson(`${api}/auth/v1/admin/users`, {
    method: "POST",
    headers: serviceHeaders,
    body: JSON.stringify(user),
  });
  assert.ok(response.ok && body?.id === user.id, `local Auth fixture creation failed: HTTP ${response.status}`);
}

async function insertFixture(table, row) {
  const { response, body } = await requestJson(`${rest}/${table}`, {
    method: "POST",
    headers: { ...serviceHeaders, Prefer: "return=representation" },
    body: JSON.stringify(row),
  });
  assert.ok(response.ok, `local HR fixture insert failed for ${table}: HTTP ${response.status} ${JSON.stringify(body)}`);
  return body;
}

async function getRows(table, query) {
  const { response, body } = await requestJson(`${rest}/${table}?${query}`, { headers: serviceHeaders });
  assert.ok(response.ok && Array.isArray(body), `local HR evidence read failed for ${table}: HTTP ${response.status}`);
  return body;
}

async function rpc(name, args) {
  const { response, body } = await requestJson(`${rest}/rpc/${name}`, {
    method: "POST",
    headers: serviceHeaders,
    body: JSON.stringify(args),
  });
  assert.ok(response.ok, `local HR RPC ${name} failed: HTTP ${response.status} ${JSON.stringify(body)}`);
  return body;
}

const suffix = randomUUID().replaceAll("-", "").slice(0, 12);
const ownerId = randomUUID();
const tenantId = randomUUID();
const branchId = randomUUID();
const employeeId = randomUUID();
const ownerUsername = `hrowner${suffix}`;
const ownerEmail = `${ownerUsername}@accounts.dlice.internal`;
const employeeUsername = `hrcashier${suffix}`;
const employeeEmail = `${employeeUsername}@accounts.dlice.internal`;
const idempotencyKey = `hr-local-${suffix}`;
const hiredOn = new Date().toISOString().slice(0, 10);
const employeeNumber = `HR-LOCAL-${suffix.toUpperCase()}`;

await postAuthUser({
  id: ownerId,
  email: ownerEmail,
  password: `${randomUUID()}Aa1!`,
  email_confirm: true,
  app_metadata: { platform_owner: true },
  user_metadata: { username: ownerUsername },
});
await postAuthUser({
  id: employeeId,
  email: employeeEmail,
  password: `${randomUUID()}Bb2!`,
  email_confirm: true,
  app_metadata: { platform_owner: false },
  user_metadata: { username: employeeUsername, hr_onboarding_idempotency_key: idempotencyKey },
});

await insertFixture("tenants", {
  id: tenantId,
  slug: `hr-local-${suffix}`,
  legal_name: `HR Local E2E ${suffix}`,
  status: "trial",
  plan_code: "qa",
  account_type: "standard",
});
await insertFixture("branches", {
  id: branchId,
  tenant_id: tenantId,
  code: `HR-${suffix.toUpperCase()}`,
  name: `HR Local E2E ${suffix}`,
  status: "active",
  timezone: "Asia/Jakarta",
  accepts_online_orders: false,
  pickup_enabled: true,
  delivery_enabled: false,
});

const ownerBootstrap = await rpc("dlice_bootstrap_initial_owner", {
  p_user_id: ownerId,
  p_username: ownerUsername,
});
assert.equal(ownerBootstrap?.ok, true, "service_role must bootstrap a platform Owner using only the granted Auth columns");

const positions = await getRows("job_positions", "code=eq.cashier&is_active=eq.true&select=id,code,is_head_office,default_permissions");
assert.equal(positions.length, 1, "exactly one active Cashier job position is required");
assert.equal(positions[0].is_head_office, false);
assert.deepEqual(positions[0].default_permissions, ["pos"]);

const args = {
  p_tenant_id: tenantId,
  p_branch_id: branchId,
  p_actor_user_id: ownerId,
  p_employee_user_id: employeeId,
  p_username: employeeUsername,
  p_display_name: "HR Local E2E Cashier",
  p_employee_number: employeeNumber,
  p_job_position_id: positions[0].id,
  p_hired_on: hiredOn,
  p_idempotency_key: idempotencyKey,
};
const first = await rpc("hr_onboard_employee_atomic", args);
assert.equal(first?.ok, true);
assert.equal(first?.replayed, false);
assert.equal(first?.membership_role, "cashier");
assert.deepEqual(first?.permissions, ["pos"]);

const replay = await rpc("hr_onboard_employee_atomic", args);
assert.equal(replay?.ok, true);
assert.equal(replay?.replayed, true);
assert.equal(replay?.employee_id, first.employee_id);
assert.equal(replay?.event_id, first.event_id);

const [profiles, memberships, assignments, employees, events, audits] = await Promise.all([
  getRows("admin_profiles", `user_id=eq.${employeeId}&select=user_id,role,is_active,permissions`),
  getRows("tenant_memberships", `tenant_id=eq.${tenantId}&user_id=eq.${employeeId}&select=tenant_id,user_id,role,permissions,status`),
  getRows("branch_assignments", `branch_id=eq.${branchId}&user_id=eq.${employeeId}&select=branch_id,user_id,job_position_id,employment_status`),
  getRows("hr_employee_records", `tenant_id=eq.${tenantId}&employee_user_id=eq.${employeeId}&select=id,employee_number,employment_status,job_position_id,primary_branch_id`),
  getRows("hr_employee_lifecycle_events", `tenant_id=eq.${tenantId}&employee_user_id=eq.${employeeId}&event_type=eq.hire&select=id,idempotency_key,event_type`),
  getRows("admin_audit_logs", `actor_user_id=eq.${ownerId}&action=eq.hr.employee.onboarded&entity_type=eq.hr_employee_records&entity_id=eq.${employees[0].id}&select=id,action`),
]);
assert.equal(profiles.length, 1);
assert.equal(profiles[0].role, "branch_worker");
assert.equal(profiles[0].is_active, true);
assert.deepEqual(profiles[0].permissions, []);
assert.equal(memberships.length, 1);
assert.equal(memberships[0].role, "cashier");
assert.equal(memberships[0].status, "active");
assert.deepEqual(memberships[0].permissions, ["pos"]);
assert.equal(assignments.length, 1);
assert.equal(assignments[0].employment_status, "active");
assert.equal(assignments[0].job_position_id, positions[0].id);
assert.equal(employees.length, 1);
assert.equal(employees[0].employee_number, employeeNumber);
assert.equal(employees[0].employment_status, "active");
assert.equal(employees[0].job_position_id, positions[0].id);
assert.equal(employees[0].primary_branch_id, branchId);
assert.equal(events.length, 1);
assert.equal(events[0].idempotency_key, idempotencyKey);
assert.equal(audits.length, 1);

const authLookup = await rpc("hr_find_employee_auth_identity", {
  p_email: employeeEmail,
  p_username: employeeUsername,
  p_idempotency_key: idempotencyKey,
});
assert.equal(authLookup, employeeId, "service_role must resolve the confirmed Auth identity using only granted metadata columns");

// Exercise the separate head-office onboarding path; branch HR onboarding must
// continue rejecting is_head_office positions.
const defaultTenants = await getRows("tenants", "slug=eq.dlice-default&select=id,slug,status,account_type");
assert.equal(defaultTenants.length, 1, "the canonical dlice-default tenant is required");
assert.equal(defaultTenants[0].account_type, "standard");
assert.ok(["active", "trial"].includes(defaultTenants[0].status));
const defaultTenantId = defaultTenants[0].id;
let hqBranches = await getRows("branches", `tenant_id=eq.${defaultTenantId}&code=eq.DLC-HQ&select=id,tenant_id,code,status`);
if (hqBranches.length === 0) {
  hqBranches = await insertFixture("branches", {
    id: randomUUID(),
    tenant_id: defaultTenantId,
    code: "DLC-HQ",
    name: "D'Lice Local HQ",
    status: "active",
    timezone: "Asia/Jakarta",
    accepts_online_orders: false,
    pickup_enabled: false,
    delivery_enabled: false,
  });
}
assert.equal(hqBranches.length, 1, "exactly one canonical HQ branch is required");
assert.equal(hqBranches[0].status, "active");
const financePositions = await getRows("job_positions", "code=eq.finance_controller&is_active=eq.true&select=id,code,is_active,is_head_office,default_permissions");
assert.equal(financePositions.length, 1);
assert.equal(financePositions[0].is_head_office, true);
assert.deepEqual(financePositions[0].default_permissions, ["finance", "reports", "audit"]);

const financeUserId = randomUUID();
const financeUsername = `hrfinance${suffix}`;
const financeEmail = `${financeUsername}@accounts.dlice.internal`;
const financeIdempotencyKey = `hr-fin-local-${suffix}`;
const financeEmployeeNumber = `HR-FIN-LOCAL-${suffix.toUpperCase()}`;
await postAuthUser({
  id: financeUserId,
  email: financeEmail,
  password: `${randomUUID()}Cc3!`,
  email_confirm: true,
  app_metadata: { platform_owner: false },
  user_metadata: { username: financeUsername, hr_onboarding_idempotency_key: financeIdempotencyKey },
});
const financeArgs = {
  p_tenant_id: defaultTenantId,
  p_branch_id: hqBranches[0].id,
  p_actor_user_id: ownerId,
  p_employee_user_id: financeUserId,
  p_username: financeUsername,
  p_display_name: "HR Local E2E Finance Controller",
  p_employee_number: financeEmployeeNumber,
  p_job_position_id: financePositions[0].id,
  p_hired_on: hiredOn,
  p_idempotency_key: financeIdempotencyKey,
};
const financeFirst = await rpc("hr_onboard_finance_controller_atomic", financeArgs);
assert.equal(financeFirst?.ok, true);
assert.equal(financeFirst?.replayed, false);
assert.equal(financeFirst?.membership_role, "finance");
assert.deepEqual(financeFirst?.permissions, ["finance", "reports", "audit"]);
const financeReplay = await rpc("hr_onboard_finance_controller_atomic", financeArgs);
assert.equal(financeReplay?.ok, true);
assert.equal(financeReplay?.replayed, true);
assert.equal(financeReplay?.employee_id, financeFirst.employee_id);
assert.equal(financeReplay?.event_id, financeFirst.event_id);

const [financeProfiles, financeMemberships, financeAssignments, financeEmployees, financeEvents, financeAudits] = await Promise.all([
  getRows("admin_profiles", `user_id=eq.${financeUserId}&select=user_id,role,is_active,permissions`),
  getRows("tenant_memberships", `tenant_id=eq.${defaultTenantId}&user_id=eq.${financeUserId}&select=tenant_id,user_id,role,permissions,status`),
  getRows("branch_assignments", `branch_id=eq.${hqBranches[0].id}&user_id=eq.${financeUserId}&select=branch_id,user_id,job_position_id,employment_status`),
  getRows("hr_employee_records", `tenant_id=eq.${defaultTenantId}&employee_user_id=eq.${financeUserId}&select=id,employee_number,employment_status,job_position_id,primary_branch_id`),
  getRows("hr_employee_lifecycle_events", `tenant_id=eq.${defaultTenantId}&employee_user_id=eq.${financeUserId}&event_type=eq.hire&select=id,idempotency_key,event_type`),
  getRows("admin_audit_logs", `actor_user_id=eq.${ownerId}&action=eq.hr.employee.onboarded&entity_type=eq.hr_employee_records&select=id,action`),
]);
assert.equal(financeProfiles.length, 1);
assert.equal(financeProfiles[0].role, "branch_worker");
assert.equal(financeProfiles[0].is_active, true);
assert.deepEqual(financeProfiles[0].permissions, ["finance", "reports", "audit"]);
assert.equal(financeMemberships.length, 1);
assert.equal(financeMemberships[0].role, "finance");
assert.equal(financeMemberships[0].status, "active");
assert.deepEqual(financeMemberships[0].permissions, ["finance", "reports", "audit"]);
assert.equal(financeAssignments.length, 1);
assert.equal(financeAssignments[0].employment_status, "active");
assert.equal(financeAssignments[0].job_position_id, financePositions[0].id);
assert.equal(financeEmployees.length, 1);
assert.equal(financeEmployees[0].employee_number, financeEmployeeNumber);
assert.equal(financeEmployees[0].employment_status, "active");
assert.equal(financeEmployees[0].job_position_id, financePositions[0].id);
assert.equal(financeEmployees[0].primary_branch_id, hqBranches[0].id);
assert.equal(financeEvents.length, 1);
assert.equal(financeEvents[0].idempotency_key, financeIdempotencyKey);
assert.equal(financeAudits.length, 2, "Owner should have one audit event per onboarding transaction");

const financeAuthLookup = await rpc("hr_find_employee_auth_identity", {
  p_email: financeEmail,
  p_username: financeUsername,
  p_idempotency_key: financeIdempotencyKey,
});
assert.equal(financeAuthLookup, financeUserId);

console.log(JSON.stringify({
  probe: "LOCAL_HR_ONBOARDING",
  status: "PASS",
  owner_bootstrap: "PASS",
  auth_identity_lookup: "PASS",
  hr_onboarding: "PASS",
  idempotent_replay: "PASS",
  tenant_membership_role: memberships[0].role,
  permission_scope: memberships[0].permissions,
  branch_assignment_count: assignments.length,
  employee_record_count: employees.length,
  lifecycle_event_count: events.length,
  audit_event_count: audits.length,
  finance_controller_onboarding: "PASS",
  finance_controller_idempotent_replay: "PASS",
  finance_membership_role: financeMemberships[0].role,
  finance_permissions: financeMemberships[0].permissions,
  finance_employee_record_count: financeEmployees.length,
  finance_lifecycle_event_count: financeEvents.length,
  secretsPrinted: false,
}));
