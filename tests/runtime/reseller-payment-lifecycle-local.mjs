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
  const response = await fetch(url, options);
  const text = await response.text();
  let body = null;
  try { body = text ? JSON.parse(text) : null; } catch { body = null; }
  return { response, body, text };
}
async function rpc(name, args) {
  return request(`${rest}/rpc/${name}`, { method: "POST", headers: serviceHeaders, body: JSON.stringify(args) });
}

const paymentId = randomUUID();
const actorId = randomUUID();
const missingDecision = await rpc("reseller_decide_order_payment_atomic", {
  p_payment_id: paymentId, p_actor_user_id: actorId, p_decision: "verified", p_note: null,
});
assert.equal(missingDecision.response.status, 404, "payment decision RPC must execute and reject a missing source row");
assert.equal(missingDecision.body?.code, "P0002");
assert.match(missingDecision.body?.message ?? "", /RESELLER_PAYMENT_NOT_FOUND/);

const invalidSettlement = await rpc("reseller_reconcile_settlement_atomic", {
  p_tenant_id: randomUUID(), p_actor_user_id: actorId, p_settlement_id: randomUUID(), p_items: [],
});
assert.equal(invalidSettlement.response.status, 400, "settlement RPC must execute and reject an empty match set");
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
  "erp-submit-reseller-order-payment",
  "erp-list-reseller-order-payments",
  "erp-decide-reseller-order-payment",
  "erp-create-reseller-settlement",
  "erp-list-reseller-finance-account-mappings",
  "erp-save-reseller-finance-account-mapping",
  "erp-match-settlement",
]) {
  const result = await request(`${api}/functions/v1/dlice-orders`, {
    method: "POST",
    headers: { apikey: local.ANON_KEY, "content-type": "application/json" },
    body: JSON.stringify({ action }),
  });
  assert.equal(result.response.status, 401, `Edge action ${action} must require an authenticated operational identity`);
}

console.log(JSON.stringify({
  probe: "LOCAL_RESELLER_PAYMENT_LIFECYCLE",
  status: "PASS",
  decision_rpc_missing_source: "PASS",
  settlement_rpc_rejects_empty_match: "PASS",
  service_role_table_access: "PASS",
  anon_table_denial: "PASS",
  unauthenticated_edge_action_denial: "PASS",
  positive_fixture_reconciliation: "NOT_RUN_NO_APPROVED_COA_OR_BANK_FIXTURE",
  secretsPrinted: false,
}));
