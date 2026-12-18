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
const ownerProfiles = await getRows("admin_profiles", "role=eq.owner&select=user_id,username,is_active");
let ownerId;
let ownerUsername;
let validOwner = null;
const activeOwnerProfiles = ownerProfiles.filter((row) => row.is_active === true).sort((a, b) => String(a.user_id).localeCompare(String(b.user_id)));
const missingAuthOwnerProfiles = [];
const incompleteAuthOwnerProfiles = [];
const invalidAuthOwnerProfiles = [];
let ownerBootstrapStatus = "REUSED_EXISTING_OWNER_PROFILE";
for (const profile of activeOwnerProfiles) {
  if (!profile.user_id) {
    invalidAuthOwnerProfiles.push({ user_id: null, reason: "active_owner_profile_missing_user_id" });
    continue;
  }
  const { response, body } = await requestJson(`${api}/auth/v1/admin/users/${profile.user_id}`, { headers: serviceHeaders });
  if (response.ok && body?.id === profile.user_id && body.app_metadata?.platform_owner === true) {
    validOwner = profile;
    break;
  }
  if (response.status === 404) {
    missingAuthOwnerProfiles.push(profile);
  } else if (response.ok && body?.id === profile.user_id
    && !Object.prototype.hasOwnProperty.call(body.app_metadata ?? {}, "platform_owner")) {
    // A pre-existing active Owner profile may be present in a fresh local replay
    // without the hardened app_metadata claim. Keep this repair restricted to
    // exactly one Owner profile and this loopback-only disposable Auth instance.
    incompleteAuthOwnerProfiles.push({ profile, user: body });
  } else {
    invalidAuthOwnerProfiles.push({ user_id: profile.user_id, status: response.status, reason: "auth_identity_or_platform_owner_claim_invalid" });
  }
}
if (validOwner) {
  ownerId = validOwner.user_id;
  ownerUsername = validOwner.username || "existing-platform-owner";
} else if (ownerProfiles.length === 0) {
  ownerId = randomUUID();
  ownerUsername = `hrowner${suffix}`;
  const ownerEmail = `${ownerUsername}@accounts.dlice.internal`;
  await postAuthUser({
    id: ownerId,
    email: ownerEmail,
    password: `${randomUUID()}Aa1!`,
    email_confirm: true,
    app_metadata: { platform_owner: true },
    user_metadata: { username: ownerUsername },
  });
} else if (activeOwnerProfiles.length === 1 && missingAuthOwnerProfiles.length === 1 && invalidAuthOwnerProfiles.length === 0) {
  // Reconcile the Auth identity for the exact existing Owner profile row. This does not
  // create another admin_profiles Owner row or promote an existing non-Owner Auth user.
  const existingOwnerProfile = missingAuthOwnerProfiles[0];
  ownerId = existingOwnerProfile.user_id;
  ownerUsername = existingOwnerProfile.username || `hrowner${ownerId.replaceAll("-", "").slice(0, 12)}`;
  const ownerEmail = `${ownerUsername}@accounts.dlice.internal`;
  await postAuthUser({
    id: ownerId,
    email: ownerEmail,
    password: `${randomUUID()}Aa1!`,
    email_confirm: true,
    app_metadata: { platform_owner: true },
    user_metadata: { username: ownerUsername },
  });
  const { response, body } = await requestJson(`${api}/auth/v1/admin/users/${ownerId}`, { headers: serviceHeaders });
  assert.ok(response.ok && body?.id === ownerId && body.app_metadata?.platform_owner === true,
    "local Auth identity must reconcile to the existing Owner profile UUID and boolean platform_owner claim");
} else if (ownerProfiles.length === 1 && activeOwnerProfiles.length === 1
  && incompleteAuthOwnerProfiles.length === 1
  && missingAuthOwnerProfiles.length === 0 && invalidAuthOwnerProfiles.length === 0) {
  // Reconcile only the app_metadata boolean on the exact, sole active Owner
  // identity in this disposable local Supabase stack. Never promote a different
  // Auth user, create a second Owner profile, or touch shared Staging/Production.
  const existing = incompleteAuthOwnerProfiles[0];
  ownerId = existing.profile.user_id;
  ownerUsername = existing.profile.username || `hrowner${ownerId.replaceAll("-", "").slice(0, 12)}`;
  const { response, body } = await requestJson(`${api}/auth/v1/admin/users/${ownerId}`, {
    method: "PUT",
    headers: serviceHeaders,
    body: JSON.stringify({
      app_metadata: { ...(existing.user.app_metadata ?? {}), platform_owner: true },
    }),
  });
  assert.ok(response.ok && body?.id === ownerId && body.app_metadata?.platform_owner === true,
    "the sole existing local Owner identity must receive the boolean platform_owner claim");
} else {
  console.error(JSON.stringify({
    probe: "LOCAL_HR_ONBOARDING",
    status: "BLOCKED",
    owner_profile_count: ownerProfiles.length,
    active_owner_profile_count: activeOwnerProfiles.length,
    missing_auth_owner_count: missingAuthOwnerProfiles.length,
    incomplete_platform_owner_claim_count: incompleteAuthOwnerProfiles.length,
    invalid_auth_owner_count: invalidAuthOwnerProfiles.length,
    secretsPrinted: false,
  }));
  throw new Error("Disposable local replay has ambiguous or invalid Owner profiles; refusing to create or promote another Owner identity.");
}
const tenantId = randomUUID();
const branchId = randomUUID();
const employeeId = randomUUID();
const employeeUsername = `hrcashier${suffix}`;
const employeeEmail = `${employeeUsername}@accounts.dlice.internal`;
const idempotencyKey = `hr-local-${suffix}`;
const hiredOn = new Date().toISOString().slice(0, 10);
const employeeNumber = `HR-LOCAL-${suffix.toUpperCase()}`;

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

if (ownerProfiles.length === 0) {
  const ownerBootstrap = await rpc("dlice_bootstrap_initial_owner", {
    p_user_id: ownerId,
    p_username: ownerUsername,
  });
  assert.equal(ownerBootstrap?.ok, true, "service_role must bootstrap a platform Owner using only the granted Auth columns");
  ownerBootstrapStatus = "PASS";
}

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
  getRows("admin_audit_logs", `actor_user_id=eq.${ownerId}&action=eq.hr.employee.onboarded&entity_type=eq.hr_employee_records&select=id,action`),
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

console.log(JSON.stringify({
  probe: "LOCAL_HR_ONBOARDING",
  status: "PASS",
  owner_identity: "PASS",
  owner_bootstrap: ownerBootstrapStatus,
  auth_identity_lookup: "PASS",
  hr_onboarding: "PASS",
  idempotent_replay: "PASS",
  tenant_membership_role: memberships[0].role,
  permission_scope: memberships[0].permissions,
  branch_assignment_count: assignments.length,
  employee_record_count: employees.length,
  lifecycle_event_count: events.length,
  audit_event_count: audits.length,
  secretsPrinted: false,
}));
