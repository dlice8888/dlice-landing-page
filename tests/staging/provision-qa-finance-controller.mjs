import { mkdir, writeFile } from "node:fs/promises";
import { isServiceRoleKey, serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const PROJECT_URL = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const TENANT_ID = "00000000-0000-4000-8000-000000000001";
const BRANCH_ID = "a536c3f4-668d-4877-91a9-e5df2bb7f2ac";
const JOB_POSITION_ID = "cc6510b2-6e49-4f17-b17e-742339fc2708";
const JOB_POSITION_CODE = "finance_controller";
const DISPLAY_NAME = "QA Finance Controller";
const artifactPath = "artifacts/qa-finance-controller-provisioning.json";

function required(name) {
  const value = process.env[name];
  if (typeof value !== "string" || !value.trim()) throw new Error(`missing_${name.toLowerCase()}`);
  return value.trim();
}

function serviceHeaders(key) {
  if (!isServiceRoleKey(key)) throw new Error("invalid_staging_service_role_key");
  return {
    ...serviceRoleHeaders(key),
    "content-type": "application/json",
    accept: "application/json",
  };
}

async function requestJson(url, options, failureCode) {
  const response = await fetch(url, { ...options, redirect: "manual" });
  const body = await response.json().catch(() => null);
  if (!response.ok) {
    const error = new Error(failureCode);
    error.httpStatus = response.status;
    throw error;
  }
  return body;
}

async function rows(base, table, params, headers, failureCode) {
  const url = new URL(`/rest/v1/${table}`, base);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const data = await requestJson(url, { method: "GET", headers }, failureCode);
  if (!Array.isArray(data)) throw new Error(failureCode);
  return data;
}

// Use the prior UTC calendar day so the hire date cannot be ahead of Postgres current_date.
function databaseDate() {
  return new Date(Date.now() - 86_400_000).toISOString().slice(0, 10);
}

async function main() {
  const base = required("STAGING_SUPABASE_URL").replace(/\/$/, "");
  const serviceKey = required("STAGING_SUPABASE_SERVICE_ROLE_KEY");
  const ownerId = required("STAGING_OWNER_USER_ID");
  const targetUserId = required("STAGING_QA_FINANCE_CONTROLLER_USER_ID");
  const targetEmail = required("STAGING_QA_FINANCE_CONTROLLER_EMAIL").toLowerCase();

  if (base !== PROJECT_URL || new URL(base).protocol !== "https:") throw new Error("staging_target_mismatch");
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(ownerId) ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(targetUserId)) {
    throw new Error("invalid_auth_user_id");
  }

  const headers = serviceHeaders(serviceKey);
  const [tenantRows, branchRows, positionRows] = await Promise.all([
    rows(base, "tenants", {
      select: "id,slug,status,account_type",
      id: `eq.${TENANT_ID}`,
      limit: "2",
    }, headers, "tenant_a_lookup_failed"),
    rows(base, "branches", {
      select: "id,tenant_id,code,status",
      id: `eq.${BRANCH_ID}`,
      limit: "2",
    }, headers, "dlc_hq_lookup_failed"),
    rows(base, "job_positions", {
      select: "id,code,is_active,is_head_office,default_permissions",
      id: `eq.${JOB_POSITION_ID}`,
      limit: "2",
    }, headers, "finance_controller_position_lookup_failed"),
  ]);
  if (tenantRows.length !== 1 || tenantRows[0].slug !== "dlice-default" ||
      tenantRows[0].status !== "active" || tenantRows[0].account_type !== "standard" ||
      branchRows.length !== 1 || branchRows[0].tenant_id !== TENANT_ID ||
      branchRows[0].code !== "DLC-HQ" || branchRows[0].status !== "active" ||
      positionRows.length !== 1 || positionRows[0].code !== JOB_POSITION_CODE ||
      positionRows[0].is_active !== true || positionRows[0].is_head_office !== true ||
      !Array.isArray(positionRows[0].default_permissions) ||
      !["finance", "reports", "audit"].every((permission) => positionRows[0].default_permissions.includes(permission))) {
    throw new Error("fixed_tenant_branch_or_finance_position_scope_mismatch");
  }

  const ownerProfiles = await rows(base, "admin_profiles", {
    select: "user_id,role,is_active",
    user_id: `eq.${ownerId}`,
    role: "eq.owner",
    is_active: "eq.true",
    limit: "2",
  }, headers, "owner_profile_lookup_failed");
  if (ownerProfiles.length !== 1 || ownerProfiles[0].user_id !== ownerId) {
    throw new Error("platform_owner_profile_not_verified");
  }
  const ownerAuth = await requestJson(
    `${base}/auth/v1/admin/users/${encodeURIComponent(ownerId)}`,
    { method: "GET", headers },
    "platform_owner_auth_lookup_failed",
  );
  if (ownerAuth.id !== ownerId || ownerAuth.app_metadata?.platform_owner !== true) {
    throw new Error("platform_owner_claim_not_verified");
  }

  const financeUser = await requestJson(
    `${base}/auth/v1/admin/users/${encodeURIComponent(targetUserId)}`,
    { method: "GET", headers },
    "qa_finance_auth_user_lookup_failed",
  );
  if (financeUser.id !== targetUserId ||
      typeof financeUser.email !== "string" ||
      financeUser.email.toLowerCase() !== targetEmail ||
      !financeUser.email_confirmed_at || financeUser.app_metadata?.platform_owner === true) {
    throw new Error("qa_finance_auth_identity_mismatch_or_unconfirmed");
  }

  // Refuse identities already assigned elsewhere; permit only exact idempotent replay.
  const [priorProfiles, priorMemberships, priorAssignments, priorEmployees, priorEvents] = await Promise.all([
    rows(base, "admin_profiles", { select: "user_id,role,is_active,permissions", user_id: `eq.${targetUserId}`, limit: "3" }, headers, "preflight_admin_profiles_failed"),
    rows(base, "tenant_memberships", { select: "tenant_id,user_id,role,status,permissions", user_id: `eq.${targetUserId}`, limit: "10" }, headers, "preflight_tenant_memberships_failed"),
    rows(base, "branch_assignments", { select: "branch_id,user_id,job_position_id,employment_status", user_id: `eq.${targetUserId}`, limit: "10" }, headers, "preflight_branch_assignments_failed"),
    rows(base, "hr_employee_records", { select: "id,tenant_id,employee_user_id,employee_number,display_name_snapshot,primary_branch_id,job_position_id,employment_status", employee_user_id: `eq.${targetUserId}`, limit: "3" }, headers, "preflight_hr_employee_records_failed"),
    rows(base, "hr_employee_lifecycle_events", { select: "tenant_id,employee_user_id,branch_id,event_type,idempotency_key,new_state", tenant_id: `eq.${TENANT_ID}`, employee_user_id: `eq.${targetUserId}`, idempotency_key: `eq.qa-finance-controller-${targetUserId}`, limit: "3" }, headers, "preflight_hr_lifecycle_events_failed"),
  ]);
  const hasPriorState = priorProfiles.length + priorMemberships.length + priorAssignments.length + priorEmployees.length + priorEvents.length > 0;
  if (hasPriorState) {
    const exactReplay = priorProfiles.length === 1 &&
      priorProfiles[0].role === "branch_worker" && priorProfiles[0].is_active === true &&
      Array.isArray(priorProfiles[0].permissions) &&
      ["finance", "reports", "audit"].every((p) => priorProfiles[0].permissions.includes(p)) &&
      priorMemberships.length === 1 && priorMemberships[0].tenant_id === TENANT_ID &&
      priorMemberships[0].role === "finance" && priorMemberships[0].status === "active" &&
      priorAssignments.length === 1 && priorAssignments[0].branch_id === BRANCH_ID &&
      priorAssignments[0].job_position_id === JOB_POSITION_ID && priorAssignments[0].employment_status === "active" &&
      priorEmployees.length === 1 && priorEmployees[0].tenant_id === TENANT_ID &&
      priorEmployees[0].primary_branch_id === BRANCH_ID && priorEmployees[0].job_position_id === JOB_POSITION_ID &&
      priorEmployees[0].employee_number === `QA-FIN-${targetUserId.replaceAll("-", "").slice(0, 8).toUpperCase()}` &&
      priorEmployees[0].employment_status === "active" &&
      priorEvents.length === 1 && priorEvents[0].event_type === "hire" &&
      priorEvents[0].branch_id === BRANCH_ID && priorEvents[0].new_state?.job_position_id === JOB_POSITION_ID;
    if (!exactReplay) throw new Error("qa_finance_identity_has_conflicting_or_cross_tenant_state");
  }

  const username = `qa_fin_${targetUserId.replaceAll("-", "").slice(0, 8)}`;
  const employeeNumber = `QA-FIN-${targetUserId.replaceAll("-", "").slice(0, 8).toUpperCase()}`;
  const hiredOn = databaseDate();
  const idempotencyKey = `qa-finance-controller-${targetUserId}`;
  const originalUserMetadata = financeUser.user_metadata && typeof financeUser.user_metadata === "object"
    ? financeUser.user_metadata
    : {};
  const nextUserMetadata = {
    ...originalUserMetadata,
    username,
    hr_onboarding_idempotency_key: idempotencyKey,
  };

  let onboardingAttempted = false;
  try {
    await requestJson(
      `${base}/auth/v1/admin/users/${encodeURIComponent(targetUserId)}`,
      {
        method: "PUT",
        headers,
        body: JSON.stringify({ user_metadata: nextUserMetadata }),
      },
      "qa_finance_auth_metadata_update_failed",
    );

    onboardingAttempted = true;
    const result = await requestJson(
      `${base}/rest/v1/rpc/hr_onboard_finance_controller_atomic`,
      {
        method: "POST",
        headers,
        body: JSON.stringify({
          p_tenant_id: TENANT_ID,
          p_branch_id: BRANCH_ID,
          p_actor_user_id: ownerId,
          p_employee_user_id: targetUserId,
          p_username: username,
          p_display_name: DISPLAY_NAME,
          p_employee_number: employeeNumber,
          p_job_position_id: JOB_POSITION_ID,
          p_hired_on: hiredOn,
          p_idempotency_key: idempotencyKey,
        }),
      },
      "hr_atomic_onboarding_failed",
    );
    if (!result || result.ok !== true) throw new Error("hr_atomic_onboarding_not_confirmed");

    const replay = await requestJson(
      `${base}/rest/v1/rpc/hr_onboard_finance_controller_atomic`,
      {
        method: "POST",
        headers,
        body: JSON.stringify({
          p_tenant_id: TENANT_ID,
          p_branch_id: BRANCH_ID,
          p_actor_user_id: ownerId,
          p_employee_user_id: targetUserId,
          p_username: username,
          p_display_name: DISPLAY_NAME,
          p_employee_number: employeeNumber,
          p_job_position_id: JOB_POSITION_ID,
          p_hired_on: databaseDate(),
          p_idempotency_key: idempotencyKey,
        }),
      },
      "hr_atomic_onboarding_idempotent_replay_failed",
    );
    if (!replay || replay.ok !== true || replay.replayed !== true ||
      replay.employee_id !== result.employee_id || replay.event_id !== result.event_id) {
      throw new Error("hr_atomic_onboarding_idempotent_replay_not_confirmed");
    }

    const [profile, memberships, assignments, employees] = await Promise.all([
      rows(base, "admin_profiles", {
        select: "user_id,role,is_active,permissions,display_name",
        user_id: `eq.${targetUserId}`,
        limit: "2",
      }, headers, "verify_admin_profile_failed"),
      rows(base, "tenant_memberships", {
        select: "tenant_id,user_id,role,status,permissions",
        tenant_id: `eq.${TENANT_ID}`,
        user_id: `eq.${targetUserId}`,
        limit: "2",
      }, headers, "verify_tenant_membership_failed"),
      rows(base, "branch_assignments", {
        select: "branch_id,user_id,job_position_id,employment_status,starts_on,ends_on",
        branch_id: `eq.${BRANCH_ID}`,
        user_id: `eq.${targetUserId}`,
        job_position_id: `eq.${JOB_POSITION_ID}`,
        employment_status: "eq.active",
        limit: "2",
      }, headers, "verify_branch_assignment_failed"),
      rows(base, "hr_employee_records", {
        select: "tenant_id,employee_user_id,employee_number,display_name_snapshot,primary_branch_id,job_position_id,employment_status",
        tenant_id: `eq.${TENANT_ID}`,
        employee_user_id: `eq.${targetUserId}`,
        limit: "2",
      }, headers, "verify_hr_employee_record_failed"),
    ]);

    const valid = profile.length === 1 &&
      profile[0].role === "branch_worker" && profile[0].is_active === true &&
      Array.isArray(profile[0].permissions) &&
      ["finance", "reports", "audit"].every((permission) => profile[0].permissions.includes(permission)) &&
      memberships.length === 1 && memberships[0].role === "finance" &&
      memberships[0].status === "active" &&
      Array.isArray(memberships[0].permissions) &&
      ["finance", "reports", "audit"].every((permission) => memberships[0].permissions.includes(permission)) &&
      assignments.length === 1 && assignments[0].employment_status === "active" &&
      employees.length === 1 && employees[0].employment_status === "active" &&
      employees[0].primary_branch_id === BRANCH_ID &&
      employees[0].job_position_id === JOB_POSITION_ID &&
      employees[0].employee_number === employeeNumber &&
      employees[0].display_name_snapshot === DISPLAY_NAME;
    if (!valid) throw new Error("qa_finance_onboarding_reconciliation_failed");
    const auditEvents = await rows(base, "admin_audit_logs", { select: "actor_user_id,action,entity_type,entity_id", actor_user_id: `eq.${ownerId}`, action: "eq.hr.employee.onboarded", entity_type: "eq.hr_employee_records", entity_id: `eq.${employees[0].id}`, limit: "2" }, headers, "verify_hr_audit_event_failed");
    const lifecycleEvents = await rows(base, "hr_employee_lifecycle_events", { select: "tenant_id,employee_user_id,branch_id,event_type,idempotency_key,new_state", tenant_id: `eq.${TENANT_ID}`, employee_user_id: `eq.${targetUserId}`, idempotency_key: `eq.${idempotencyKey}`, limit: "2" }, headers, "verify_hr_lifecycle_event_failed");
    if (auditEvents.length !== 1 || lifecycleEvents.length !== 1 || lifecycleEvents[0].event_type !== "hire" || lifecycleEvents[0].branch_id !== BRANCH_ID) throw new Error("qa_finance_audit_event_reconciliation_failed");

    return {
      schema_version: 1,
      result: "pass",
      environment: "staging",
      target: "tenant_a_dlc_hq",
      auth_identity_verified: true,
      platform_owner_actor_verified: true,
      atomic_hr_rpc: "pass",
      admin_profile_rows: profile.length,
      finance_membership_rows: memberships.length,
      hq_assignment_rows: assignments.length,
      hr_employee_rows: employees.length,
      hr_lifecycle_events: lifecycleEvents.length,
      admin_audit_events: auditEvents.length,
      permissions: ["finance", "reports", "audit"],
      employee_number: employeeNumber,
      idempotent_replay: replay.replayed === true,
      business_data_created: false,
    };
  } catch (error) {
    if (!onboardingAttempted) {
      // Restore the original user metadata if the guarded HR RPC was never attempted.
      await requestJson(
        `${base}/auth/v1/admin/users/${encodeURIComponent(targetUserId)}`,
        { method: "PUT", headers, body: JSON.stringify({ user_metadata: originalUserMetadata }) },
        "qa_finance_auth_metadata_rollback_failed",
      ).catch(() => null);
    }
    throw error;
  }
}

try {
  const evidence = await main();
  await mkdir("artifacts", { recursive: true });
  await writeFile(artifactPath, `${JSON.stringify(evidence, null, 2)}\n`, { mode: 0o600 });
  console.log("QA_FINANCE_CONTROLLER_PROVISIONING=PASS");
  console.log("SCOPE=STAGING/TENANT_A/DLC-HQ");
  console.log("RECONCILIATION=1_PROFILE,1_FINANCE_MEMBERSHIP,1_HQ_ASSIGNMENT,1_HR_EMPLOYEE");
} catch (error) {
  await mkdir("artifacts", { recursive: true });
  await writeFile(artifactPath, `${JSON.stringify({
    schema_version: 1,
    result: "blocked",
    environment: "staging",
    stage: "qa_finance_controller_provisioning",
    reason: error?.message || "unknown_failure",
    business_data_created: false,
  }, null, 2)}\n`, { mode: 0o600 });
  console.error("QA_FINANCE_CONTROLLER_PROVISIONING=BLOCKED");
  console.error("REASON=", error?.message || "unknown_failure");
  process.exitCode = 1;
}
