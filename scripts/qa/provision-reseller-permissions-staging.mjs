import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { isServiceRoleKey, serviceRoleHeaders } from "../../tests/runtime/supabase-api-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const BRANCH_ID = "a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a";
const ARTIFACT = "artifacts/reseller-permission-provisioning.json";

function required(name) {
  const value = process.env[name];
  assert.equal(typeof value, "string", "missing_" + name.toLowerCase());
  assert(value.trim(), "missing_" + name.toLowerCase());
  return value.trim();
}
function uuid(value) {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}
function headers(key) {
  if (!isServiceRoleKey(key)) throw new Error("invalid_staging_service_role_key");
  return { ...serviceRoleHeaders(key), "content-type": "application/json", accept: "application/json" };
}
async function request(url, options, code) {
  const response = await fetch(url, { ...options, redirect: "manual" });
  const body = await response.json().catch(() => null);
  if (!response.ok) {
    const error = new Error(code);
    error.httpStatus = response.status;
    throw error;
  }
  return body;
}
async function rows(base, table, params, authHeaders, code) {
  const url = new URL("/rest/v1/" + table, base);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const value = await request(url, { method: "GET", headers: authHeaders }, code);
  if (!Array.isArray(value)) throw new Error(code);
  return value;
}
async function writeArtifact(value) {
  await mkdir("artifacts", { recursive: true });
  await writeFile(ARTIFACT, JSON.stringify(value, null, 2) + "\n", { mode: 0o600 });
}

async function main() {
  const base = required("STAGING_SUPABASE_URL").replace(/\/+$/, "");
  const key = required("STAGING_SUPABASE_SERVICE_ROLE_KEY");
  const ownerId = required("STAGING_OWNER_USER_ID");
  const resellerId = required("STAGING_RESELLER_USER_ID");
  assert.equal(base, PROJECT_URL, "refusing_non_staging_project");
  assert(uuid(ownerId) && uuid(resellerId) && ownerId !== resellerId, "invalid_or_duplicate_fixture_identity");

  const authHeaders = headers(key);
  const [ownerProfiles, targetProfiles, memberships, assignments, tenants, branches] = await Promise.all([
    rows(base, "admin_profiles", { select: "user_id,role,is_active", user_id: "eq." + ownerId, limit: "2" }, authHeaders, "owner_profile_lookup_failed"),
    rows(base, "admin_profiles", { select: "user_id,username,role,is_active,permissions", user_id: "eq." + resellerId, limit: "2" }, authHeaders, "reseller_profile_lookup_failed"),
    rows(base, "tenant_memberships", { select: "tenant_id,user_id,role,status,permissions", user_id: "eq." + resellerId, status: "eq.active", limit: "10" }, authHeaders, "reseller_membership_lookup_failed"),
    rows(base, "branch_assignments", { select: "branch_id,user_id,job_position_id,employment_status,starts_on,ends_on", user_id: "eq." + resellerId, employment_status: "eq.active", limit: "10" }, authHeaders, "reseller_assignment_lookup_failed"),
    rows(base, "tenants", { select: "id,slug,account_type,status", id: "eq." + TENANT_ID, limit: "2" }, authHeaders, "reseller_tenant_lookup_failed"),
    rows(base, "branches", { select: "id,tenant_id,code,status", id: "eq." + BRANCH_ID, limit: "2" }, authHeaders, "reseller_branch_lookup_failed"),
  ]);

  assert.equal(ownerProfiles.length, 1, "platform_owner_profile_not_unique");
  assert.equal(ownerProfiles[0].role, "owner", "platform_owner_profile_role_mismatch");
  assert.equal(ownerProfiles[0].is_active, true, "platform_owner_profile_inactive");

  const ownerAuth = await request(
    base + "/auth/v1/admin/users/" + encodeURIComponent(ownerId),
    { method: "GET", headers: authHeaders },
    "platform_owner_auth_lookup_failed",
  );
  assert.equal(ownerAuth.id, ownerId, "platform_owner_auth_identity_mismatch");
  assert.equal(ownerAuth.app_metadata?.platform_owner, true, "platform_owner_app_metadata_not_verified");

  assert.equal(targetProfiles.length, 1, "reseller_profile_not_unique");
  const profile = targetProfiles[0];
  assert.equal(profile.username, "staging.reseller", "reseller_secret_does_not_match_staging_reseller_profile");
  assert.equal(profile.role, "sales_admin", "reseller_profile_role_unexpected");
  assert.equal(profile.is_active, true, "reseller_profile_inactive");

  const targetAuth = await request(
    base + "/auth/v1/admin/users/" + encodeURIComponent(resellerId),
    { method: "GET", headers: authHeaders },
    "reseller_auth_lookup_failed",
  );
  assert.equal(targetAuth.id, resellerId, "reseller_auth_identity_mismatch");
  assert.notEqual(targetAuth.app_metadata?.platform_owner, true, "reseller_identity_must_not_be_platform_owner");

  assert.equal(tenants.length, 1, "reseller_tenant_not_unique");
  assert.equal(tenants[0].slug, "staging-reseller", "reseller_tenant_slug_mismatch");
  assert.equal(tenants[0].account_type, "reseller", "reseller_tenant_account_type_mismatch");
  assert(["active", "trial"].includes(tenants[0].status), "reseller_tenant_inactive");

  assert.equal(branches.length, 1, "reseller_branch_not_unique");
  assert.equal(branches[0].tenant_id, TENANT_ID, "reseller_branch_cross_tenant");
  assert.equal(branches[0].code, "STAGING-RESELLER-01", "reseller_branch_code_mismatch");
  assert.equal(branches[0].status, "active", "reseller_branch_inactive");

  assert.equal(memberships.length, 1, "reseller_must_have_exactly_one_active_membership");
  const membership = memberships[0];
  assert.equal(membership.tenant_id, TENANT_ID, "reseller_membership_tenant_mismatch");
  assert.equal(membership.role, "branch_manager", "reseller_membership_role_unexpected");
  const priorPermissions = Array.isArray(membership.permissions) ? membership.permissions : [];
  assert(
    priorPermissions.length === 0 || (priorPermissions.length === 1 && priorPermissions[0] === "orders"),
    "reseller_membership_has_unreviewed_permissions_refusing_overwrite",
  );

  assert.equal(assignments.length, 1, "reseller_must_have_exactly_one_active_branch_assignment");
  assert.equal(assignments[0].branch_id, BRANCH_ID, "reseller_assignment_branch_mismatch");
  assert.equal(assignments[0].employment_status, "active", "reseller_assignment_inactive");
  const today = new Date().toISOString().slice(0, 10);
  assert(assignments[0].starts_on <= today, "reseller_assignment_not_yet_effective");
  assert(!assignments[0].ends_on || assignments[0].ends_on >= today, "reseller_assignment_expired");

  // Only the audited Owner RPC may change tenant membership permissions.
  const rpcResult = await request(
    base + "/rest/v1/rpc/dlice_set_tenant_member_permissions_audited",
    {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        p_actor_user_id: ownerId,
        p_tenant_id: TENANT_ID,
        p_target_user_id: resellerId,
        p_permissions: ["orders"],
      }),
    },
    "owner_audited_reseller_permission_rpc_failed",
  );
  assert.equal(rpcResult?.ok, true, "owner_audited_reseller_permission_change_not_confirmed");
  assert.deepEqual(rpcResult.permissions, ["orders"], "reseller_permission_grant_not_exactly_orders");

  const verified = await rows(base, "tenant_memberships", {
    select: "tenant_id,user_id,role,status,permissions",
    tenant_id: "eq." + TENANT_ID,
    user_id: "eq." + resellerId,
    status: "eq.active",
    limit: "2",
  }, authHeaders, "reseller_membership_postcheck_failed");
  assert.equal(verified.length, 1, "reseller_membership_postcheck_not_unique");
  assert.equal(verified[0].role, "branch_manager", "reseller_membership_role_changed_unexpectedly");
  assert.deepEqual(verified[0].permissions, ["orders"], "reseller_membership_permission_postcheck_failed");

  const auditRows = await rows(base, "admin_audit_logs", {
    select: "action,actor_user_id,entity_type,entity_id,metadata",
    action: "eq.tenant_member_permissions_updated",
    actor_user_id: "eq." + ownerId,
    entity_type: "eq.tenant_membership",
    entity_id: "eq." + TENANT_ID + ":" + resellerId,
    limit: "5",
  }, authHeaders, "reseller_permission_audit_lookup_failed");
  if (rpcResult.changed === true) {
    assert(auditRows.some((row) =>
      row.metadata?.target_user_id === resellerId &&
      row.metadata?.tenant_id === TENANT_ID &&
      JSON.stringify(row.metadata?.new_permissions) === JSON.stringify(["orders"])
    ), "reseller_permission_audit_event_missing");
  }

  await writeArtifact({
    schema_version: 1,
    result: "pass",
    project: "staging",
    tenant_slug: tenants[0].slug,
    tenant_account_type: tenants[0].account_type,
    profile_username: profile.username,
    membership_role_unchanged: verified[0].role,
    permissions: verified[0].permissions,
    branch_code: branches[0].code,
    changed: rpcResult.changed === true,
    owner_audit_verified: rpcResult.changed !== true || auditRows.length > 0,
    secret_values_printed: false,
  });
  process.stdout.write("PASS: audited Owner permission fixture verified; no identity, role, or branch assignment was created or changed.\n");
}

main().catch(async (error) => {
  await writeArtifact({
    schema_version: 1,
    result: "failed",
    reason: typeof error?.message === "string" ? error.message.replace(/[^a-z0-9_-]/gi, "_").slice(0, 100) : "unknown_error",
    http_status: Number.isInteger(error?.httpStatus) ? error.httpStatus : null,
    secret_values_printed: false,
  }).catch(() => {});
  process.stderr.write("FAIL: audited reseller permission fixture was not changed or verified (" +
    (typeof error?.message === "string" ? error.message.replace(/[^a-z0-9_-]/gi, "_").slice(0, 100) : "unknown_error") + ").\n");
  process.exitCode = 1;
});
