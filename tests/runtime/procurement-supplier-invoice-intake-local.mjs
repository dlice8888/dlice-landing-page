import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import { isServiceRoleKey } from "./supabase-api-key.mjs";

const projectDir = process.env.LOCAL_SUPABASE_PROJECT_DIR;
if (!projectDir || process.env.LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes") {
  console.error(JSON.stringify({
    probe: "LOCAL_PROCUREMENT_SUPPLIER_INVOICE_INTAKE",
    status: "BLOCKED",
    reason: "disposable_local_stack_confirmation_required",
    secretsPrinted: false,
  }));
  process.exit(2);
}

const statusOutput = execFileSync("npx", ["--yes", "supabase@2.122.0", "status", "-o", "env"], {
  cwd: projectDir,
  encoding: "utf8",
});
const local = Object.fromEntries(statusOutput.split(/\r?\n/).flatMap((line) => {
  const match = line.match(/^([A-Z0-9_]+)=(.*)$/);
  return match ? [[match[1], match[2].replace(/^"|"$/g, "")]] : [];
}));
const apiUrl = new URL(local.API_URL);
assert.ok(["127.0.0.1", "localhost", "::1"].includes(apiUrl.hostname), "runtime probe requires loopback Supabase");
assert.ok(local.ANON_KEY && local.REST_URL && isServiceRoleKey(local.SERVICE_ROLE_KEY),
  "runtime probe requires valid local Supabase credentials");

const api = local.API_URL.replace(/\/$/, "");
const serviceHeaders = {
  apikey: local.SERVICE_ROLE_KEY,
  authorization: `Bearer ${local.SERVICE_ROLE_KEY}`,
  "content-type": "application/json",
};

async function requestJson(url, options = {}) {
  const response = await fetch(url, options);
  const text = await response.text();
  let body = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = null;
  }
  return { response, body };
}

async function insertFixture(table, rows) {
  const { response, body } = await requestJson(`${local.REST_URL}/${table}`, {
    method: "POST",
    headers: { ...serviceHeaders, Prefer: "return=representation" },
    body: JSON.stringify(rows),
  });
  assert.ok(response.ok, `local fixture insert failed for ${table}: HTTP ${response.status}`);
  return body;
}

async function createAuthUser(id, email, password) {
  const { response, body } = await requestJson(`${api}/auth/v1/admin/users`, {
    method: "POST",
    headers: serviceHeaders,
    body: JSON.stringify({ id, email, password, email_confirm: true }),
  });
  assert.ok(response.ok && body?.id === id, `local auth fixture create failed: HTTP ${response.status}`);
}

async function login(email, password) {
  const { response, body } = await requestJson(`${api}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  assert.equal(response.status, 200, `local test identity login failed: HTTP ${response.status}`);
  return body.access_token;
}

async function edgeCall(token, payload) {
  let result = null;
  // The local Edge Runtime may return a transient gateway 502 while its isolate
  // finishes cold-starting. Retry only 502, bounded to six total attempts; all
  // application responses (including 4xx/5xx from the handler) are returned as-is.
  for (let attempt = 0; attempt < 6; attempt += 1) {
    result = await requestJson(`${api}/functions/v1/dlice-orders`, {
      method: "POST",
      headers: { apikey: local.ANON_KEY, authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    if (result.response.status !== 502 || attempt === 5) return result;
    await new Promise((resolve) => setTimeout(resolve, 300 * (attempt + 1)));
  }
  return result;
}

const suffix = randomUUID().replaceAll("-", "").slice(0, 12);
const tenantA = randomUUID();
const tenantB = randomUUID();
const branchA = randomUUID();
const branchB = randomUUID();
const supplierA = randomUUID();
const purchaseOrderA = randomUUID();
const userA = randomUUID();
const userB = randomUUID();
const emailA = `invoice-a-${suffix}@invalid.example`;
const emailB = `invoice-b-${suffix}@invalid.example`;
const passwordA = `${randomUUID()}Aa1!`;
const passwordB = `${randomUUID()}Bb2!`;

await createAuthUser(userA, emailA, passwordA);
await createAuthUser(userB, emailB, passwordB);
await insertFixture("tenants", [
  { id: tenantA, slug: `invoice-a-${suffix}`, legal_name: `Invoice Test A ${suffix}`, status: "active", plan_code: "starter", settings: {} },
  { id: tenantB, slug: `invoice-b-${suffix}`, legal_name: `Invoice Test B ${suffix}`, status: "active", plan_code: "starter", settings: {} },
]);
await insertFixture("admin_profiles", [
  { user_id: userA, role: "branch_worker", display_name: `Invoice A ${suffix}`, is_active: true, permissions: ["procurement"] },
  { user_id: userB, role: "branch_worker", display_name: `Invoice B ${suffix}`, is_active: true, permissions: ["procurement"] },
]);
await insertFixture("branches", [
  { id: branchA, tenant_id: tenantA, code: `IA-${suffix.slice(0, 8).toUpperCase()}`, name: `Invoice Branch A ${suffix}`, status: "active" },
  { id: branchB, tenant_id: tenantB, code: `IB-${suffix.slice(0, 8).toUpperCase()}`, name: `Invoice Branch B ${suffix}`, status: "active" },
]);
await insertFixture("tenant_memberships", [
  { tenant_id: tenantA, user_id: userA, role: "tenant_admin", permissions: ["procurement"], status: "active" },
  { tenant_id: tenantB, user_id: userB, role: "tenant_admin", permissions: ["procurement"], status: "active" },
]);
await insertFixture("suppliers", [
  { id: supplierA, supplier_code: `IA-${suffix}`, name: `Invoice Supplier A ${suffix}`, is_active: true },
]);
await insertFixture("supplier_tenant_links", [{
  tenant_id: tenantA,
  supplier_id: supplierA,
  status: "active",
  relationship_type: "exclusive",
  approved_by: userA,
  approved_at: new Date().toISOString(),
  created_by: userA,
}]);
await insertFixture("purchase_orders", [{
  id: purchaseOrderA,
  po_number: `IA-${suffix}`,
  branch_id: branchA,
  supplier_id: supplierA,
  status: "ordered",
  subtotal_idr: 1000,
  requested_by: userA,
}]);

const tokenA = await login(emailA, passwordA);
const tokenB = await login(emailB, passwordB);
const idempotencyKey = randomUUID();
const proof = Buffer.from("%PDF-1.7\nLocal invoice test\n");
const payload = {
  action: "erp-procurement-create-invoice",
  branch_id: branchA,
  purchase_order_id: purchaseOrderA,
  supplier_invoice_number: `INV-${suffix}`,
  invoice_date: new Date().toISOString().slice(0, 10),
  due_date: null,
  subtotal_idr: 1000,
  tax_idr: 100,
  idempotency_key: idempotencyKey,
  mime_type: "application/pdf",
  file_base64: proof.toString("base64"),
};

const first = await edgeCall(tokenA, payload);
assert.equal(first.response.status, 201, `own-branch intake failed: HTTP ${first.response.status}`);
assert.equal(first.body?.invoice?.created, true);
const replay = await edgeCall(tokenA, payload);
assert.equal(replay.response.status, 200, `identical replay failed: HTTP ${replay.response.status}`);
assert.equal(replay.body?.invoice?.created, false);
assert.equal(replay.body?.invoice?.invoice_id, first.body?.invoice?.invoice_id);
const changed = await edgeCall(tokenA, { ...payload, supplier_invoice_number: `CHANGED-${suffix}` });
assert.equal(changed.response.status, 409, "same idempotency key with changed payload must conflict");

const listA = await edgeCall(tokenA, { action: "erp-procurement-list-invoices", branch_id: branchA });
assert.equal(listA.response.status, 200);
assert.equal(listA.body?.invoices?.length, 1);
assert.ok(listA.body.invoices.every((invoice) => invoice.branch_id === branchA),
  "Primary tenant invoice list must contain only the authorized branch");
const listB = await edgeCall(tokenB, { action: "erp-procurement-list-invoices", branch_id: branchB });
assert.equal(listB.response.status, 200);
assert.equal(listB.body?.invoices?.length, 0, "Foreign tenant must not observe Primary tenant invoice");
const crossCreateA = await edgeCall(tokenA, {
  ...payload,
  branch_id: branchB,
  idempotency_key: randomUUID(),
  supplier_invoice_number: `CROSS-A-${suffix}`,
});
assert.equal(crossCreateA.response.status, 403, "Primary tenant cross-tenant create must be denied");
const crossCreateB = await edgeCall(tokenB, {
  ...payload,
  idempotency_key: randomUUID(),
  supplier_invoice_number: `CROSS-B-${suffix}`,
});
assert.equal(crossCreateB.response.status, 403, "Foreign tenant cross-tenant create must be denied");
const crossList = await edgeCall(tokenA, { action: "erp-procurement-list-invoices", branch_id: branchB });
assert.equal(crossList.response.status, 403, "Primary tenant cross-tenant read must be denied");

console.log(JSON.stringify({
  probe: "LOCAL_PROCUREMENT_SUPPLIER_INVOICE_INTAKE",
  status: "PASS",
  createStatus: first.response.status,
  replayStatus: replay.response.status,
  changedKeyStatus: changed.response.status,
  tenantAOwnInvoiceCount: listA.body.invoices.length,
  tenantBOwnInvoiceCount: listB.body.invoices.length,
  crossTenantCreateStatuses: [crossCreateA.response.status, crossCreateB.response.status],
  crossTenantReadStatus: crossList.response.status,
  secretsPrinted: false,
}));
