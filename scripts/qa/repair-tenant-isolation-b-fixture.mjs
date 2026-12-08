import { isServiceRoleKey, serviceRoleHeaders } from "../../tests/runtime/supabase-api-key.mjs";

const base = process.env.STAGING_SUPABASE_URL?.replace(/\/$/, "");
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const actorUserId = process.env.STAGING_PLATFORM_OWNER_USER_ID;
const userIdA = process.env.STAGING_TENANT_A_USER_ID;
const userIdB = process.env.STAGING_TENANT_B_USER_ID;
const confirmation = process.env.CONFIRM_STAGING_TENANT_B_FIXTURE;
const expectedConfirmation = "REPAIR_ONLY_EXISTING_QA_TENANT_B_FIXTURE";
const branchCodeA = "QA-DLICE-A";
const branchCodeB = "QA-TENANT-B";
const supportedPermissions = new Set([
  "orders",
  "catalog",
  "finance",
  "reports",
  "settings",
  "staff",
  "branches",
  "inventory",
  "procurement",
  "pos",
  "audit",
  "hr",
  "production",
]);
const expectedTenantAPermissions = [
  "branches",
  "inventory",
  "orders",
  "pos",
  "procurement",
  "reports",
];
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const today = new Date().toISOString().slice(0, 10);

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function validateUuid(name, value) {
  assert(uuidPattern.test(value ?? ""), `invalid_or_missing_${name}`);
}

function requireRows(value, label) {
  assert(Array.isArray(value), `${label}_not_array`);
  return value;
}

function sortedPermissions(value, label) {
  assert(Array.isArray(value) && value.length > 0, `${label}_permissions_empty_or_invalid`);
  assert(
    value.every((permission) => typeof permission === "string" && supportedPermissions.has(permission)),
    `${label}_permissions_outside_supported_set`,
  );
  assert(new Set(value).size === value.length, `${label}_permissions_contain_duplicates`);
  return [...value].sort();
}

function queryPath(table, values) {
  const query = new URLSearchParams(values);
  return `/rest/v1/${table}?${query}`;
}

async function request(path, init = {}) {
  const response = await fetch(`${base}${path}`, {
    ...init,
    headers: {
      ...serviceRoleHeaders(serviceRoleKey),
      ...(init.body ? { "content-type": "application/json" } : {}),
      accept: "application/json",
      ...(init.headers ?? {}),
    },
    redirect: "manual",
  });
  const text = await response.text();
  let payload = null;
  try {
    payload = text ? JSON.parse(text) : null;
  } catch {
    payload = null;
  }
  if (!response.ok) throw new Error(`staging_request_failed:${response.status}`);
  return payload;
}

async function verifyProfileActivationRpcAvailable() {
  const response = await fetch(`${base}/rest/v1/rpc/dlice_activate_branch_manager_sales_admin_audited`, {
    method: "POST",
    headers: {
      ...serviceRoleHeaders(serviceRoleKey),
      "content-type": "application/json",
      accept: "application/json",
    },
    body: JSON.stringify({
      p_actor_user_id: null,
      p_tenant_id: null,
      p_branch_id: null,
      p_target_user_id: null,
    }),
    redirect: "manual",
  });
  const text = await response.text();
  let payload = null;
  try {
    payload = text ? JSON.parse(text) : null;
  } catch {
    payload = null;
  }
  assert(
    response.status === 400 &&
      payload?.code === "22023" &&
      payload.message === "profile_activation_required_ids",
    "audited_profile_activation_rpc_not_deployed",
  );
}

function activeAssignment(row) {
  return row.employment_status === "active" &&
    row.starts_on <= today &&
    (!row.ends_on || row.ends_on >= today);
}

async function main() {
  assert(base === "https://higoadrzxnhzbbwhdbmh.supabase.co", "staging_project_mismatch");
  assert(isServiceRoleKey(serviceRoleKey), "service_role_key_invalid");
  assert(confirmation === expectedConfirmation, "explicit_fixture_repair_confirmation_required");
  validateUuid("STAGING_PLATFORM_OWNER_USER_ID", actorUserId);
  validateUuid("STAGING_TENANT_A_USER_ID", userIdA);
  validateUuid("STAGING_TENANT_B_USER_ID", userIdB);
  assert(actorUserId !== userIdA && actorUserId !== userIdB, "owner_and_tenant_users_must_be_distinct");
  assert(userIdA !== userIdB, "tenant_users_must_be_distinct");

  const [ownerAuth, userAAuth, userBAuth, profiles, branches, memberships, assignments, positions] =
    await Promise.all([
      request(`/auth/v1/admin/users/${encodeURIComponent(actorUserId)}`),
      request(`/auth/v1/admin/users/${encodeURIComponent(userIdA)}`),
      request(`/auth/v1/admin/users/${encodeURIComponent(userIdB)}`),
      request(queryPath("admin_profiles", {
        select: "user_id,role,is_active",
        user_id: `in.(${actorUserId},${userIdA},${userIdB})`,
      })),
      request(queryPath("branches", {
        select: "id,code,tenant_id,status",
        code: `in.(${branchCodeA},${branchCodeB})`,
      })),
      request(queryPath("tenant_memberships", {
        select: "id,tenant_id,user_id,role,permissions,status",
        user_id: `in.(${userIdA},${userIdB})`,
      })),
      request(queryPath("branch_assignments", {
        select: "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",
        user_id: `in.(${userIdA},${userIdB})`,
      })),
      request(queryPath("job_positions", {
        select: "id,code,is_active",
        code: "eq.branch_manager",
      })),
    ]);

  assert(ownerAuth?.id === actorUserId, "platform_owner_auth_identity_not_found");
  assert(ownerAuth.app_metadata?.platform_owner === true, "platform_owner_claim_must_be_boolean_true");
  assert(userAAuth?.id === userIdA && userBAuth?.id === userIdB, "existing_tenant_auth_identity_not_found");

  const profileRows = requireRows(profiles, "profile_lookup");
  const ownerProfile = profileRows.find((profile) => profile.user_id === actorUserId);
  const profileA = profileRows.find((profile) => profile.user_id === userIdA);
  const profileB = profileRows.find((profile) => profile.user_id === userIdB);
  assert(ownerProfile?.role === "owner" && ownerProfile.is_active === true, "active_platform_owner_profile_required");
  assert(
    profileA?.role === "sales_admin" && profileA.is_active === true,
    "tenant_a_profile_must_already_be_active_sales_admin",
  );
  assert(
    profileB && profileB.role !== "owner",
    "target_profile_must_be_existing_non_owner",
  );

  const branchRows = requireRows(branches, "branch_lookup");
  const matchesA = branchRows.filter((branch) => branch.code === branchCodeA);
  const matchesB = branchRows.filter((branch) => branch.code === branchCodeB);
  assert(matchesA.length === 1 && matchesB.length === 1, "qa_branches_must_each_resolve_uniquely");
  const branchA = matchesA[0];
  const branchB = matchesB[0];
  assert(branchA.id !== branchB.id && branchA.tenant_id !== branchB.tenant_id, "qa_branches_must_be_in_distinct_tenants");
  assert(branchA.status === "active" && branchB.status === "active", "qa_branches_must_be_active");

  const tenantRows = requireRows(await request(queryPath("tenants", {
    select: "id,status",
    id: `in.(${branchA.tenant_id},${branchB.tenant_id})`,
  })), "tenant_lookup");
  assert(
    tenantRows.length === 2 && tenantRows.every((tenant) => ["active", "trial"].includes(tenant.status)),
    "qa_tenants_must_be_active",
  );

  const membershipRows = requireRows(memberships, "membership_lookup");
  const activeA = membershipRows.filter((membership) => membership.user_id === userIdA && membership.status === "active");
  const activeB = membershipRows.filter((membership) => membership.user_id === userIdB && membership.status === "active");
  const membershipA = activeA.find((membership) => membership.tenant_id === branchA.tenant_id);
  const membershipB = activeB.find((membership) => membership.tenant_id === branchB.tenant_id);
  assert(
    activeA.length === 1 && membershipA?.role === "branch_manager",
    "tenant_a_must_have_only_its_active_branch_manager_membership",
  );
  assert(
    activeB.length === 1 && membershipB?.role === "branch_manager",
    "tenant_b_membership_must_already_be_active",
  );

  const permissionsA = sortedPermissions(membershipA.permissions, "tenant_a");
  const permissionsB = sortedPermissions(membershipB.permissions, "tenant_b");
  assert(
    JSON.stringify(permissionsA) === JSON.stringify(expectedTenantAPermissions),
    "tenant_a_permission_fixture_mismatch",
  );
  const permissionSetsMatch = JSON.stringify(permissionsA) === JSON.stringify(permissionsB);
  assert(
    profileB.is_active === true || permissionSetsMatch,
    "inactive_target_profile_permissions_must_match_before_activation",
  );

  const assignmentRows = requireRows(assignments, "assignment_lookup");
  const assignmentsA = assignmentRows.filter(
    (assignment) => assignment.user_id === userIdA && assignment.branch_id === branchA.id && activeAssignment(assignment),
  );
  assert(assignmentsA.length > 0, "tenant_a_active_branch_assignment_required");
  const assignmentsB = assignmentRows.filter(
    (assignment) => assignment.user_id === userIdB && activeAssignment(assignment),
  );
  assert(
    assignmentsB.length <= 1 && assignmentsB.every((assignment) => assignment.branch_id === branchB.id),
    "tenant_b_has_ambiguous_active_branch_assignments",
  );

  const positionRows = requireRows(positions, "position_lookup");
  const branchManagerPosition = positionRows.find((position) => position.code === "branch_manager" && position.is_active === true);
  assert(branchManagerPosition, "active_branch_manager_position_required");
  assert(
    assignmentsB.length === 0 || assignmentsB[0].job_position_id === branchManagerPosition.id,
    "tenant_b_active_branch_manager_assignment_required",
  );

  await verifyProfileActivationRpcAvailable();

  let assignmentChanged = false;
  let branchBManagerAssignmentId = assignmentsB[0]?.id ?? null;
  if (assignmentsB.length === 0) {
    const result = await request("/rest/v1/rpc/dlice_save_branch_assignment_audited", {
      method: "POST",
      body: JSON.stringify({
        p_actor_user_id: actorUserId,
        p_branch_id: branchB.id,
        p_user_id: userIdB,
        p_job_position_id: branchManagerPosition.id,
        p_employment_status: "active",
        p_starts_on: today,
        p_ends_on: null,
      }),
    });
    assert(result?.ok === true && result.assignment?.id, "audited_branch_assignment_not_confirmed");
    branchBManagerAssignmentId = result.assignment.id;
    assignmentChanged = result.changed === true;
  }

  let permissionsChanged = false;
  let permissionChangeAudited = false;
  if (!permissionSetsMatch) {
    const result = await request("/rest/v1/rpc/dlice_set_tenant_member_permissions_audited", {
      method: "POST",
      body: JSON.stringify({
        p_actor_user_id: actorUserId,
        p_tenant_id: branchB.tenant_id,
        p_target_user_id: userIdB,
        p_permissions: permissionsA,
      }),
    });
    assert(result?.ok === true, "audited_permission_repair_not_confirmed");
    permissionsChanged = result.changed === true;
  }

  let profileChanged = false;
  let profileChangeAudited = false;
  if (profileB.role !== "sales_admin" || profileB.is_active !== true) {
    const result = await request("/rest/v1/rpc/dlice_activate_branch_manager_sales_admin_audited", {
      method: "POST",
      body: JSON.stringify({
        p_actor_user_id: actorUserId,
        p_tenant_id: branchB.tenant_id,
        p_branch_id: branchB.id,
        p_target_user_id: userIdB,
      }),
    });
    assert(
      result?.ok === true && result.role === "sales_admin" && result.is_active === true,
      "audited_profile_activation_not_confirmed",
    );
    profileChanged = result.changed === true;
  }

  const [afterMemberships, afterAssignments, afterProfiles] = await Promise.all([
    request(queryPath("tenant_memberships", {
      select: "id,tenant_id,user_id,role,permissions,status",
      user_id: `eq.${userIdB}`,
      tenant_id: `eq.${branchB.tenant_id}`,
    })),
    request(queryPath("branch_assignments", {
      select: "id,branch_id,user_id,employment_status,starts_on,ends_on",
      user_id: `eq.${userIdB}`,
      branch_id: `eq.${branchB.id}`,
    })),
    request(queryPath("admin_profiles", {
      select: "user_id,role,is_active",
      user_id: `eq.${userIdB}`,
    })),
  ]);
  const finalMemberships = requireRows(afterMemberships, "post_membership_lookup");
  const finalMembership = finalMemberships.find((membership) =>
    membership.status === "active" && membership.role === "branch_manager"
  );
  const finalAssignment = requireRows(afterAssignments, "post_assignment_lookup").find(activeAssignment);
  assert(finalMembership, "tenant_b_active_branch_manager_membership_postcondition_failed");
  assert(
    JSON.stringify(sortedPermissions(finalMembership.permissions, "tenant_b_postcondition")) === JSON.stringify(permissionsA),
    "tenant_b_permission_match_postcondition_failed",
  );
  assert(finalAssignment?.branch_id === branchB.id, "tenant_b_branch_assignment_postcondition_failed");
  const finalProfiles = requireRows(afterProfiles, "post_profile_lookup");
  assert(
    finalProfiles.length === 1 &&
      finalProfiles[0].role === "sales_admin" &&
      finalProfiles[0].is_active === true,
    "tenant_b_sales_admin_profile_postcondition_failed",
  );

  if (profileChanged) {
    const profileAudit = requireRows(await request(queryPath("admin_audit_logs", {
      select: "id",
      actor_user_id: `eq.${actorUserId}`,
      action: "eq.activate_branch_manager_sales_admin",
      entity_type: "eq.admin_profile",
      entity_id: `eq.${userIdB}`,
      order: "created_at.desc",
      limit: "1",
    })), "profile_audit_lookup");
    assert(profileAudit.length === 1, "tenant_b_profile_activation_audit_missing");
    profileChangeAudited = true;
  }

  if (permissionsChanged) {
    const permissionAudit = requireRows(await request(queryPath("admin_audit_logs", {
      select: "id",
      actor_user_id: `eq.${actorUserId}`,
      action: "eq.tenant_member_permissions_updated",
      entity_type: "eq.tenant_membership",
      entity_id: `eq.${branchB.tenant_id}:${userIdB}`,
      order: "created_at.desc",
      limit: "1",
    })), "permission_audit_lookup");
    assert(permissionAudit.length === 1, "tenant_b_permission_audit_missing");
    permissionChangeAudited = true;
  }

  let assignmentChangeAudited = false;
  if (assignmentChanged) {
    const assignmentAudit = requireRows(await request(queryPath("admin_audit_logs", {
      select: "id",
      actor_user_id: `eq.${actorUserId}`,
      action: "eq.erp_assign_job_position",
      entity_type: "eq.branch_assignment",
      entity_id: `eq.${branchBManagerAssignmentId}`,
      order: "created_at.desc",
      limit: "1",
    })), "assignment_audit_lookup");
    assert(assignmentAudit.length === 1, "tenant_b_assignment_audit_missing");
    assignmentChangeAudited = true;
  }

  console.log(JSON.stringify({
    status: "PASS",
    operation: "existing_tenant_b_fixture_repair",
    permissionsMatched: true,
    permissionsChanged,
    branchAssignmentPresent: true,
    assignmentChanged,
    profileChanged,
    profileChangeAudited,
    permissionChangeAudited,
    assignmentChangeAudited,
    authUsersCreated: 0,
    tenantsCreated: 0,
    branchesCreated: 0,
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
