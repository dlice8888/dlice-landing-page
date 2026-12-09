/* ARCHIVED 2026-12-09 — DO NOT EXECUTE. Legacy Tenant B membership cleanup script; no longer part of active staging automation. */
// One-time, manual cleanup for the ambiguous Tenant B QA fixture.
// Requires the audited Owner-only RPC introduced by migration 20261203183856.
// Runs only in the trusted staging GitHub Environment; never creates Auth users.
import { isServiceRoleKey, serviceRoleHeaders } from "../../tests/runtime/supabase-api-key.mjs";

const base = process.env.STAGING_SUPABASE_URL?.replace(/\/$/, "");
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const actorUserId = process.env.STAGING_PLATFORM_OWNER_USER_ID;
const targetUserId = process.env.STAGING_TENANT_B_AMBIGUOUS_USER_ID;
const tenantBId = process.env.STAGING_TENANT_B_TENANT_ID;
const extraTenantId = process.env.STAGING_TENANT_B_EXTRA_TENANT_ID;
const confirmation = process.env.CONFIRM_TENANT_B_FIXTURE_CLEANUP;
const expectedConfirmation = "REVOKE_ONLY_QA_RESELLER_E6_MEMBERSHIP";
const reason = "Remove ambiguous extra Reseller E6 membership from dedicated Tenant B P01-P09 fixture";

function requiredUuid(name, value) {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value ?? "")) {
    throw new Error(`invalid_or_missing_${name}`);
  }
}
function assert(condition, message) {
  if (!condition) throw new Error(message);
}
const headers = () => ({
  ...serviceRoleHeaders(serviceRoleKey),
  "content-type": "application/json",
  accept: "application/json",
});
async function request(path, init = {}) {
  const response = await fetch(`${base}${path}`, {
    ...init, headers: { ...headers(), ...(init.headers ?? {}) }, redirect: "manual",
  });
  const body = await response.text();
  let payload;
  try { payload = JSON.parse(body); } catch { payload = null; }
  if (!response.ok) throw new Error(`staging_request_failed:${path.split("?")[0]}:${response.status}`);
  return payload;
}
function rows(value, label) {
  assert(Array.isArray(value), `${label}_not_array`);
  return value;
}

async function main() {
  assert(base === "https://higoadrzxnhzbbwhdbmh.supabase.co", "staging_project_mismatch");
  assert(isServiceRoleKey(serviceRoleKey), "service_role_key_invalid");
  for (const [name, value] of Object.entries({
    STAGING_PLATFORM_OWNER_USER_ID: actorUserId,
    STAGING_TENANT_B_AMBIGUOUS_USER_ID: targetUserId,
    STAGING_TENANT_B_TENANT_ID: tenantBId,
    STAGING_TENANT_B_EXTRA_TENANT_ID: extraTenantId,
  })) requiredUuid(name, value);
  assert(confirmation === expectedConfirmation, "explicit_cleanup_confirmation_required");
  assert(tenantBId !== extraTenantId, "tenant_ids_must_be_distinct");

  const [owner, tenants, memberships, branches] = await Promise.all([
    request(`/auth/v1/admin/users/${encodeURIComponent(actorUserId)}`),
    request(`/rest/v1/tenants?select=id,slug,status&id=in.(${tenantBId},${extraTenantId})`),
    request(`/rest/v1/tenant_memberships?select=id,tenant_id,user_id,role,permissions,status&user_id=eq.${targetUserId}`),
    request(`/rest/v1/branches?select=id,tenant_id&tenant_id=in.(${tenantBId},${extraTenantId})`),
  ]);
  assert(owner.id === actorUserId, "owner_auth_identity_not_found");
  assert(owner.app_metadata?.platform_owner === true, "owner_platform_claim_must_be_json_boolean_true");
  const tenantRows = rows(tenants, "tenant_lookup");
  const tenantB = tenantRows.find((row) => row.id === tenantBId);
  const extraTenant = tenantRows.find((row) => row.id === extraTenantId);
  assert(tenantB?.slug === "dlice-qa-isolation-b" && ["active", "trial"].includes(tenantB.status), "dedicated_tenant_b_mismatch");
  assert(extraTenant?.slug === "qa-reseller-e6-20261130", "extra_membership_tenant_slug_mismatch");
  const allMemberships = rows(memberships, "membership_lookup");
  const active = allMemberships.filter((row) => row.status === "active");
  const intended = active.find((row) => row.tenant_id === tenantBId);
  const extra = allMemberships.find((row) => row.tenant_id === extraTenantId);
  assert(intended?.role === "branch_manager", "tenant_b_membership_role_mismatch");
  assert(JSON.stringify([...intended.permissions].sort()) === JSON.stringify(["branches","inventory","orders","pos","procurement","reports"]), "tenant_b_permission_fixture_mismatch");
  assert(!active.some((row) => row.tenant_id !== tenantBId && row.tenant_id !== extraTenantId), "unexpected_active_tenant_membership");
  assert(extra?.role === "branch_manager", "extra_membership_role_mismatch");
  assert(Array.isArray(extra?.permissions), "extra_membership_permissions_invalid");
  assert(extra.permissions.length === 0, "extra_membership_permissions_not_empty");
  assert(active.length === (extra.status === "active" ? 2 : 1), "unexpected_active_membership_count");
  assert(["active", "revoked"].includes(extra.status), "extra_membership_status_unexpected");

  const branchRows = rows(branches, "branch_lookup");
  const tenantBBranchIds = branchRows.filter((row) => row.tenant_id === tenantBId).map((row) => row.id);
  const extraBranchIds = branchRows.filter((row) => row.tenant_id === extraTenantId).map((row) => row.id);
  assert(tenantBBranchIds.length > 0 && extraBranchIds.length > 0, "tenant_branch_fixture_missing");
  const branchIds = [...tenantBBranchIds, ...extraBranchIds];
  const assignments = rows(await request(
    `/rest/v1/branch_assignments?select=id,branch_id,user_id,employment_status&user_id=eq.${targetUserId}&branch_id=in.(${branchIds.join(",")})`
  ), "assignment_lookup");
  const tenantBAssignmentsBefore = assignments.filter((row) => tenantBBranchIds.includes(row.branch_id));
  const extraAssignmentsBefore = assignments.filter((row) => extraBranchIds.includes(row.branch_id));
  assert(tenantBAssignmentsBefore.some((row) => ["active", "on_leave"].includes(row.employment_status)), "tenant_b_active_assignment_missing");
  if (extra.status === "active") {
    assert(extraAssignmentsBefore.some((row) => ["active", "on_leave"].includes(row.employment_status)), "extra_tenant_active_assignment_missing");
  }

  // Idempotent replay: if already revoked, do not call the mutation RPC again.
  // First execution uses the audited Owner RPC; database-side logic is atomic and tenant-scoped.
  if (extra.status === "active") {
    const result = await request("/rest/v1/rpc/dlice_revoke_tenant_membership_audited", {
      method: "POST",
      body: JSON.stringify({
        p_actor_user_id: actorUserId,
        p_tenant_id: extraTenantId,
        p_target_user_id: targetUserId,
        p_reason: reason,
      }),
    });
    assert(result?.ok === true && result?.status === "revoked", "audited_revoke_rpc_not_confirmed");
  }

  const [afterMemberships, afterAssignments, auditRows] = await Promise.all([
    request(`/rest/v1/tenant_memberships?select=id,tenant_id,user_id,role,permissions,status&user_id=eq.${targetUserId}&tenant_id=in.(${tenantBId},${extraTenantId})`),
    request(`/rest/v1/branch_assignments?select=id,branch_id,user_id,employment_status&user_id=eq.${targetUserId}&branch_id=in.(${branchIds.join(",")})`),
    request(`/rest/v1/admin_audit_logs?select=id,actor_user_id,action,entity_type,entity_id,metadata&actor_user_id=eq.${actorUserId}&action=eq.tenant_membership_revoked&entity_id=eq.${extraTenantId}%3A${targetUserId}&order=created_at.desc&limit=1`),
  ]);
  const after = rows(afterMemberships, "post_membership_lookup");
  const stillTenantB = after.find((row) => row.tenant_id === tenantBId);
  const revokedExtra = after.find((row) => row.tenant_id === extraTenantId);
  assert(stillTenantB?.status === "active", "tenant_b_membership_was_not_preserved");
  assert(revokedExtra?.status === "revoked", "extra_membership_not_revoked");
  assert(JSON.stringify(revokedExtra.permissions) === "[]", "revoked_permissions_not_cleared");
  const finalAssignments = rows(afterAssignments, "post_assignment_lookup");
  const tenantBAssignmentsAfter = finalAssignments.filter((row) => tenantBBranchIds.includes(row.branch_id));
  const extraAssignmentsAfter = finalAssignments.filter((row) => extraBranchIds.includes(row.branch_id));
  assert(tenantBAssignmentsAfter.length === tenantBAssignmentsBefore.length, "tenant_b_assignment_count_changed");
  const beforeTenantBStatuses = new Map(tenantBAssignmentsBefore.map((row) => [row.id, row.employment_status]));
  assert(tenantBAssignmentsAfter.every((row) => beforeTenantBStatuses.get(row.id) === row.employment_status), "tenant_b_assignment_state_changed");
  assert(extraAssignmentsAfter.every((row) => row.employment_status === "inactive"), "extra_tenant_assignment_not_retired");
  const auditEvents = rows(auditRows, "audit_lookup");
  assert(extra.status === "revoked" ? auditEvents.length >= 1 : auditEvents.length === 1, "revocation_audit_event_missing");

  console.log(JSON.stringify({
    status: "PASS",
    operation: "tenant_b_extra_membership_cleanup",
    tenantBMembershipPreserved: true,
    extraMembershipRevoked: true,
    idempotentReplaySafe: true,
    permissionsCleared: true,
    audited: true,
    authUsersCreated: 0,
    secretValuesPrinted: false,
    userIdsPrinted: false,
    tenantIdsPrinted: false,
  }));
}
main().catch((error) => {
  console.error(JSON.stringify({
    status: "FAIL",
    error: error instanceof Error ? error.message : "unknown_error",
    secretValuesPrinted: false,
    userIdsPrinted: false,
    tenantIdsPrinted: false,
  }));
  process.exitCode = 1;
});
