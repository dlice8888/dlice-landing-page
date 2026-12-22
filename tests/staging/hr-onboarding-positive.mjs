import { appendFile, mkdir, writeFile } from "node:fs/promises";
import { randomBytes } from "node:crypto";
import { isServiceRoleKey } from "../runtime/supabase-api-key.mjs";
import { tokenForExistingUser, revokeLocalSession } from "../runtime/staging-passwordless-auth.mjs";

const base = process.env.STAGING_SUPABASE_URL?.replace(/\/$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY || process.env.STAGING_SUPABASE_ANON_KEY;
const serviceKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const ownerUserId = process.env.STAGING_OWNER_USER_ID;
const branchManagerUserId = process.env.STAGING_BRANCH_MANAGER_USER_ID;
const runId = process.env.GITHUB_RUN_ID || String(Date.now());
const runAttempt = process.env.GITHUB_RUN_ATTEMPT || "1";
const artifactPath = "artifacts/hr-onboarding-e2e.json";
let ownerSession = null;

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

async function request(url, { method = "GET", headers = {}, body } = {}) {
  const response = await fetch(url, {
    method,
    headers: { ...headers, ...(body === undefined ? {} : { "content-type": "application/json" }) },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    signal: AbortSignal.timeout(20000),
  });
  const text = await response.text();
  let payload;
  try { payload = text ? JSON.parse(text) : null; } catch { payload = { raw: text.slice(0, 500) }; }
  return { status: response.status, ok: response.ok, payload };
}

const headers = (key, token) => ({
  apikey: key,
  ...(token ? { authorization: `Bearer ${token}` } : {}),
});

async function edgeAction(action, payload, token) {
  return request(`${base}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: headers(publicKey, token),
    body: { action, ...payload },
  });
}

async function restRows(table, query) {
  const result = await request(`${base}/rest/v1/${table}?${query}`, {
    headers: { apikey: serviceKey, authorization: `Bearer ${serviceKey}` },
  });
  assert(result.ok, `Staging verification query failed for ${table}: HTTP ${result.status}`);
  assert(Array.isArray(result.payload), `Staging verification response for ${table} is not an array`);
  return result.payload;
}

function safeError(result) {
  const message = result?.payload?.error || result?.payload?.message || `HTTP ${result?.status}`;
  return String(message).slice(0, 300);
}

// ACL regression: the server-side onboarding RPC reads only the minimum granted Auth identity columns.
async function main() {
  assert(base === "https://higoadrzxnhzbbwhdbmh.supabase.co", "Refusing to run outside the approved D'Lice staging project.");
  assert(publicKey && serviceKey && ownerUserId && branchManagerUserId, "Missing staging keys, Platform Owner identity, or STAGING_BRANCH_MANAGER_USER_ID.");
  assert(isServiceRoleKey(serviceKey), "Staging service-role key format is invalid.");

  assert(/^[0-9a-f-]{36}$/i.test(branchManagerUserId), "STAGING_BRANCH_MANAGER_USER_ID must be a valid UUID.");

  const [managerProfiles, managerMemberships, managerAssignments, cashierPositions] = await Promise.all([
    restRows("admin_profiles", `user_id=eq.${branchManagerUserId}&select=user_id,role,is_active`),
    restRows("tenant_memberships", `user_id=eq.${branchManagerUserId}&status=eq.active&select=tenant_id,role,permissions,status`),
    restRows("branch_assignments", `user_id=eq.${branchManagerUserId}&employment_status=eq.active&select=branch_id,job_position_id,employment_status,starts_on,ends_on`),
    restRows("job_positions", "code=eq.cashier&is_active=eq.true&select=id,code,title,is_active,is_head_office,default_permissions"),
  ]);
  assert(managerProfiles.length === 1 && managerProfiles[0].role === "branch_worker" &&
    managerProfiles[0].is_active === true, "STAGING_BRANCH_MANAGER must have one active branch_worker profile.");
  assert(managerMemberships.length === 1 && managerMemberships[0].role === "branch_manager" &&
    managerMemberships[0].status === "active", "STAGING_BRANCH_MANAGER must have exactly one active Branch Manager membership.");
  const today = new Date().toISOString().slice(0, 10);
  const activeManagerAssignments = managerAssignments.filter((row) =>
    row.starts_on <= today && (!row.ends_on || row.ends_on >= today));
  assert(activeManagerAssignments.length === 1, "STAGING_BRANCH_MANAGER must have exactly one effective active branch assignment.");
  const branchId = activeManagerAssignments[0].branch_id;
  const tenantId = managerMemberships[0].tenant_id;
  assert(cashierPositions.length === 1 && cashierPositions[0].code === "cashier" &&
    cashierPositions[0].is_active === true && cashierPositions[0].is_head_office === false &&
    JSON.stringify(cashierPositions[0].default_permissions) === JSON.stringify(["pos"]),
    "Exactly one active non-HQ Cashier job position with POS-only default permissions is required.");
  const positionId = cashierPositions[0].id;
  const [branchRows, managerPositionRows] = await Promise.all([
    restRows("branches", `id=eq.${branchId}&tenant_id=eq.${tenantId}&select=id,tenant_id,status`),
    restRows("job_positions", `id=eq.${activeManagerAssignments[0].job_position_id}&select=id,code,is_active,is_head_office`),
  ]);
  assert(branchRows.length === 1 && branchRows[0].status === "active",
    "STAGING_BRANCH_MANAGER assigned branch must exist, be active, and belong to its active membership tenant.");
  assert(managerPositionRows.length === 1 && managerPositionRows[0].code === "branch_manager" &&
    managerPositionRows[0].is_active === true && managerPositionRows[0].is_head_office === false,
    "STAGING_BRANCH_MANAGER assignment must resolve to the active non-HQ Branch Manager job position.");

  ownerSession = await tokenForExistingUser({
    baseUrl: base,
    publicKey,
    serviceRoleKey: serviceKey,
    userId: ownerUserId,
  });
  const ownerAuth = await request(`${base}/auth/v1/user`, {
    headers: headers(publicKey, ownerSession.accessToken),
  });
  assert(ownerAuth.ok && ownerAuth.payload?.id === ownerUserId,
    "Passwordless authenticated staging identity does not match STAGING_OWNER_USER_ID.");
  const accessToken = ownerSession.accessToken;

  const unique = `${runId}-${runAttempt}`;
  const username = `hre2e${runId}a${runAttempt}`.slice(0, 32).toLowerCase();
  const email = `hr-e2e+${unique}@example.com`;
  const displayName = `STAGING HR E2E ${unique}`;
  const employeeNumber = `HR-E2E-${unique}`.slice(0, 80);
  const password = `Hre2e!${randomBytes(28).toString("base64url")}9a`;
  const hiredOn = new Date().toISOString().slice(0, 10);
  const idempotencyKey = `hr-e2e-${unique}`.slice(0, 120);
  const payload = {
    branch_id: branchId,
    email,
    username,
    display_name: displayName,
    password,
    employee_number: employeeNumber,
    job_position_id: positionId,
    hired_on: hiredOn,
    idempotency_key: idempotencyKey,
  };

  let onboard;
  for (let attempt = 0; attempt < 3; attempt++) {
    onboard = await edgeAction("erp-hr-onboard-employee", payload, accessToken);
    if (![502, 503, 504].includes(onboard.status) || attempt === 2) break;
    await new Promise((resolve) => setTimeout(resolve, 300 * (attempt + 1)));
  }
  assert(onboard?.ok && onboard.payload?.employee?.ok === true,
    `Authenticated HR onboarding failed: ${safeError(onboard)}`);

  const employee = onboard.payload.employee;
  const profileRows = await restRows("admin_profiles",
    `username=eq.${encodeURIComponent(username)}&select=user_id,username,role,display_name,is_active`);
  assert(profileRows.length === 1, "The new employee Auth identity was not provisioned into admin_profiles.");
  const employeeUserId = profileRows[0].user_id;
  assert(profileRows[0].role === "branch_worker" && profileRows[0].is_active === true,
    "The new employee profile is not active branch_worker.");

  const [employeeRows, memberships, assignments, lifecycle, audit, positionAfter] = await Promise.all([
    restRows("hr_employee_records", `id=eq.${employee.employee_id}&select=id,tenant_id,employee_user_id,employee_number,display_name_snapshot,primary_branch_id,job_position_id,employment_status,hired_on`),
    restRows("tenant_memberships", `tenant_id=eq.${tenantId}&user_id=eq.${employeeUserId}&select=tenant_id,user_id,role,permissions,status`),
    restRows("branch_assignments", `branch_id=eq.${branchId}&user_id=eq.${employeeUserId}&select=branch_id,user_id,job_position_id,employment_status,starts_on,ends_on`),
    restRows("hr_employee_lifecycle_events", `id=eq.${employee.event_id}&select=id,tenant_id,employee_user_id,branch_id,event_type,effective_on,idempotency_key,actor_user_id`),
    restRows("admin_audit_logs", `entity_type=eq.hr_employee_records&entity_id=eq.${employee.employee_id}&action=eq.hr.employee.onboarded&select=id,actor_user_id,action,entity_type,entity_id`),
    restRows("job_positions", `id=eq.${positionId}&select=default_permissions`),
  ]);

  assert(employeeRows.length === 1, "Atomic HR employee record is missing.");
  const row = employeeRows[0];
  assert(row.tenant_id === tenantId && row.employee_user_id === employeeUserId &&
    row.employee_number === employeeNumber && row.primary_branch_id === branchId &&
    row.job_position_id === positionId && row.employment_status === "active" && row.hired_on === hiredOn,
    "HR employee record does not match the requested tenant/branch/position/hire payload.");
  assert(memberships.length === 1 && memberships[0].status === "active" &&
    memberships[0].role === employee.membership_role,
    "Tenant membership was not provisioned with the role derived from the job position.");
  assert(positionAfter.length === 1, "Selected job position disappeared during onboarding.");
  assert(JSON.stringify(memberships[0].permissions) === JSON.stringify(positionAfter[0].default_permissions),
    "Membership permissions do not match the selected job position defaults.");
  assert(assignments.length === 1 && assignments[0].employment_status === "active" &&
    assignments[0].job_position_id === positionId && assignments[0].branch_id === branchId,
    "Branch assignment is missing or does not match the requested job position.");
  assert(lifecycle.length === 1 && lifecycle[0].event_type === "hire" &&
    lifecycle[0].employee_user_id === employeeUserId && lifecycle[0].idempotency_key === idempotencyKey,
    "Append-only hire lifecycle event is missing.");
  assert(audit.length === 1 && audit[0].action === "hr.employee.onboarded",
    "HR onboarding audit event is missing.");

  const evidence = {
    result: "PASS",
    project_ref: "higoadrzxnhzbbwhdbmh",
    workflow_run_id: runId,
    workflow_run_attempt: runAttempt,
    cashier_identity_verified: true,
    cashier_identity_source: "newly_onboarded_from_active_branch_manager",
    branch_id: branchId,
    tenant_id: tenantId,
    job_position_code: "cashier",
    job_position_id: positionId,
    employee_user_id: employeeUserId,
    employee_record_id: employee.employee_id,
    hire_event_id: employee.event_id,
    membership_id: employee.membership_id,
    branch_assignment_id: employee.assignment_id,
    idempotent_replay: employee.replayed === true,
    checks: {
      platform_owner_authenticated: true,
      auth_identity_created: true,
      branch_worker_profile_active: true,
      tenant_membership_active: true,
      position_permissions_derived: true,
      branch_assignment_active: true,
      employee_record_persisted: true,
      hire_lifecycle_event_persisted: true,
      audit_event_persisted: true,
    },
    created_at: new Date().toISOString(),
  };
  if (process.env.GITHUB_ENV) {
    assert(/^[0-9a-f-]{36}$/i.test(employeeUserId), "Newly onboarded Cashier user ID must be a UUID.");
    await appendFile(process.env.GITHUB_ENV, `STAGING_CASHIER_USER_ID=${employeeUserId}\n`);
  }
  await mkdir("artifacts", { recursive: true });
  await writeFile(artifactPath, JSON.stringify(evidence, null, 2));
  console.log(JSON.stringify(evidence, null, 2));
  await revokeLocalSession({ baseUrl: base, publicKey, accessToken: ownerSession.accessToken }).catch(() => false);
  ownerSession = null;
}

main().catch(async (error) => {
  if (ownerSession?.accessToken) {
    await revokeLocalSession({ baseUrl: base, publicKey, accessToken: ownerSession.accessToken }).catch(() => false);
  }
  const failure = {
    result: "FAIL",
    project_ref: "higoadrzxnhzbbwhdbmh",
    workflow_run_id: process.env.GITHUB_RUN_ID || null,
    error: String(error?.message || error).slice(0, 500),
    note: "No credentials are written to artifacts. If an onboarding response was ambiguous, retry only with the same run idempotency key.",
    created_at: new Date().toISOString(),
  };
  await mkdir("artifacts", { recursive: true });
  await writeFile(artifactPath, JSON.stringify(failure, null, 2));
  console.error(failure.error);
  process.exitCode = 1;
});
