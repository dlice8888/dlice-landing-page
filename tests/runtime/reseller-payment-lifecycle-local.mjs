import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import { isServiceRoleKey } from "./supabase-api-key.mjs";

const projectDir = process.env.LOCAL_SUPABASE_PROJECT_DIR;
if (!projectDir || process.env.LOCAL_SUPABASE_DISPOSABLE_CONFIRMED !== "yes") {
  console.error(JSON.stringify({ probe: "LOCAL_RESELLER_PAYMENT_LIFECYCLE", status: "BLOCKED", reason: "disposable_local_stack_confirmation_required", secretsPrinted: false }));
  process.exit(2);
}
const statusOutput = execFileSync("npx", ["--yes", "supabase@2.122.0", "status", "-o", "env"], { cwd: projectDir, encoding: "utf8" });
const local = Object.fromEntries(statusOutput.split(/\r?\n/).flatMap((line) => {
  const match = line.match(/^([A-Z0-9_]+)=(.*)$/);
  return match ? [[match[1], match[2].replace(/^"|"$/g, "")]] : [];
}));
const api = local.API_URL.replace(/\/$/, "");
const rest = local.REST_URL.replace(/\/$/, "");
assert.ok(["127.0.0.1", "localhost", "::1"].includes(new URL(api).hostname), "reseller lifecycle runtime requires loopback Supabase");
assert.ok(local.ANON_KEY && isServiceRoleKey(local.SERVICE_ROLE_KEY), "reseller lifecycle runtime requires valid disposable credentials");
const serviceHeaders = { apikey: local.SERVICE_ROLE_KEY, authorization: `Bearer ${local.SERVICE_ROLE_KEY}`, "content-type": "application/json" };
const anonHeaders = { apikey: local.ANON_KEY, authorization: `Bearer ${local.ANON_KEY}`, "content-type": "application/json" };

async function request(url, options = {}) {
  const response = await fetch(url, { signal: AbortSignal.timeout(20000), ...options });
  const text = await response.text();
  let body = null;
  try { body = text ? JSON.parse(text) : null; } catch { body = null; }
  return { response, body, text };
}
async function rpc(name, args) {
  return request(`${rest}/rpc/${name}`, { method: "POST", headers: serviceHeaders, body: JSON.stringify(args) });
}
async function insert(table, row) {
  const result = await request(`${rest}/${table}`, {
    method: "POST", headers: { ...serviceHeaders, Prefer: "return=representation" }, body: JSON.stringify(row),
  });
  assert.ok(result.response.ok, `fixture insert ${table} failed: HTTP ${result.response.status} ${result.text.slice(0,500)}`);
  return Array.isArray(result.body) ? result.body[0] : result.body;
}
async function createAuthUser(label) {
  const nonce = randomUUID();
  const result = await request(`${api}/auth/v1/admin/users`, {
    method: "POST", headers: serviceHeaders,
    body: JSON.stringify({ email: `${label}-${nonce}@example.test`, password: `T3st-${nonce}-Aa!`, email_confirm: true }),
  });
  assert.ok(result.response.ok && result.body?.id, `disposable Auth user creation failed: HTTP ${result.response.status}`);
  return { id: result.body.id, email: `${label}-${nonce}@example.test`, password: `T3st-${nonce}-Aa!` };
}

const paymentId = randomUUID();
const actorId = randomUUID();
const missingDecision = await rpc("reseller_decide_order_payment_atomic", {
  p_payment_id: paymentId, p_actor_user_id: actorId, p_decision: "verified", p_note: null,
});
assert.ok(missingDecision.response.status >= 400, `payment decision RPC must reject a missing source row: HTTP ${missingDecision.response.status} ${missingDecision.text.slice(0,800)}`);
assert.equal(missingDecision.body?.code, "P0002");
assert.match(missingDecision.body?.message ?? "", /RESELLER_PAYMENT_NOT_FOUND/);

const invalidSettlement = await rpc("reseller_reconcile_settlement_atomic", {
  p_tenant_id: randomUUID(), p_actor_user_id: actorId, p_settlement_id: randomUUID(), p_items: [],
});
assert.equal(invalidSettlement.response.status, 400, `settlement RPC must execute and reject an empty match set: HTTP ${invalidSettlement.response.status} ${invalidSettlement.text.slice(0,800)}`);
assert.equal(invalidSettlement.body?.code, "22023");
assert.match(invalidSettlement.body?.message ?? "", /RESELLER_SETTLEMENT_ITEMS_INVALID/);

for (const table of ["reseller_order_payment_records", "reseller_finance_account_mappings", "reseller_order_receipts"]) {
  const [service, anon] = await Promise.all([
    request(`${rest}/${table}?select=id&limit=1`, { headers: serviceHeaders }),
    request(`${rest}/${table}?select=id&limit=1`, { headers: anonHeaders }),
  ]);
  assert.ok(service.response.ok, `service role must read ${table}: HTTP ${service.response.status}`);
  assert.ok([401, 403].includes(anon.response.status), `anon must be denied for ${table}: HTTP ${anon.response.status}`);
}

for (const action of [
  "erp-submit-reseller-order-payment", "erp-list-reseller-order-payments",
  "erp-decide-reseller-order-payment", "erp-create-reseller-settlement",
  "erp-list-reseller-finance-account-mappings", "erp-save-reseller-finance-account-mapping",
  "erp-match-settlement",
]) {
  const result = await request(`${api}/functions/v1/dlice-orders`, {
    method: "POST", headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
    body: JSON.stringify({ action }),
  });
  assert.equal(result.response.status, 401, `Edge action ${action} must require an authenticated operational identity`);
}

// Positive, isolated Finance lifecycle fixture. It uses only the canonical tenant
// fixtures injected into this disposable local database; no shared Staging rows
// or real bank evidence are read or mutated.
const sellerQuery = await request(`${rest}/tenants?slug=eq.dlice-default&select=id`, { headers: serviceHeaders });
const productQuery = await request(`${rest}/products?is_active=eq.true&select=id,name&limit=1`, { headers: serviceHeaders });
assert.ok(sellerQuery.response.ok && sellerQuery.body?.[0]?.id, "canonical D'Lice seller tenant fixture is required");
assert.ok(productQuery.response.ok && productQuery.body?.[0]?.id, "an active catalog product fixture is required");
const sellerTenantId = sellerQuery.body[0].id;
const resellerTenantId = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const resellerBranchId = "aa712d6a-ffc5-44c5-a15b-11054b83b26d";
const today = new Date().toISOString().slice(0,10);
const submitter = await createAuthUser("reseller-submitter");
const financeActor = await createAuthUser("finance-controller");
const submitterId = submitter.id;
const financeActorId = financeActor.id;
await insert("admin_profiles", {
  user_id: financeActorId, role: "branch_worker", display_name: "Disposable Finance Controller",
  username: `rslfin${randomUUID().slice(0,8)}`, is_active: true, permissions: ["finance"],
});
await insert("tenant_memberships", {
  tenant_id: sellerTenantId, user_id: financeActorId, role: "finance",
  permissions: ["finance"], status: "active",
});
const [hqBranchResult, financePositionResult] = await Promise.all([
  request(`${rest}/branches?tenant_id=eq.${sellerTenantId}&code=eq.DLC-HQ&status=eq.active&select=id&limit=1`, { headers: serviceHeaders }),
  request(`${rest}/job_positions?code=eq.finance_controller&is_active=eq.true&select=id,is_head_office,default_permissions&limit=1`, { headers: serviceHeaders }),
]);
assert.ok(hqBranchResult.response.ok && hqBranchResult.body?.[0]?.id, "active D'Lice HQ branch fixture is required");
assert.ok(financePositionResult.response.ok && financePositionResult.body?.[0]?.id &&
  financePositionResult.body[0].is_head_office === true &&
  financePositionResult.body[0].default_permissions.includes("finance"), "active Finance Controller HQ job position fixture is required");
await insert("branch_assignments", {
  branch_id: hqBranchResult.body[0].id, user_id: financeActorId,
  job_position_id: financePositionResult.body[0].id, employment_status: "active",
  starts_on: today, assigned_by: financeActorId,
});
// Finance in the reseller tenant must not inherit seller-tenant Finance access.
const foreignBranch = await request(`${rest}/branches?id=eq.${resellerBranchId}&tenant_id=eq.${resellerTenantId}&select=id&limit=1`, { headers: serviceHeaders });
assert.ok(foreignBranch.response.ok && foreignBranch.body?.[0]?.id, "foreign reseller branch fixture is required");
const foreignFinanceActor = await createAuthUser("foreign-finance-controller");
await insert("admin_profiles", {
  user_id: foreignFinanceActor.id, role: "branch_worker", display_name: "Foreign Tenant Finance Controller",
  username: `rslforeign${randomUUID().slice(0,8)}`, is_active: true, permissions: ["finance"],
});
await insert("tenant_memberships", {
  tenant_id: resellerTenantId, user_id: foreignFinanceActor.id, role: "finance",
  permissions: ["finance"], status: "active",
});
await insert("branch_assignments", {
  branch_id: resellerBranchId, user_id: foreignFinanceActor.id,
  job_position_id: financePositionResult.body[0].id, employment_status: "active",
  starts_on: today, assigned_by: foreignFinanceActor.id,
});
const foreignLogin = await request(`${api}/auth/v1/token?grant_type=password`, {
  method: "POST", headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
  body: JSON.stringify({ email: foreignFinanceActor.email, password: foreignFinanceActor.password }),
});
assert.ok(foreignLogin.response.ok && foreignLogin.body?.access_token,
  `foreign tenant Finance actor sign-in failed: HTTP ${foreignLogin.response.status}`);
const foreignAccessToken = foreignLogin.body.access_token;
async function foreignFinanceEdge(action, payload) {
  return request(`${api}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: { apikey: local.ANON_KEY, authorization: `Bearer ${foreignAccessToken}`, "content-type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
}
const financeLogin = await request(`${api}/auth/v1/token?grant_type=password`, {
  method: "POST", headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
  body: JSON.stringify({ email: financeActor.email, password: financeActor.password }),
});
assert.ok(financeLogin.response.ok && financeLogin.body?.access_token,
  `disposable Finance actor sign-in failed: HTTP ${financeLogin.response.status}`);
const financeAccessToken = financeLogin.body.access_token;
async function financeEdge(action, payload) {
  return request(`${api}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: { apikey: local.ANON_KEY, authorization: `Bearer ${financeAccessToken}`, "content-type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
}
const period = await insert("fiscal_periods", {
  period_code: `RSL-TEST-${randomUUID().slice(0,8)}`, starts_on: "2026-01-01",
  ends_on: "2026-12-31", status: "open",
});
const bank = await insert("finance_chart_of_accounts", {
  tenant_id: sellerTenantId, account_code: `RSLBANK_${randomUUID().slice(0,8).toUpperCase()}`,
  account_name: "Disposable Reseller Bank", account_nature: "asset", is_active: true,
  is_postable: true, created_by: financeActorId,
});
const receivable = await insert("finance_chart_of_accounts", {
  tenant_id: sellerTenantId, account_code: `RSLREC_${randomUUID().slice(0,8).toUpperCase()}`,
  account_name: "Disposable Reseller Receivable", account_nature: "asset", is_active: true,
  is_postable: true, created_by: financeActorId,
});
const feeAccount = await insert("finance_chart_of_accounts", {
  tenant_id: sellerTenantId, account_code: `RSLFEE_${randomUUID().slice(0,8).toUpperCase()}`,
  account_name: "Disposable Payment Fee", account_nature: "expense", is_active: true,
  is_postable: true, created_by: financeActorId,
});
for (const [purpose, account] of [["bank_asset", bank], ["reseller_receivable", receivable], ["payment_fee_expense", feeAccount]]) {
  await insert("reseller_finance_account_mappings", {
    tenant_id: sellerTenantId, purpose, account_id: account.id,
    approved_by: financeActorId, is_active: true,
  });
}
await insert("admin_profiles", {
  user_id: submitterId, role: "branch_worker", display_name: "Disposable Reseller Submitter",
  username: `rslsubmit${randomUUID().slice(0,8)}`, is_active: true, permissions: ["orders"],
});
await insert("tenant_memberships", {
  tenant_id: resellerTenantId, user_id: submitterId, role: "branch_worker",
  permissions: ["orders"], status: "active",
});
const resellerPositions = await request(`${rest}/job_positions?is_active=eq.true&select=id,is_head_office,default_permissions`, { headers: serviceHeaders });
assert.ok(resellerPositions.response.ok, "active job positions must be readable for the disposable branch assignment");
const resellerPosition = (resellerPositions.body || []).find((position) =>
  position.is_head_office === false && Array.isArray(position.default_permissions) && position.default_permissions.includes("orders"));
assert.ok(resellerPosition?.id, "an active non-HQ job position with orders permission is required");
await insert("branch_assignments", {
  branch_id: resellerBranchId, user_id: submitterId, job_position_id: resellerPosition.id,
  employment_status: "active", starts_on: today, assigned_by: submitterId,
});
const resellerLogin = await request(`${api}/auth/v1/token?grant_type=password`, {
  method: "POST", headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
  body: JSON.stringify({ email: submitter.email, password: submitter.password }),
});
assert.ok(resellerLogin.response.ok && resellerLogin.body?.access_token,
  `disposable Reseller actor sign-in failed: HTTP ${resellerLogin.response.status}`);
const resellerAccessToken = resellerLogin.body.access_token;
const order = await insert("reseller_sales_orders", {
  seller_tenant_id: sellerTenantId, reseller_tenant_id: resellerTenantId,
  reseller_branch_id: resellerBranchId,
  fulfillment_date: today, timezone: "Asia/Jakarta", order_status: "submitted",
  payment_status: "unpaid", fulfillment_status: "unassigned", currency: "IDR",
  subtotal_idr: 1100, total_idr: 1100, submitted_by: submitterId,
  pricing_state: "finalized", approval_status: "approved",
});
await insert("reseller_sales_order_items", {
  order_id: order.id, product_id: productQuery.body[0].id,
  product_name_snapshot: productQuery.body[0].name, quantity: 1,
  unit_price_idr: 1100, line_total_idr: 1100,
});
const proofPath = `${order.id}/disposable-proof.jpg`;
const proofUpload = await request(`${api}/storage/v1/object/dlice-payment-proofs/${proofPath}`, {
  method: "POST",
  headers: { ...serviceHeaders, "content-type": "image/jpeg", "x-upsert": "false" },
  body: new TextEncoder().encode("disposable reseller payment proof fixture"),
});
assert.ok(proofUpload.response.ok,
  `private disposable payment proof upload failed: HTTP ${proofUpload.response.status} ${proofUpload.text.slice(0,300)}`);
const paymentPayload = {
  action: "erp-submit-reseller-order-payment", branch_id: resellerBranchId, order_id: order.id,
  payment_method: "bank_transfer", amount_idr: 1100, proof_storage_path: proofPath,
  provider_reference: `LOCAL-${randomUUID()}`, idempotency_key: `local-${randomUUID()}`,
};
async function resellerEdge(payload) {
  return request(`${api}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: { apikey: local.ANON_KEY, authorization: `Bearer ${resellerAccessToken}`, "content-type": "application/json" },
    body: JSON.stringify(payload),
  });
}
// Cross-branch access must fail even when the actor has a valid membership in the reseller tenant.
const unassignedBranchSubmit = await resellerEdge({ ...paymentPayload, branch_id: foreignBranch.body[0].id });
assert.equal(unassignedBranchSubmit.response.status, 403, "a reseller actor must not submit payment for an unassigned branch");
const wrongAmountSubmit = await resellerEdge({ ...paymentPayload, amount_idr: 1099, idempotency_key: `local-${randomUUID()}` });
assert.equal(wrongAmountSubmit.response.status, 409, "payment amount must match the immutable finalized order total");
const pendingApprovalOrder = await insert("reseller_sales_orders", {
  seller_tenant_id: sellerTenantId, reseller_tenant_id: resellerTenantId,
  reseller_branch_id: resellerBranchId, fulfillment_date: today, timezone: "Asia/Jakarta",
  order_status: "submitted", payment_status: "unpaid", fulfillment_status: "unassigned",
  currency: "IDR", subtotal_idr: 1100, total_idr: 1100, submitted_by: submitterId,
  pricing_state: "finalized", approval_status: "pending",
});
const pendingApprovalSubmit = await resellerEdge({ ...paymentPayload, order_id: pendingApprovalOrder.id, proof_storage_path: `${pendingApprovalOrder.id}/disposable-proof.jpg`, idempotency_key: `local-${randomUUID()}` });
assert.equal(pendingApprovalSubmit.response.status, 409, "payment submission must reject an order pending Owner approval");
const paymentSubmit = await resellerEdge(paymentPayload);
assert.equal(paymentSubmit.response.status, 201,
  `authenticated Reseller payment submission failed: HTTP ${paymentSubmit.response.status} ${paymentSubmit.text.slice(0,500)}`);
assert.equal(paymentSubmit.body?.payment?.status, "submitted");
const payment = paymentSubmit.body.payment;
const paymentRetry = await resellerEdge(paymentPayload);
assert.equal(paymentRetry.response.status, 200, "same payment idempotency key must replay successfully");
assert.equal(paymentRetry.body?.replayed, true);
assert.equal(paymentRetry.body?.payment?.id, payment.id);
const paymentKeyMismatch = await resellerEdge({ ...paymentPayload, amount_idr: 1099 });
assert.equal(paymentKeyMismatch.response.status, 409, "same idempotency key with changed amount must be rejected");
const foreignDecision = await foreignFinanceEdge("erp-decide-reseller-order-payment", {
  payment_id: payment.id, decision: "verified", note: "Cross-tenant denial probe",
});
assert.equal(foreignDecision.response.status, 403, "Finance membership in reseller tenant must not authorize seller-tenant payment decisions");
const foreignMappings = await foreignFinanceEdge("erp-list-reseller-finance-account-mappings", {});
assert.equal(foreignMappings.response.status, 403, "Finance membership in reseller tenant must not read seller-tenant COA mappings");
const decision = await financeEdge("erp-decide-reseller-order-payment", {
  payment_id: payment.id, decision: "verified", note: "Disposable fixture verification",
});
assert.ok(decision.response.ok, `authenticated Finance payment decision failed: HTTP ${decision.response.status} ${decision.text.slice(0,500)}`);
assert.equal(decision.body?.decision?.status, "verified");
const mappingList = await financeEdge("erp-list-reseller-finance-account-mappings", {});
assert.ok(mappingList.response.ok && mappingList.body?.mappings?.length === 3,
  `authenticated Finance COA mapping read failed: HTTP ${mappingList.response.status}`);
const settlementCreate = await financeEdge("erp-create-reseller-settlement", {
  settlement_code: `RSL-LOCAL-${randomUUID().slice(0,8)}`, payment_method: "bank_transfer",
  settlement_date: today, gross_amount_idr: 1100, fee_amount_idr: 100, received_amount_idr: 1000,
  provider_reference: `LOCAL-BANK-${randomUUID()}`, notes: "Disposable local Finance lifecycle fixture",
});
assert.ok(settlementCreate.response.ok && settlementCreate.body?.settlement?.id,
  `authenticated Finance settlement creation failed: HTTP ${settlementCreate.response.status} ${settlementCreate.text.slice(0,800)}`);
const settlement = settlementCreate.body.settlement;
const foreignMatch = await foreignFinanceEdge("erp-match-settlement", {
  settlement_id: settlement.id, items: [{ reseller_order_payment_id: payment.id, amount_idr: 1100 }],
});
assert.equal(foreignMatch.response.status, 403, "Finance membership in reseller tenant must not reconcile seller-tenant settlement");
const matched = await financeEdge("erp-match-settlement", {
  settlement_id: settlement.id, items: [{ reseller_order_payment_id: payment.id, amount_idr: 1100 }],
});
assert.ok(matched.response.ok, `authenticated Finance settlement reconciliation failed: HTTP ${matched.response.status} ${matched.text.slice(0,800)}`);
assert.equal(matched.body?.result?.status ?? matched.body?.status, "matched");
const [orderCheck, paymentCheck, settlementCheck, receiptCheck, journalCheck] = await Promise.all([
  request(`${rest}/reseller_sales_orders?id=eq.${order.id}&select=payment_status,total_idr`, { headers: serviceHeaders }),
  request(`${rest}/reseller_order_payment_records?id=eq.${payment.id}&select=status,settled_at`, { headers: serviceHeaders }),
  request(`${rest}/payment_settlements?id=eq.${settlement.id}&select=status,reconciled_by`, { headers: serviceHeaders }),
  request(`${rest}/reseller_order_receipts?settlement_id=eq.${settlement.id}&select=receipt_number,snapshot_sha256,snapshot`, { headers: serviceHeaders }),
  request(`${rest}/finance_journal_entries?source_id=eq.${settlement.id}&source_type=eq.reseller_payment_settlement&select=amount_idr,debit_account_id,credit_account_id,status,fiscal_period_id`, { headers: serviceHeaders }),
]);
assert.equal(orderCheck.body?.[0]?.payment_status, "paid");
assert.equal(paymentCheck.body?.[0]?.status, "settled");
assert.equal(settlementCheck.body?.[0]?.status, "matched");
assert.equal(receiptCheck.body?.length, 1);
assert.match(receiptCheck.body?.[0]?.snapshot_sha256 ?? "", /^[0-9a-f]{64}$/);
assert.equal(receiptCheck.body?.[0]?.snapshot?.total_idr, 1100);
assert.equal(journalCheck.body?.length, 2, "net cash and payment fee must each post one Finance journal row");
assert.equal(journalCheck.body.reduce((sum, row) => sum + Number(row.amount_idr), 0), 1100);
assert.ok(journalCheck.body.every(row => row.status === "posted" && row.fiscal_period_id === period.id));
assert.ok(journalCheck.body.every(row => row.debit_account_id && row.credit_account_id));
const receiptMutation = await request(`${rest}/reseller_order_receipts?settlement_id=eq.${settlement.id}`, {
  method: "PATCH", headers: { ...serviceHeaders, Prefer: "return=representation" }, body: JSON.stringify({ snapshot: { tampered: true } }),
});
assert.ok(!receiptMutation.response.ok, "issued reseller receipt snapshot must reject mutation");

console.log(JSON.stringify({
  probe: "LOCAL_RESELLER_PAYMENT_LIFECYCLE", status: "PASS",
  decision_rpc_missing_source: "PASS", settlement_rpc_rejects_empty_match: "PASS",
  service_role_table_access: "PASS", anon_table_denial: "PASS",
   unauthenticated_edge_action_denial: "PASS", authenticated_finance_edge_actions: "PASS", positive_fixture_reconciliation: "PASS",
  payment_verified_then_settled: "PASS", order_paid_after_settlement_only: "PASS",
  balanced_net_and_fee_finance_journals: "PASS", open_fiscal_period_link: "PASS",
  immutable_hashed_receipt: "PASS", secretsPrinted: false,
}));
