import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import {
  revokeLocalSession,
  tokenForExistingUser,
} from "../runtime/staging-passwordless-auth.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/$/, "");
const anonKey = process.env.STAGING_SUPABASE_ANON_KEY || "";
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const cashierUserId = process.env.STAGING_CASHIER_USER_ID || "";
const ownerUserId = process.env.STAGING_OWNER_USER_ID || "";
const runStartedAt = new Date().toISOString();
const today = new Date().toISOString().slice(0, 10);
const evidence = {
  run_started_at: runStartedAt,
  environment: "staging",
  mutation_confirmation: process.env.CONFIRM_STAGING_MUTATIONS === "true",
  target_user_id: cashierUserId,
  invitation_acceptance: "not_required_existing_confirmed_user_and_active_membership",
  mutations: [],
  access_checks: [],
  audit_events: [],
};

assert.ok(base && anonKey && serviceRoleKey && ownerUserId && cashierUserId, "Staging Supabase URL, anon key, and service role key are required");
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS, "true", "Explicit staging mutation confirmation is required");
assert.match(serviceRoleKey, /^eyJ|^sb_secret_/, "Staging service-role credential is required");

const serviceRoleHeaders = () => {
  const value = serviceRoleKey;
  if (value.startsWith("sb_secret_")) return { apikey: value };
  return { apikey: value, authorization: `Bearer ${value}` };
};

async function adminRows(table, filters) {
  const url = new URL(`${base}/rest/v1/${table}`);
  for (const [key, value] of Object.entries(filters)) url.searchParams.set(key, value);
  const response = await fetch(url, { headers: { ...serviceRoleHeaders(), accept: "application/json" } });
  if (!response.ok) throw new Error(`Read-only staging query failed for ${table}: HTTP ${response.status} ${await response.text()}`);
  const rows = await response.json();
  assert.ok(Array.isArray(rows), `Expected an array from ${table}`);
  return rows;
}

async function authUser(userId) {
  const response = await fetch(`${base}/auth/v1/admin/users/${userId}`, { headers: serviceRoleHeaders() });
  if (!response.ok) throw new Error(`Auth Admin lookup failed for target user: HTTP ${response.status}`);
  return response.json();
}

async function edge(action, payload, accessToken) {
  const response = await fetch(`${base}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: {
      apikey: anonKey,
      authorization: `Bearer ${accessToken}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ action, ...payload }),
  });
  const data = await response.json().catch(() => ({}));
  return { status: response.status, data };
}

async function ownerAction(action, payload, ownerToken) {
  const result = await edge(action, payload, ownerToken);
  if (result.status !== 200 || result.data?.ok !== true) {
    throw new Error(`Owner action ${action} failed: HTTP ${result.status} ${JSON.stringify(result.data)}`);
  }
  return result.data;
}

const authConfig = { baseUrl: base, publicKey: anonKey, serviceRoleKey };
assert.match(ownerUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, "STAGING_OWNER_USER_ID must be a valid UUID");
assert.match(cashierUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, "STAGING_CASHIER_USER_ID must be a valid UUID");
let ownerSession = null;
let cashierSession = null;
try {
ownerSession = await tokenForExistingUser({ ...authConfig, userId: ownerUserId });
cashierSession = await tokenForExistingUser({ ...authConfig, userId: cashierUserId });
evidence.owner_user_id = ownerUserId;
evidence.cashier_auth_confirmed = true;

const authUserRecord = await authUser(cashierUserId);
assert.equal(authUserRecord.id, cashierUserId, "Cashier Auth identity must be the designated existing user");
assert.ok(authUserRecord.confirmed_at, "Cashier Auth identity must already be confirmed");

const qaRows = await adminRows("branches", {
  select: "id,tenant_id,code,name,status",
  code: "eq.QA-DLICE-A",
});
const legacyRows = await adminRows("branches", {
  select: "id,tenant_id,code,name,status",
  code: "eq.DLC-B001",
});
const otherTenantRows = await adminRows("branches", {
  select: "id,tenant_id,code,name,status",
  code: "eq.QA-TENANT-B",
});
assert.equal(qaRows.length, 1, "QA-DLICE-A must resolve to exactly one staging branch");
assert.equal(legacyRows.length, 1, "DLC-B001 must resolve to exactly one staging branch");
assert.equal(otherTenantRows.length, 1, "QA-TENANT-B must resolve to exactly one second-tenant branch");
const qaBranch = qaRows[0], legacyBranch = legacyRows[0], otherTenantBranch = otherTenantRows[0];
assert.notEqual(qaBranch.tenant_id, otherTenantBranch.tenant_id, "Cross-tenant probe branch must belong to another tenant");

const membershipRows = await adminRows("tenant_memberships", {
  select: "id,tenant_id,user_id,role,permissions,status",
  tenant_id: `eq.${qaBranch.tenant_id}`,
  user_id: `eq.${cashierUserId}`,
});
assert.equal(membershipRows.length, 1, "Target must have exactly one tenant membership for QA-DLICE-A");
assert.equal(membershipRows[0].status, "active", "Existing membership must already be accepted and active");
evidence.membership_before = membershipRows[0];

const cashierPositions = await adminRows("job_positions", {
  select: "id,code,title,default_permissions,is_active",
  code: "eq.cashier",
});
assert.equal(cashierPositions.length, 1, "Exactly one Cashier job position must exist");
const cashierPosition = cashierPositions[0];
assert.equal(cashierPosition.is_active, true);
assert.deepEqual(cashierPosition.default_permissions, ["pos"]);
evidence.cashier_job_position = cashierPosition;

const profileRows = await adminRows("admin_profiles", {
  select: "user_id,role,permissions,is_active",
  user_id: `eq.${cashierUserId}`,
});
assert.equal(profileRows.length, 1, "Target must have an active staff profile");
assert.equal(profileRows[0].is_active, true);
evidence.profile_before = profileRows[0];

const assignmentsBefore = await adminRows("branch_assignments", {
  select: "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",
  user_id: `eq.${cashierUserId}`,
  employment_status: "eq.active",
});
const effectiveAssignments = assignmentsBefore.filter((row) =>
  row.starts_on <= today && (!row.ends_on || row.ends_on >= today)
);
const allowedBranchIds = new Set([qaBranch.id, legacyBranch.id]);
const unexpected = effectiveAssignments.filter((row) => !allowedBranchIds.has(row.branch_id));
assert.equal(unexpected.length, 0, "Unexpected active assignment found; stop for manual review before mutating");
evidence.assignments_before = effectiveAssignments;

const preflight = await edge("erp-set-tenant-cashier-access", {
  user_id: "ffffffff-ffff-4fff-8fff-ffffffffffff",
  branch_id: qaBranch.id,
}, ownerSession.accessToken);
assert.equal(preflight.status, 409, "Cashier access RPC must exist; expected a no-op rejection for the deliberately nonexistent user");
assert.match(String(preflight.data?.error || ""), /membership Cashier\/POS ditolak/i,
  "Preflight must fail on the missing Auth user, not on missing migration or action");

for (const assignment of effectiveAssignments) {
  const isDesired = assignment.branch_id === qaBranch.id && assignment.job_position_id === cashierPosition.id;
  if (isDesired) continue;
  await ownerAction("erp-save-assignment", {
    user_id: cashierUserId,
    branch_id: assignment.branch_id,
    job_position_id: assignment.job_position_id,
    employment_status: "inactive",
    starts_on: assignment.starts_on || today,
    ends_on: today,
  }, ownerSession.accessToken);
  evidence.mutations.push({
    action: "deactivate_assignment",
    branch_id: assignment.branch_id,
    job_position_id: assignment.job_position_id,
    assignment_id: assignment.id,
  });
}

const afterDeactivation = await adminRows("branch_assignments", {
  select: "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",
  user_id: `eq.${cashierUserId}`,
  branch_id: `eq.${qaBranch.id}`,
  job_position_id: `eq.${cashierPosition.id}`,
});
const desiredActive = afterDeactivation.some((row) =>
  row.employment_status === "active" && row.starts_on <= today && (!row.ends_on || row.ends_on >= today)
);
if (!desiredActive) {
  await ownerAction("erp-save-assignment", {
    user_id: cashierUserId,
    branch_id: qaBranch.id,
    job_position_id: cashierPosition.id,
    employment_status: "active",
    starts_on: today,
    ends_on: null,
  }, ownerSession.accessToken);
  evidence.mutations.push({
    action: "activate_cashier_assignment",
    branch_id: qaBranch.id,
    job_position_id: cashierPosition.id,
  });
}

const accessResult = await ownerAction("erp-set-tenant-cashier-access", {
  user_id: cashierUserId,
  branch_id: qaBranch.id,
}, ownerSession.accessToken);
evidence.membership_transition = accessResult.cashier_access;

const [membershipAfter, profileAfter, assignmentsAfter] = await Promise.all([
  adminRows("tenant_memberships", {
    select: "id,tenant_id,user_id,role,permissions,status",
    tenant_id: `eq.${qaBranch.tenant_id}`,
    user_id: `eq.${cashierUserId}`,
  }),
  adminRows("admin_profiles", {
    select: "user_id,role,permissions,is_active",
    user_id: `eq.${cashierUserId}`,
  }),
  adminRows("branch_assignments", {
    select: "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",
    user_id: `eq.${cashierUserId}`,
    employment_status: "eq.active",
  }),
]);
assert.equal(membershipAfter.length, 1);
assert.equal(membershipAfter[0].role, "cashier");
assert.deepEqual(membershipAfter[0].permissions, ["pos"]);
assert.equal(profileAfter[0].role, "branch_worker");
assert.deepEqual(profileAfter[0].permissions, ["pos"]);
const effectiveAfter = assignmentsAfter.filter((row) =>
  row.starts_on <= today && (!row.ends_on || row.ends_on >= today)
);
assert.equal(effectiveAfter.length, 1, "Cashier must have exactly one effective active branch assignment");
assert.equal(effectiveAfter[0].branch_id, qaBranch.id);
assert.equal(effectiveAfter[0].job_position_id, cashierPosition.id);
evidence.membership_after = membershipAfter[0];
evidence.profile_after = profileAfter[0];
evidence.assignments_after = effectiveAfter;

const cashierQa = await edge("erp-list-shifts", { branch_id: qaBranch.id }, cashierSession.accessToken);
assert.equal(cashierQa.status, 200, "Cashier must be able to use POS on QA-DLICE-A");
evidence.access_checks.push({ action: "erp-list-shifts", branch: qaBranch.code, status: cashierQa.status, allowed: true });

const cashierLegacy = await edge("erp-list-shifts", { branch_id: legacyBranch.id }, cashierSession.accessToken);
assert.equal(cashierLegacy.status, 403, "Cashier must be denied access to former DLC-B001 assignment");
evidence.access_checks.push({ action: "erp-list-shifts", branch: legacyBranch.code, status: cashierLegacy.status, allowed: false });

const cashierOtherTenant = await edge("erp-list-shifts", { branch_id: otherTenantBranch.id }, cashierSession.accessToken);
assert.equal(cashierOtherTenant.status, 403, "Cashier must be denied access to another tenant");
evidence.access_checks.push({ action: "erp-list-shifts", branch: otherTenantBranch.code, status: cashierOtherTenant.status, allowed: false });

const noStaffPermission = await edge("erp-list-assignments", { branch_id: qaBranch.id }, cashierSession.accessToken);
assert.equal(noStaffPermission.status, 403, "Cashier POS-only profile must not access staff assignments");
evidence.access_checks.push({ action: "erp-list-assignments", branch: qaBranch.code, status: noStaffPermission.status, allowed: false });

const noInventoryPermission = await edge("erp-list-inventory", { branch_id: qaBranch.id }, cashierSession.accessToken);
assert.equal(noInventoryPermission.status, 403, "Cashier POS-only profile must not access inventory");
evidence.access_checks.push({ action: "erp-list-inventory", branch: qaBranch.code, status: noInventoryPermission.status, allowed: false });

const auditRows = await adminRows("admin_audit_logs", {
  select: "id,actor_user_id,action,entity_type,entity_id,metadata,created_at",
  actor_user_id: `eq.${ownerUserId}`,
  created_at: `gte.${runStartedAt}`,
  order: "created_at.asc",
});
assert.ok(auditRows.some((row) => row.action === "tenant_membership_cashier_access_updated"),
  "Owner-audited membership access transition must be persisted");
evidence.audit_events = auditRows.filter((row) =>
  row.action === "tenant_membership_cashier_access_updated" ||
  /assignment|profile|permission/i.test(row.action)
);
evidence.result = "PASS";
evidence.completed_at = new Date().toISOString();

await mkdir(resolve("artifacts"), { recursive: true });
await writeFile(resolve("artifacts/cashier-access-evidence.json"), JSON.stringify(evidence, null, 2));
console.log("PASS: existing confirmed Auth user is active tenant member; no duplicate invitation sent; assignment is exactly Cashier/POS on QA-DLICE-A; former and cross-tenant branches denied; non-POS permissions denied.");
console.log(JSON.stringify({
  membership_role: membershipAfter[0].role,
  membership_permissions: membershipAfter[0].permissions,
  profile_role: profileAfter[0].role,
  profile_permissions: profileAfter[0].permissions,
  active_branch: qaBranch.code,
  denied_branches: [legacyBranch.code, otherTenantBranch.code],
}, null, 2));

} finally {
  if (cashierSession?.accessToken) {
    await revokeLocalSession({ baseUrl: base, publicKey: anonKey, accessToken: cashierSession.accessToken }).catch(() => {});
  }
  if (ownerSession?.accessToken) {
    await revokeLocalSession({ baseUrl: base, publicKey: anonKey, accessToken: ownerSession.accessToken }).catch(() => {});
  }
}
