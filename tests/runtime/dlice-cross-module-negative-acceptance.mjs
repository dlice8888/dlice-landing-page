// Read-only cross-module acceptance for current Staging QA identities.
// Mutation probes send no valid business payload. While the global release gate is closed,
// HTTP 423 is an expected BLOCKED result: authorization is not evaluated and no business
// record is created. Do not label this as an authorization denial or as PASS.
import { performance } from "node:perf_hooks";
import { tokenForExistingUser, revokeLocalSession } from "./staging-passwordless-auth.mjs";
import { isServiceRoleKey, serviceRoleHeaders } from "./supabase-api-key.mjs";

const base = process.env.STAGING_SUPABASE_URL?.replace(/\/$/, "");
const publicKey = process.env.STAGING_SUPABASE_ANON_KEY;
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const userId = process.env.STAGING_BRANCH_MANAGER_USER_ID;
const financeUserId = process.env.STAGING_FINANCE_USER_ID;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const impossibleId = "00000000-0000-0000-0000-000000000000";
const results = [];
// Read-only P2P, O2C fulfillment and Finance settlement listing are certified
// independently with branch/tenant-scoped authorization. Finance mutations and
// other uncertified tenant-sensitive writes must remain fail-closed with HTTP 423.
const EXPECTED_CLOSED_GATE_HTTP_STATUS = 423;
let token = null;
let financeToken = null;

function emit(id, status, actualResult, evidence = {}, start = performance.now()) {
  const row = {
    probeId: id,
    timestamp: new Date().toISOString(),
    status,
    actualResult,
    evidence,
    durationMs: Math.max(0, Math.round(performance.now() - start)),
    executed: true,
    authorizationEvaluated: status !== "BLOCKED",
    secretValuesPrinted: false,
  };
  results.push(row);
  console.log(JSON.stringify(row));
}
async function rows(table, params) {
  const query = new URLSearchParams(params);
  const response = await fetch(base + "/rest/v1/" + table + "?" + query, {
    headers: { ...serviceRoleHeaders(serviceRoleKey), accept: "application/json" },
    redirect: "manual",
  });
  const data = await response.json().catch(() => null);
  if (!response.ok || !Array.isArray(data)) throw new Error("staging_read_failed_" + table + "_" + response.status);
  return data;
}
async function invoke(body, accessToken = token) {
  const response = await fetch(base + "/functions/v1/dlice-orders", {
    method: "POST",
    headers: { apikey: publicKey, authorization: "Bearer " + accessToken, "content-type": "application/json" },
    body: JSON.stringify(body),
    redirect: "manual",
  });
  const raw = await response.text();
  let payload = null;
  try { payload = raw ? JSON.parse(raw) : null; } catch {}
  return { status: response.status, payload };
}
async function runBranchList(id, action, resultKey, ownBranch, foreignBranch, expectedMode = "gate-closed") {
  const start = performance.now();
  const [own, foreign] = await Promise.all([
    invoke({ action, branch_id: ownBranch }),
    invoke({ action, branch_id: foreignBranch }),
  ]);
  const ownRows = own.payload?.[resultKey];
  const gateClosedForBoth = own.status === EXPECTED_CLOSED_GATE_HTTP_STATUS &&
    foreign.status === EXPECTED_CLOSED_GATE_HTTP_STATUS;
  const ownScoped = Array.isArray(ownRows) && ownRows.every((row) => row.branch_id === ownBranch);
  const branchScopedPass = own.status === 200 && ownScoped && foreign.status === 403;
  const pass = expectedMode === "branch-scoped" ? branchScopedPass : gateClosedForBoth;
  const outcome = pass ? (expectedMode === "gate-closed" ? "BLOCKED" : "PASS") : "FAIL";
  emit(id, outcome,
    expectedMode === "branch-scoped"
      ? "Certified branch-scoped read allows own branch and denies foreign tenant"
      : "Tenant-sensitive branch reads remain locked by the global fail-closed release gate; branch-scope authorization is not evaluated while locked",
    {
      ownHttpStatus: own.status,
      ownRowCount: Array.isArray(ownRows) ? ownRows.length : null,
      ownRowsBranchScoped: expectedMode === "branch-scoped" ? ownScoped : null,
      foreignHttpStatus: foreign.status,
      foreignBranchDenied: expectedMode === "branch-scoped" ? foreign.status === 403 : null,
      releaseGateClosedForBoth: expectedMode === "gate-closed" ? gateClosedForBoth : null,
      branchScopeAuthorization: expectedMode === "branch-scoped"
        ? (branchScopedPass ? "PASS" : "FAIL")
        : "NOT_EVALUATED_WHILE_GATE_CLOSED",
    }, start);
}
async function main() {
  const missing = [
    ["STAGING_SUPABASE_URL", base],
    ["STAGING_SUPABASE_ANON_KEY", publicKey],
    ["STAGING_SUPABASE_SERVICE_ROLE_KEY", serviceRoleKey],
    ["STAGING_BRANCH_MANAGER_USER_ID", userId],
    ["STAGING_FINANCE_USER_ID", financeUserId],
  ].filter(([, value]) => !value || !String(value).trim()).map(([name]) => name);
  let correctTarget = false;
  try { const url = new URL(base); correctTarget = url.protocol === "https:" && url.hostname === "higoadrzxnhzbbwhdbmh.supabase.co"; } catch {}
  if (missing.length || !correctTarget || !uuid.test(userId || "") || !isServiceRoleKey(serviceRoleKey) ||
      !publicKey || publicKey.startsWith("sb_secret_")) {
    emit("CONFIG", "BLOCKED", "Staging credential or target preflight failed", { missing, correctTarget, valuesPrinted: false });
    console.log(JSON.stringify({ probeId: "SUMMARY", status: "FAIL", pass: 0, fail: 0, blocked: 1, required: 11, secretValuesPrinted: false }));
    process.exitCode = 2;
    return;
  }
  try {
    token = (await tokenForExistingUser({ baseUrl: base, publicKey, serviceRoleKey, userId })).accessToken;
    const memberships = await rows("tenant_memberships", {
      select: "id,tenant_id,role,permissions,status",
      user_id: "eq." + userId,
      status: "eq.active",
    });
    const validMemberships = memberships.filter((item) =>
      item.role === "branch_manager" && Array.isArray(item.permissions) &&
      item.permissions.includes("orders") && item.permissions.includes("procurement")
    );
    if (!validMemberships.length) throw new Error("active_branch_manager_orders_procurement_membership_required");
    const assignments = await rows("branch_assignments", {
      select: "branch_id,employment_status,starts_on,ends_on",
      user_id: "eq." + userId,
      employment_status: "eq.active",
    });
    const today = new Date().toISOString().slice(0, 10);
    const validAssignments = assignments.filter((item) => item.starts_on <= today && (!item.ends_on || item.ends_on >= today));
    const allBranches = await rows("branches", { select: "id,tenant_id,status", status: "eq.active", limit: "1000" });
    const membershipTenantIds = new Set(validMemberships.map((item) => item.tenant_id));
    const own = allBranches.find((branch) =>
      validAssignments.some((assignment) => assignment.branch_id === branch.id) &&
      membershipTenantIds.has(branch.tenant_id)
    );
    const foreign = allBranches.find((branch) => !membershipTenantIds.has(branch.tenant_id));
    if (!own || !foreign) throw new Error("active_assigned_and_foreign_tenant_branches_required");
    emit("FIXTURE", "PASS", "Existing Branch Manager membership and assigned/foreign branches verified", {
      membershipCount: validMemberships.length,
      assignmentCount: validAssignments.length,
      ownBranchConfigured: true,
      foreignTenantBranchConfigured: true,
      permissionKeys: ["orders", "procurement"],
    });

    // P2P purchase-order listing is explicitly tenant/branch-scoped and remains
    // certified: own branch 200, foreign tenant 403.
    await runBranchList("P2P-BRANCH-SCOPE", "erp-list-purchase-orders", "purchase_orders", own.id, foreign.id, "branch-scoped");
    // O2C fulfillment listing is read-only and applies branchAccess plus an explicit branch filter.
    await runBranchList("O2C-BRANCH-SCOPE", "erp-list-fulfillment-orders", "orders", own.id, foreign.id, "branch-scoped");

    // Finance listing uses a separate existing Finance identity and must be limited
    // to tenants where membership permissions and an active Finance Head Office assignment agree.
    financeToken = (await tokenForExistingUser({
      baseUrl: base, publicKey, serviceRoleKey, userId: financeUserId,
    })).accessToken;
    const [financeProfiles, financeMemberships, financeAssignments] = await Promise.all([
      rows("admin_profiles", { select: "user_id,role,is_active", user_id: "eq." + financeUserId }),
      rows("tenant_memberships", { select: "tenant_id,role,permissions,status", user_id: "eq." + financeUserId, status: "eq.active" }),
      rows("branch_assignments", {
        select: "branch_id,employment_status,starts_on,ends_on,branches!inner(tenant_id),job_positions!inner(is_head_office,default_permissions)",
        user_id: "eq." + financeUserId, employment_status: "eq.active",
      }),
    ]);
    const financeProfile = financeProfiles[0];
    // Global admin_profiles.permissions are deliberately empty for workforce users.
    // Finance authorization comes only from active tenant membership + HQ job assignment.
    if (!financeProfile || financeProfile.is_active !== true || financeProfile.role !== "branch_worker") {
      throw new Error("active_finance_workforce_profile_required");
    }
    const financeMembershipTenantIds = new Set(financeMemberships
      .filter(m => m.status === "active" && m.role === "finance" && Array.isArray(m.permissions) &&
        (m.permissions.includes("finance") || m.permissions.includes("*")))
      .map(m => m.tenant_id));
    const financeToday = new Date().toISOString().slice(0,10);
    const financeTenantIds = new Set();
    for (const assignment of financeAssignments) {
      if (assignment.starts_on > financeToday || (assignment.ends_on && assignment.ends_on < financeToday)) continue;
      const branch = Array.isArray(assignment.branches) ? assignment.branches[0] : assignment.branches;
      const position = Array.isArray(assignment.job_positions) ? assignment.job_positions[0] : assignment.job_positions;
      if (branch?.tenant_id && financeMembershipTenantIds.has(branch.tenant_id) &&
          position?.is_head_office === true && Array.isArray(position.default_permissions) &&
          position.default_permissions.includes("finance")) financeTenantIds.add(branch.tenant_id);
    }
    const financeTenantId = [...financeTenantIds][0];
    const foreignFinanceBranch = allBranches.find(b => !financeTenantIds.has(b.tenant_id));
    if (!financeTenantId || !foreignFinanceBranch) throw new Error("finance_hq_and_foreign_tenant_fixtures_required");
    const managerFinance = await invoke({ action: "erp-list-settlements" });
    emit("FINANCE-MANAGER-DENY", managerFinance.status === 403 ? "PASS" : "FAIL",
      "Branch Manager is denied Finance settlement listing by role-specific Finance authorization",
      { httpStatus: managerFinance.status, expectedHttpStatus: 403, financeDataReturned: false });
    const ownFinance = await invoke({ action: "erp-list-settlements", tenant_id: financeTenantId }, financeToken);
    const ownSettlements = ownFinance.payload?.settlements;
    const ownFinancePass = ownFinance.status === 200 && Array.isArray(ownSettlements) &&
      ownSettlements.every(row => row.tenant_id === financeTenantId);
    emit("FINANCE-OWN-TENANT-READ", ownFinancePass ? "PASS" : "FAIL",
      "Finance Head Office can list settlements only for its authorized tenant",
      { httpStatus: ownFinance.status, ownTenantOnly: ownFinancePass,
        rowCount: Array.isArray(ownSettlements) ? ownSettlements.length : null,
        authorizedTenantCount: financeTenantIds.size });
    const foreignFinance = await invoke({ action: "erp-list-settlements", tenant_id: foreignFinanceBranch.tenant_id }, financeToken);
    emit("FINANCE-FOREIGN-TENANT-DENY", foreignFinance.status === 403 ? "PASS" : "FAIL",
      "Finance Head Office cannot list settlement data from a foreign tenant",
      { httpStatus: foreignFinance.status, expectedHttpStatus: 403, foreignTenantDenied: foreignFinance.status === 403 });

    const financeMutations = [
      ["FINANCE-CREATE-SETTLEMENT-DENY", { action: "erp-create-settlement" }],
      ["FINANCE-CREATE-CASH-DENY", { action: "erp-create-cash-reconciliation" }],
    ];
    for (const [id, body] of financeMutations) {
      const start = performance.now();
      const result = await invoke(body);
      emit(id, result.status === EXPECTED_CLOSED_GATE_HTTP_STATUS ? "BLOCKED" : "FAIL",
        "Finance mutation remains fail-closed by the release gate; no settlement or cash reconciliation write is permitted by this read-only acceptance",
        {
          httpStatus: result.status,
          expectedClosedGateHttpStatus: EXPECTED_CLOSED_GATE_HTTP_STATUS,
          releaseGateClosed: result.status === EXPECTED_CLOSED_GATE_HTTP_STATUS,
          noBusinessPayloadProvided: true,
          noValidWritePayloadSent: true,
        }, start);
    }

    const noops = [
      ["P2P-RECEIVE-UNKNOWN-ID", { action: "erp-receive-purchase-order", purchase_order_id: impossibleId, receipt_number: "NOOP-NEGATIVE-ACCEPTANCE", items: [] }],
      ["O2C-UPDATE-UNKNOWN-ID", { action: "erp-update-fulfillment", order_id: impossibleId, fulfillment_status: "accepted", notes: "negative acceptance; impossible ID" }],
      ["STOCK-TRANSFER-UNKNOWN-ID", { action: "erp-transition-stock-transfer", transfer_id: impossibleId, transition: "approve" }],
      ["STOCK-COUNT-UNKNOWN-ID", { action: "erp-post-stock-count", count_id: impossibleId }],
    ];
    for (const [id, body] of noops) {
      const start = performance.now();
      const result = await invoke(body);
      emit(id, result.status === EXPECTED_CLOSED_GATE_HTTP_STATUS ? "BLOCKED" : "FAIL",
        "Tenant-sensitive mutation remains blocked by the closed release gate before target-record lookup; unknown-ID behavior is not evaluated while locked",
        {
          httpStatus: result.status,
          expectedClosedGateHttpStatus: EXPECTED_CLOSED_GATE_HTTP_STATUS,
          releaseGateClosed: result.status === EXPECTED_CLOSED_GATE_HTTP_STATUS,
          impossibleIdUsed: true,
          targetRecordLookup: "NOT_REACHED_WHILE_GATE_CLOSED",
          responseBodyPrinted: false,
        }, start);
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : "unknown_error";
    const financeFixtureMissing = [
      "active_finance_workforce_profile_required",
      "finance_hq_and_foreign_tenant_fixtures_required",
    ].includes(message);
    emit("PREFLIGHT", financeFixtureMissing ? "BLOCKED" : "FAIL", message, { noSecretsLogged: true });
  } finally {
    if (token) {
      try { await revokeLocalSession({ baseUrl: base, publicKey, accessToken: token }); }
      catch { emit("SESSION-CLEANUP", "FAIL", "Temporary Branch Manager QA session revocation could not be confirmed", { tokenPrinted: false }); }
    }
    if (financeToken) {
      try { await revokeLocalSession({ baseUrl: base, publicKey, accessToken: financeToken }); }
      catch { emit("SESSION-CLEANUP", "FAIL", "Temporary Finance QA session revocation could not be confirmed", { tokenPrinted: false }); }
    }
  }
  const required = results.filter((item) => item.probeId !== "CONFIG" && item.probeId !== "FIXTURE" && item.probeId !== "PREFLIGHT" && item.probeId !== "SESSION-CLEANUP");
  const pass = required.filter((item) => item.status === "PASS").length;
  const fail = required.filter((item) => item.status === "FAIL").length;
  const blocked = results.filter((item) => item.status === "BLOCKED").length;
  const preflightFailed = results.some((item) =>
    (item.probeId === "PREFLIGHT" && item.status === "FAIL") ||
    (item.probeId === "SESSION-CLEANUP" && item.status === "FAIL")
  );
  const ok = required.length === 11 && pass === 11 && fail === 0 && blocked === 0 && !preflightFailed;
  const status = ok ? "PASS" : (fail === 0 && blocked > 0 && !preflightFailed ? "BLOCKED" : "FAIL");
  console.log(JSON.stringify({ probeId: "SUMMARY", timestamp: new Date().toISOString(), status, pass, fail, blocked, skipped: 0, required: 11, secretValuesPrinted: false }));
  if (!ok) process.exitCode = status === "BLOCKED" ? 2 : 1;
}
await main();
