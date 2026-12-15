import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { execFileSync, spawn } from "node:child_process";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

const projectDir = process.env.SUPABASE_PROJECT_DIR;
if (!projectDir) throw new Error("SUPABASE_PROJECT_DIR is required for local isolation acceptance.");

const statusText = execFileSync(
  "npx",
  ["--yes", "supabase@2.122.0", "--workdir", projectDir, "status", "-o", "env"],
  { cwd: projectDir, encoding: "utf8" },
);
const localValues = Object.fromEntries(statusText.split(/\r?\n/).flatMap((line) => {
  const separator = line.indexOf("=");
  if (separator < 0) return [];
  return [[line.slice(0, separator), line.slice(separator + 1).replace(/^"|"$/g, "")]];
}));
const base = localValues.API_URL;
const anonKey = localValues.ANON_KEY;
const serviceRoleKey = localValues.SERVICE_ROLE_KEY;
const localUrl = base ? new URL(base) : null;
if (!localUrl || !["127.0.0.1", "localhost"].includes(localUrl.hostname) ||
    !anonKey || !serviceRoleKey) {
  throw new Error("Refusing procurement isolation tests without a disposable local Supabase stack.");
}

const suffix = randomUUID().replaceAll("-", "").slice(0, 10);
const primaryTenantId = randomUUID();
const foreignTenantId = randomUUID();
const primaryBranchId = randomUUID();
const foreignBranchId = randomUUID();
const inventoryItemId = randomUUID();
const fixture = { users: [], tokens: [] };
const functionEnvDir = await mkdtemp(join(tmpdir(), "dlice-po-edge-env-"));
const functionEnvFile = join(functionEnvDir, "dlice-orders.env");
let edgeServer;
let edgeStdout = "";
let edgeStderr = "";

async function jsonRequest(url, { method = "GET", headers = {}, body } = {}) {
  let response;
  try {
    response = await fetch(url, {
      method,
      headers: { "content-type": "application/json", ...headers },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
  } catch (error) {
    // Convert transient local gateway socket closes into an explicit ambiguous
    // 503. Mutation callers below reconcile authoritative DB state before retry.
    if (error instanceof TypeError || error?.cause?.code === "UND_ERR_SOCKET") {
      return { status: 503, data: { error: "LOCAL_GATEWAY_SOCKET_CLOSED" }, raw: String(error) };
    }
    throw error;
  }
  const raw = await response.text();
  let data = {};
  try { data = raw ? JSON.parse(raw) : {}; } catch { data = { raw }; }
  return { status: response.status, data, raw };
}

async function serviceRequest(path, { method = "GET", body, prefer } = {}) {
  const retrySafe = method === "GET" || (method === "POST" && prefer?.includes("resolution=merge-duplicates"));
  let result;
  for (let attempt = 0; attempt <= (retrySafe ? 2 : 0); attempt++) {
    result = await jsonRequest(`${base}/rest/v1/${path}`, {
      method,
      headers: {
        apikey: serviceRoleKey,
        authorization: `Bearer ${serviceRoleKey}`,
        ...(method === "POST" ? { prefer: prefer ?? "return=representation" } : {}),
      },
      body,
    });
    if (result.status >= 200 && result.status < 300) return result.data;
    if (![502, 503, 504].includes(result.status) || attempt === (retrySafe ? 2 : 0)) break;
    await new Promise((resolve) => setTimeout(resolve, 250 * (attempt + 1)));
  }
  throw new Error(`Local fixture ${method} ${path.split("?")[0]} failed with HTTP ${result.status}: ${String(result.data.error || result.raw || "no error detail")}.`);
}

async function createUser(label, { platformOwner = false } = {}) {
  const email = `po-${label}-${suffix}-${randomUUID().slice(0, 8)}@invalid.example`;
  const password = `Local-${randomUUID()}-aA9!`;
  const result = await jsonRequest(`${base}/auth/v1/admin/users`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
    },
    body: {
      email,
      password,
      email_confirm: true,
      app_metadata: platformOwner ? { platform_owner: true } : {},
    },
  });
  if (result.status !== 200 && result.status !== 201) {
    throw new Error(`Local Auth fixture creation failed with HTTP ${result.status}.`);
  }
  const user = { id: result.data.id, email, password, label };
  fixture.users.push(user);
  return user;
}

async function signIn(user) {
  const result = await jsonRequest(`${base}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: anonKey },
    body: { email: user.email, password: user.password },
  });
  if (result.status !== 200 || !result.data.access_token) {
    throw new Error(`Local Auth fixture sign-in failed for ${user.label}.`);
  }
  fixture.tokens.push(result.data.access_token);
  return result.data.access_token;
}

async function callEdge(action, payload, token) {
  return jsonRequest(`${base}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: {
      apikey: anonKey,
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: { action, ...payload },
  });
}

async function callReadOnlyEdgeRetry(action, payload, token, maxGatewayRetries = 2) {
  // Reads have no side effects; retry transient local Supabase gateway failures.
  let result;
  for (let attempt = 0; attempt <= maxGatewayRetries; attempt++) {
    result = await callEdge(action, payload, token);
    if (![502, 503, 504].includes(result.status) || attempt === maxGatewayRetries) return result;
    await new Promise((resolve) => setTimeout(resolve, 250 * (attempt + 1)));
  }
  return result;
}

async function callIdempotentEdgeRetry(action, payload, token, maxGatewayRetries = 2) {
  // A gateway 502 can occur after the function has committed the idempotent operation.
  // Retry only the explicit same-key replay; never retry arbitrary mutation requests.
  let result;
  for (let attempt = 0; attempt <= maxGatewayRetries; attempt++) {
    result = await callEdge(action, payload, token);
    if (![502, 503, 504].includes(result.status) || attempt === maxGatewayRetries) return result;
    await new Promise((resolve) => setTimeout(resolve, 250 * (attempt + 1)));
  }
  return result;
}

function expectStatus(result, status, label) {
  assert.equal(result.status, status,
    `${label} must return HTTP ${status}; received ${result.status}: ${String(result.data.error || result.raw || "no error detail")}\nEdge stdout:\n${edgeStdout}\nEdge stderr:\n${edgeStderr}`);
}

async function expectDeniedMutationWithReconciliation(action, payload, token, { table, rowId, expectedStatus }) {
  let result = await callEdge(action, payload, token);
  if ([502, 503, 504].includes(result.status)) {
    // A gateway error is ambiguous: inspect authoritative DB state before retrying.
    const rows = await serviceRequest(table + "?select=id,status&id=eq." + encodeURIComponent(rowId));
    assert.equal(rows.length, 1, action + " must resolve to exactly one protected row after gateway error");
    assert.equal(rows[0].status, expectedStatus, action + " must not mutate the row when the gateway fails");
    await new Promise((resolve) => setTimeout(resolve, 400));
    result = await callEdge(action, payload, token);
  }
  expectStatus(result, 403, action);
  const rowsAfter = await serviceRequest(table + "?select=id,status&id=eq." + encodeURIComponent(rowId));
  assert.equal(rowsAfter.length, 1, action + " must preserve the protected row");
  assert.equal(rowsAfter[0].status, expectedStatus, action + " denied mutation must leave row status unchanged");
  return result;
}

async function expectDeniedCreateWithReconciliation(action, payload, token, { table, filter, label }) {
  let result = await callEdge(action, payload, token);
  if ([502, 503, 504].includes(result.status)) {
    // Do not retry an ambiguous create until authoritative DB state proves no row was created.
    const rows = await serviceRequest(table + "?select=id&" + filter);
    assert.equal(rows.length, 0, label + " must not create a row when the gateway returns " + result.status);
    await new Promise((resolve) => setTimeout(resolve, 400));
    result = await callEdge(action, payload, token);
  }
  expectStatus(result, 403, label);
  const rowsAfter = await serviceRequest(table + "?select=id&" + filter);
  assert.equal(rowsAfter.length, 0, label + " denied create must leave no row");
  return result;
}

async function createRequisitionWithReconciliation(payload, token) {
  const filter = [
    "requested_by=eq." + encodeURIComponent(token ? payload.__requested_by : ""),
    "branch_id=eq." + encodeURIComponent(payload.branch_id),
    "purpose=eq." + encodeURIComponent(payload.purpose),
  ].join("&");
  const query = "purchase_requisitions?select=id,status,requested_by,branch_id,purpose,needed_by&" + filter;
  const requestPayload = { ...payload };
  delete requestPayload.__requested_by;
  let result = await callEdge("erp-create-purchase-requisition", requestPayload, token);
  for (let attempt = 0; attempt < 3 && [502, 503, 504].includes(result.status); attempt++) {
    // This create RPC has no client idempotency key. Reconcile by the unique
    // per-run requester + branch + purpose tuple before considering a retry.
    const rows = await serviceRequest(query);
    assert.ok(rows.length <= 1, "A gateway failure must not create duplicate requisitions");
    if (rows.length === 1) {
      return { status: 201, data: { requisition: rows[0] }, reconciledAfterGatewayFailure: true };
    }
    await new Promise((resolve) => setTimeout(resolve, 300 * (attempt + 1)));
    result = await callEdge("erp-create-purchase-requisition", requestPayload, token);
  }
  if ([502, 503, 504].includes(result.status)) {
    const rows = await serviceRequest(query);
    assert.ok(rows.length <= 1, "A gateway failure must not create duplicate requisitions");
    if (rows.length === 1) {
      return { status: 201, data: { requisition: rows[0] }, reconciledAfterGatewayFailure: true };
    }
  }
  return result;
}

async function transitionRequisitionWithReconciliation({ id, next, token, actorId, label }) {
  const payload = { id, status: next };
  const query = "purchase_requisitions?select=id,status,approved_by,converted_purchase_order_id&id=eq." + encodeURIComponent(id);
  let result = await callEdge("erp-transition-purchase-requisition", payload, token);
  if ([502, 503, 504].includes(result.status)) {
    const rows = await serviceRequest(query);
    assert.equal(rows.length, 1, label + " must resolve to exactly one requisition after gateway failure");
    const row = rows[0];
    const alreadyCommitted = next === "approved"
      ? row.status === "approved" && row.approved_by === actorId
      : next === "converted" && row.status === "converted" && !!row.converted_purchase_order_id;
    if (alreadyCommitted) {
      result = { status: 200, data: { requisition: row }, reconciledAfterGatewayFailure: true };
    } else {
      await new Promise((resolve) => setTimeout(resolve, 500));
      result = await callEdge("erp-transition-purchase-requisition", payload, token);
    }
  }
  expectStatus(result, 200, label);
  const rowsAfter = await serviceRequest(query);
  assert.equal(rowsAfter.length, 1, label + " must leave exactly one requisition");
  assert.equal(rowsAfter[0].status, next, label + " must persist the requested status");
  if (next === "approved") {
    assert.equal(rowsAfter[0].approved_by, actorId, label + " must persist the approving Owner");
  }
  if (next === "converted") {
    assert.ok(rowsAfter[0].converted_purchase_order_id, label + " must persist the linked purchase order");
    const purchaseOrders = await serviceRequest(
      "purchase_orders?select=id,po_number,branch_id,status,approved_by&id=eq." +
      encodeURIComponent(rowsAfter[0].converted_purchase_order_id),
    );
    assert.equal(purchaseOrders.length, 1, label + " must reconcile to exactly one purchase order");
    assert.equal(purchaseOrders[0].approved_by, actorId, label + " must persist the Owner as PO approver");
    result.data.purchase_order = result.data.purchase_order || purchaseOrders[0];
    result.data.requisition = rowsAfter[0];
  }
  return result;
}

async function waitForExit(timeoutMs) {
  let timeout;
  const exited = new Promise((resolve) => edgeServer.once("exit", () => resolve(true)));
  return Promise.race([
    exited,
    new Promise((resolve) => {
      timeout = setTimeout(() => resolve(false), timeoutMs);
    }),
  ]).finally(() => clearTimeout(timeout));
}

async function waitForEdge() {
  for (let attempt = 0; attempt < 60; attempt++) {
    if (edgeServer.exitCode !== null) throw new Error("Local dlice-orders function exited before readiness.");
    try {
      const response = await callEdge("erp-list-purchase-orders", {}, "");
      if (response.status === 401) return;
    } catch {
      await new Promise((resolve) => setTimeout(resolve, 1000));
      continue;
    }
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  throw new Error("Local dlice-orders function did not become ready.");
}

async function seed() {
  const platformOwner = await createUser("platform-owner", { platformOwner: true });
  const primaryRequester = await createUser("requester-a");
  const foreignRequester = await createUser("requester-b");
  const primaryFinance = await createUser("finance-a");
  const foreignFinance = await createUser("finance-b");
  const primaryTenantOwner = await createUser("primary-tenant-owner");
  const foreignTenantOwner = await createUser("foreign-tenant-owner");
  const additionalForeignTenantOwner = await createUser("additional-foreign-tenant-owner");

  const users = [
    { user: platformOwner, role: "owner", permissions: ["*"] },
    { user: primaryRequester, role: "sales_admin", permissions: [] },
    { user: foreignRequester, role: "sales_admin", permissions: [] },
    { user: primaryFinance, role: "sales_admin", permissions: [] },
    { user: foreignFinance, role: "sales_admin", permissions: [] },
    { user: primaryTenantOwner, role: "owner", permissions: [] },
    { user: foreignTenantOwner, role: "owner", permissions: [] },
    { user: additionalForeignTenantOwner, role: "owner", permissions: [] },
  ];
  await serviceRequest("tenants", {
    method: "POST",
    body: [
      { id: primaryTenantId, slug: `po-scope-primary-${suffix}`, legal_name: `PO Scope Primary ${suffix}`, status: "active", plan_code: "starter" },
      { id: foreignTenantId, slug: `po-scope-foreign-${suffix}`, legal_name: `PO Scope Foreign ${suffix}`, status: "active", plan_code: "starter" },
    ],
  });
  await serviceRequest("branches", {
    method: "POST",
    body: [
      { id: primaryBranchId, tenant_id: primaryTenantId, code: `POQA${suffix.toUpperCase()}P`, name: "Local PO Primary Branch", status: "active" },
      { id: foreignBranchId, tenant_id: foreignTenantId, code: `POQA${suffix.toUpperCase()}F`, name: "Local PO Foreign Branch", status: "active" },
    ],
  });
  await serviceRequest("admin_profiles", {
    method: "POST",
    body: users.map(({ user, role, permissions }) => ({
      user_id: user.id,
      role,
      display_name: `Local ${user.label}`,
      is_active: true,
      permissions,
    })),
  });
  await serviceRequest("tenant_memberships", {
    method: "POST",
    body: [
      { tenant_id: primaryTenantId, user_id: primaryRequester.id, role: "branch_manager", permissions: ["procurement"], status: "active" },
      { tenant_id: primaryTenantId, user_id: primaryFinance.id, role: "finance", permissions: ["finance"], status: "active" },
      { tenant_id: primaryTenantId, user_id: primaryTenantOwner.id, role: "tenant_owner", permissions: ["branches"], status: "active" },
      { tenant_id: foreignTenantId, user_id: foreignRequester.id, role: "branch_manager", permissions: ["procurement"], status: "active" },
      { tenant_id: foreignTenantId, user_id: foreignFinance.id, role: "finance", permissions: ["finance"], status: "active" },
      { tenant_id: foreignTenantId, user_id: foreignTenantOwner.id, role: "tenant_owner", permissions: ["branches"], status: "active" },
      { tenant_id: foreignTenantId, user_id: additionalForeignTenantOwner.id, role: "tenant_owner", permissions: ["branches"], status: "active" },
    ],
  });

  const procurementPositions = await serviceRequest("job_positions?select=id&code=eq.procurement_officer");
  const financePositions = await serviceRequest("job_positions?select=id&code=eq.finance_controller");
  assert.equal(procurementPositions.length, 1);
  assert.equal(financePositions.length, 1);
  await serviceRequest("branch_assignments", {
    method: "POST",
    body: [
      { branch_id: primaryBranchId, user_id: primaryRequester.id, job_position_id: procurementPositions[0].id, employment_status: "active", starts_on: new Date().toISOString().slice(0, 10), assigned_by: primaryTenantOwner.id },
      { branch_id: primaryBranchId, user_id: primaryFinance.id, job_position_id: financePositions[0].id, employment_status: "active", starts_on: new Date().toISOString().slice(0, 10), assigned_by: primaryTenantOwner.id },
      { branch_id: foreignBranchId, user_id: foreignRequester.id, job_position_id: procurementPositions[0].id, employment_status: "active", starts_on: new Date().toISOString().slice(0, 10), assigned_by: foreignTenantOwner.id },
      { branch_id: foreignBranchId, user_id: foreignFinance.id, job_position_id: financePositions[0].id, employment_status: "active", starts_on: new Date().toISOString().slice(0, 10), assigned_by: foreignTenantOwner.id },
    ],
  });
  await serviceRequest("inventory_items", {
    method: "POST",
    body: {
      id: inventoryItemId,
      sku: `PO-${suffix}`,
      name: "Local PO Ingredient",
      unit: "kg",
      category: "food",
      is_active: true,
    },
  });
  // Requisition creation requires an explicit tenant catalog mapping. Keep the
  // fixture tenant-scoped and auditable rather than relying on a global item row.
  await serviceRequest("tenant_inventory_catalog", {
    method: "POST",
    body: {
      tenant_id: foreignTenantId,
      inventory_item_id: inventoryItemId,
      is_active: true,
      mapping_source: "owner_approved_explicit",
      mapping_evidence_reference: `runtime-fixture-owner-approval:${suffix}`,
      mapped_by: foreignTenantOwner.id,
    },
  });

  // Requisition creation requires a tenant-published inventory catalog mapping.
  await serviceRequest("tenant_inventory_catalog?on_conflict=tenant_id,inventory_item_id", {
    method: "POST",
    prefer: "resolution=merge-duplicates,return=representation",
    body: {
      tenant_id: foreignTenantId,
      inventory_item_id: inventoryItemId,
      is_active: true,
      mapping_source: "owner_approved_explicit",
      mapping_evidence_reference: `runtime-fixture-owner-approval:${suffix}`,
      mapped_by: foreignTenantOwner.id,
    },
  });

  return { platformOwner, primaryRequester, foreignRequester, primaryFinance, foreignFinance, primaryTenantOwner, foreignTenantOwner, additionalForeignTenantOwner };
}

try {
  const users = await seed();
  const ownerToken = await signIn(users.platformOwner);
  const primaryRequesterToken = await signIn(users.primaryRequester);
  const foreignRequesterToken = await signIn(users.foreignRequester);
  const primaryFinanceToken = await signIn(users.primaryFinance);
  const foreignFinanceToken = await signIn(users.foreignFinance);
  const primaryTenantOwnerToken = await signIn(users.primaryTenantOwner);
  const foreignTenantOwnerToken = await signIn(users.foreignTenantOwner);
  const additionalForeignTenantOwnerToken = await signIn(users.additionalForeignTenantOwner);

  await writeFile(functionEnvFile, [
    `SUPABASE_URL=${base}`,
    `SUPABASE_ANON_KEY=${anonKey}`,
    `SUPABASE_SERVICE_ROLE_KEY=${serviceRoleKey}`,
    "DLICE_EDGE_DIAGNOSTICS=1",
    `DLICE_PLATFORM_OWNER_USER_IDS=${users.platformOwner.id}`,
    "",
  ].join("\n"), { mode: 0o600 });
  edgeServer = spawn("npx", [
    "--yes", "supabase@2.122.0", "--workdir", projectDir,
    "functions", "serve", "dlice-orders", "--no-verify-jwt", "--env-file", functionEnvFile,
  ], { cwd: projectDir, stdio: ["ignore", "pipe", "pipe"], detached: true });
  const appendSafeLog = (current, chunk) => (current + String(chunk)
    .replace(/Bearer\s+[^\s]+/gi, "Bearer [redacted]")
    .replace(/(SUPABASE_[A-Z0-9_]+)=([^\s]+)/g, "$1=[redacted]"))
    .slice(-6000);
  edgeServer.stdout?.setEncoding("utf8");
  edgeServer.stderr?.setEncoding("utf8");
  edgeServer.stdout?.on("data", (chunk) => { edgeStdout = appendSafeLog(edgeStdout, chunk); });
  edgeServer.stderr?.on("data", (chunk) => { edgeStderr = appendSafeLog(edgeStderr, chunk); });
  await waitForEdge();

  expectStatus(await callReadOnlyEdgeRetry("erp-list-purchase-orders", { branch_id: foreignBranchId }, foreignFinanceToken), 200, "Foreign tenant Finance PO listing");
  expectStatus(await callReadOnlyEdgeRetry("erp-list-purchase-orders", { branch_id: foreignBranchId }, primaryFinanceToken), 403, "Primary tenant Finance cross-tenant PO listing");
  await expectDeniedCreateWithReconciliation("erp-create-purchase-requisition", {
    branch_id: foreignBranchId,
    purpose: "Local tenant isolation requisition",
    needed_by: new Date().toISOString().slice(0, 10),
    items: [{ inventory_item_id: inventoryItemId, quantity: 1, estimated_unit_cost_idr: 100 }],
  }, primaryRequesterToken, {
    table: "purchase_requisitions",
    filter: "requested_by=eq." + encodeURIComponent(users.primaryRequester.id) + "&branch_id=eq." + encodeURIComponent(foreignBranchId),
    label: "Primary tenant cross-tenant requisition creation",
  });
  const created = await createRequisitionWithReconciliation({
    branch_id: foreignBranchId,
    purpose: "Local tenant isolation requisition",
    needed_by: new Date().toISOString().slice(0, 10),
    items: [{ inventory_item_id: inventoryItemId, quantity: 1, estimated_unit_cost_idr: 100 }],
    __requested_by: users.foreignRequester.id,
  }, foreignRequesterToken);
  expectStatus(created, 201, "Foreign tenant requisition creation");
  const requisitionId = created.data.requisition?.id;
  assert.ok(requisitionId);

  expectStatus(await callIdempotentEdgeRetry("erp-create-purchase-order-approval-policy", {
    branch_id: foreignBranchId,
    category_id: "food",
    min_amount_idr: 0,
    max_amount_idr: 2000000,
    priority: 1,
    required_role: "finance",
    required_approvals: 1,
    idempotency_key: `po-policy-cross-tenant-${suffix}`,
  }, primaryTenantOwnerToken), 403, "Primary tenant owner cross-tenant policy creation");
  const policyIdempotencyKey = `po-policy-create-${suffix}`;
  const policyInput = {
    branch_id: foreignBranchId,
    category_id: "food",
    min_amount_idr: 0,
    max_amount_idr: 2000000,
    priority: 1,
    required_role: "finance",
    required_approvals: 1,
    idempotency_key: policyIdempotencyKey,
  };
  const policyCreated = await callIdempotentEdgeRetry("erp-create-purchase-order-approval-policy", policyInput, foreignTenantOwnerToken);
  assert.ok([200, 201].includes(policyCreated.status),
    `Foreign tenant owner policy creation must return HTTP 200/201; received ${policyCreated.status}: ${JSON.stringify(policyCreated.data)}`);
  const policyId = policyCreated.data.policy?.policy_id;
  assert.ok(policyId);
  assert.equal(policyCreated.data.policy?.created, policyCreated.status === 201);
  const policyRetry = await callIdempotentEdgeRetry("erp-create-purchase-order-approval-policy", policyInput, foreignTenantOwnerToken);
  expectStatus(policyRetry, 200, "Foreign tenant idempotent policy creation retry");
  assert.equal(policyRetry.data.policy?.policy_id, policyId);
  assert.equal(policyRetry.data.policy?.created, false);
  const policyList = await callReadOnlyEdgeRetry("erp-list-purchase-order-approval-policies", { branch_id: foreignBranchId }, foreignTenantOwnerToken);
  expectStatus(policyList, 200, "Foreign tenant branch-scoped PO policy listing");
  assert.equal(policyList.data.policies?.filter((policy) => policy.id === policyId).length, 1);
  expectStatus(await callReadOnlyEdgeRetry("erp-list-purchase-order-approval-policies", { branch_id: foreignBranchId }, primaryTenantOwnerToken), 403,
    "Primary tenant owner cross-tenant PO policy listing");
  await expectDeniedMutationWithReconciliation("erp-approve-purchase-order-approval-policy", {
    policy_id: policyId,
  }, primaryTenantOwnerToken, {
    table: "procurement_purchase_order_approval_policies",
    rowId: policyId,
    expectedStatus: "draft",
  });
  expectStatus(await callEdge("erp-approve-purchase-order-approval-policy", { policy_id: policyId }, additionalForeignTenantOwnerToken), 200,
    "independent Foreign tenant owner policy approval");
  const approvedPolicyList = await callReadOnlyEdgeRetry("erp-list-purchase-order-approval-policies", { branch_id: foreignBranchId }, additionalForeignTenantOwnerToken);
  expectStatus(approvedPolicyList, 200, "Foreign tenant policy listing after approval");
  assert.equal(approvedPolicyList.data.policies?.find((policy) => policy.id === policyId)?.status, "approved");

  expectStatus(await callEdge("erp-transition-purchase-requisition", {
    id: requisitionId,
    status: "submitted",
  }, foreignRequesterToken), 200, "Foreign tenant requester submission");
  await expectDeniedMutationWithReconciliation("erp-transition-purchase-requisition", {
    id: requisitionId,
    status: "cancelled",
  }, primaryRequesterToken, {
    table: "purchase_requisitions",
    rowId: requisitionId,
    expectedStatus: "submitted",
  });
  await transitionRequisitionWithReconciliation({
    id: requisitionId,
    next: "approved",
    token: ownerToken,
    actorId: users.platformOwner.id,
    label: "Platform Owner requisition approval",
  });
  const converted = await transitionRequisitionWithReconciliation({
    id: requisitionId,
    next: "converted",
    token: ownerToken,
    actorId: users.platformOwner.id,
    label: "Platform Owner requisition conversion",
  });
  const purchaseOrderId = converted.data.purchase_order?.id;
  assert.ok(purchaseOrderId);

  const listed = await callEdge("erp-list-purchase-orders", { branch_id: foreignBranchId }, foreignRequesterToken);
  expectStatus(listed, 200, "Foreign tenant requester PO listing");
  const purchaseOrder = listed.data.purchase_orders?.find((po) => po.id === purchaseOrderId);
  assert.ok(purchaseOrder, "Foreign tenant requester must see the generated PO");
  expectStatus(await callEdge("erp-update-purchase-order", {
    id: purchaseOrderId,
    status: "submitted",
    expected_version: purchaseOrder.version,
    idempotency_key: `po-cross-tenant-${suffix}`,
  }, primaryRequesterToken), 403, "Primary tenant cross-tenant PO transition");
  expectStatus(await callEdge("erp-update-purchase-order", {
    id: purchaseOrderId,
    status: "submitted",
    expected_version: purchaseOrder.version,
    idempotency_key: `po-submit-${suffix}`,
  }, foreignRequesterToken), 200, "Foreign tenant requester PO submission");
  expectStatus(await callEdge("erp-update-purchase-order", {
    id: purchaseOrderId,
    status: "approved",
    expected_version: purchaseOrder.version + 1,
    idempotency_key: `po-finance-${suffix}`,
    reason: "Local independent Finance approval",
  }, foreignFinanceToken), 200, "Foreign tenant Finance PO approval");
  expectStatus(await callEdge("erp-update-purchase-order", {
    id: purchaseOrderId,
    status: "ordered",
    expected_version: purchaseOrder.version + 2,
    idempotency_key: `po-issue-${suffix}`,
  }, foreignRequesterToken), 200, "Foreign tenant requester PO issue");

  console.log("PASS local Foreign tenant/Finance PO positive path and cross-tenant denial probes.");
} finally {
  if (edgeServer && edgeServer.exitCode === null && edgeServer.signalCode === null) {
    try {
      process.kill(-edgeServer.pid, "SIGTERM");
    } catch (error) {
      if (error.code !== "ESRCH") throw error;
    }
    if (!(await waitForExit(5000))) {
      process.kill(-edgeServer.pid, "SIGKILL");
      if (!(await waitForExit(5000))) {
        throw new Error("Local dlice-orders function did not stop after the isolation tests.");
      }
    }
  }
  for (const token of fixture.tokens) {
    await jsonRequest(`${base}/auth/v1/logout`, {
      method: "POST",
      headers: { apikey: anonKey, authorization: `Bearer ${token}` },
    }).catch(() => {});
  }
  await rm(functionEnvDir, { recursive: true, force: true });
}
