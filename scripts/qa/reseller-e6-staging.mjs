import assert from "node:assert/strict";
import { randomBytes, createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { execFileSync } from "node:child_process";
import { setTimeout as sleep } from "node:timers/promises";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const anon = process.env.STAGING_SUPABASE_ANON_KEY || process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const service = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const tenantId = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const branchId = "a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a";
const ownerId = String(process.env.STAGING_OWNER_USER_ID || "").trim();
const resellerUserId = String(process.env.STAGING_RESELLER_USER_ID || "").trim();
assert.match(ownerId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, "STAGING_OWNER_USER_ID must identify the existing staging Owner.");
assert.match(resellerUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, "STAGING_RESELLER_USER_ID must identify the existing reseller-channel identity.");
const branchManagerPositionId = "81c829ec-8f42-437e-9b55-7cb5c3ce3ca4";
const cashierPositionId = "8b537e68-5b3e-4072-9ce0-c482286ea531";
const financeClerkPositionId = "6c727e47-3831-4f0d-ba44-680e78f914bf";
const otherTenantBranchId = "90000000-0000-4000-8000-000000000004";
const runKey = String(process.env.GITHUB_RUN_ID || Date.now()) + "-" + String(process.env.GITHUB_RUN_ATTEMPT || "1") + "-" + randomBytes(3).toString("hex");
const results = { fixture: { tenantId, branchId }, manual: {}, cash: null, crossTenantDenied: false, midtrans: "not_run" };
assert(base && anon && service, "Staging URL, public key, and service-role key must exist in GitHub Environment staging.");

const headers = (key = service, extra = {}) => ({ apikey: key, Authorization: "Bearer " + key, ...extra });
async function request(url, options = {}) {
  const response = await fetch(url, options);
  const raw = await response.text();
  let body;
  try { body = raw ? JSON.parse(raw) : null; } catch { body = raw; }
  if (!response.ok) throw new Error((options.method || "GET") + " " + url + " -> " + response.status + ": " + JSON.stringify(body));
  return body;
}
const rpc = (name, args) => request(base + "/rest/v1/rpc/" + name, {
  method: "POST", headers: headers(service, { "Content-Type": "application/json" }), body: JSON.stringify(args),
});
const rest = (path, options = {}) => request(base + "/rest/v1/" + path, { ...options, headers: headers(service, options.headers || {}) });
const edge = (name, token, body) => request(base + "/functions/v1/" + name, {
  method: "POST", headers: { apikey: anon, Authorization: "Bearer " + token, "Content-Type": "application/json" }, body: JSON.stringify(body),
});

async function verifyResellerChannelAccess() {
  const memberships = await rest("tenant_memberships?select=tenant_id,role,status&user_id=eq." +
    encodeURIComponent(resellerUserId) + "&tenant_id=eq." + encodeURIComponent(tenantId) + "&status=eq.active");
  assert.equal(memberships.length, 1, "Reseller must have exactly one active membership in the approved reseller tenant.");
  assert.equal(memberships[0].tenant_id, tenantId, "Reseller membership is outside the approved reseller tenant.");
  const session = await tokenForExistingUser({
    baseUrl: base, publicKey: anon, serviceRoleKey: service, userId: resellerUserId,
  });
  try {
    const catalog = await edge("dlice-orders", session.accessToken, {
      action: "erp-list-reseller-order-catalog", branch_id: branchId,
    });
    assert(catalog && typeof catalog === "object", "Reseller could not read its published order catalog.");
    const salesOrders = await edge("dlice-orders", session.accessToken, {
      action: "erp-list-reseller-sales-orders", branch_id: branchId, limit: 10,
    });
    assert(salesOrders && typeof salesOrders === "object", "Reseller could not read its own sales-order history.");
    results.resellerChannel = {
      authenticated: true,
      membershipTenantMatches: true,
      catalogRead: true,
      ownSalesOrderHistoryRead: true,
      userIdMasked: "…" + resellerUserId.slice(-4),
    };
  } finally {
    await revokeLocalSession({ baseUrl: base, publicKey: anon, accessToken: session.accessToken }).catch(() => false);
  }
}

async function prepareCashierAccess() {
  const userId = String(process.env.STAGING_CASHIER_USER_ID || "").trim();
  assert.match(userId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    "Existing Cashier fixture UUID is required; no account provisioning is permitted.");
  const memberships = await rest("tenant_memberships?select=tenant_id,role,status&user_id=eq." +
    encodeURIComponent(userId) + "&status=eq.active");
  assert.equal(memberships.length, 1, "Cashier must have exactly one active tenant membership before access setup.");
  assert.equal(memberships[0].tenant_id, tenantId, "Cashier membership must belong only to the Reseller E6 tenant.");
  const assignments = await rest("branch_assignments?select=branch_id,job_position_id,employment_status,starts_on,ends_on&user_id=eq." +
    encodeURIComponent(userId) + "&employment_status=eq.active");
  assert(assignments.length <= 1, "Cashier must not have multiple active branch assignments.");
  if (assignments.length === 1) {
    assert.equal(assignments[0].branch_id, branchId, "Cashier assignment is outside the approved Reseller branch.");
    if (assignments[0].job_position_id !== cashierPositionId) {
      assert.equal(assignments[0].job_position_id, branchManagerPositionId,
        "Unexpected active Cashier fixture position; refusing to overwrite an unreviewed assignment.");
      const retired = await rpc("dlice_save_branch_assignment_audited", {
        p_actor_user_id: ownerId, p_branch_id: branchId, p_user_id: userId,
        p_job_position_id: branchManagerPositionId, p_employment_status: "inactive",
        p_starts_on: assignments[0].starts_on, p_ends_on: assignments[0].ends_on,
      });
      assert(retired && retired.ok, "Owner-audited retirement of the legacy branch-manager assignment failed.");
    }
  }
  if (assignments.length === 0 || assignments[0].job_position_id !== cashierPositionId) {
    const assigned = await rpc("dlice_save_branch_assignment_audited", {
      p_actor_user_id: ownerId, p_branch_id: branchId, p_user_id: userId,
      p_job_position_id: cashierPositionId, p_employment_status: "active",
      p_starts_on: new Date().toISOString().slice(0, 10), p_ends_on: null,
    });
    assert(assigned && assigned.ok, "Owner-audited Cashier / POS branch assignment failed.");
  }
  const access = await rpc("dlice_set_tenant_cashier_access_atomic", {
    p_actor_user_id: ownerId, p_branch_id: branchId, p_target_user_id: userId,
  });
  assert(access && access.ok, "Owner-audited Cashier membership POS-only grant failed.");
  assert.deepEqual(access.permissions, ["pos"], "Cashier access must be POS-only.");
}

async function prepareApproverAccess() {
  const userId = String(process.env.STAGING_FINANCE_USER_ID || "").trim();
  assert.match(userId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    "Existing Approver fixture UUID is required; no account provisioning is permitted.");
  const memberships = await rest("tenant_memberships?select=tenant_id,role,status,permissions&user_id=eq." +
    encodeURIComponent(userId) + "&status=eq.active");
  assert.equal(memberships.length, 1, "Approver must have exactly one active tenant membership.");
  assert.equal(memberships[0].tenant_id, tenantId, "Approver membership must belong only to the Reseller E6 tenant.");
  assert.equal(memberships[0].role, "tenant_admin", "Approver must retain the approved tenant-admin role.");
  const existingPermissions = Array.isArray(memberships[0].permissions) ? memberships[0].permissions : [];
  assert(
    existingPermissions.length === 0 ||
    (existingPermissions.length === 1 && existingPermissions[0] === "finance"),
    "Approver has unexpected tenant permissions; refusing to overwrite an unreviewed access grant."
  );

  // Preflight every existing assignment before any permission change.
  const assignments = await rest("branch_assignments?select=branch_id,job_position_id,employment_status&user_id=eq." +
    encodeURIComponent(userId) + "&employment_status=eq.active");
  assert(assignments.length <= 1, "Approver must not have multiple active branch assignments.");
  if (assignments.length === 1) {
    assert.equal(assignments[0].branch_id, branchId, "Approver Finance assignment is outside the Reseller QA branch.");
    assert.equal(assignments[0].job_position_id, financeClerkPositionId,
      "Approver has an unexpected active position; refusing to overwrite an unreviewed assignment.");
  } else {
    const assigned = await rpc("dlice_save_branch_assignment_audited", {
      p_actor_user_id: ownerId, p_branch_id: branchId, p_user_id: userId,
      p_job_position_id: financeClerkPositionId, p_employment_status: "active",
      p_starts_on: new Date().toISOString().slice(0, 10), p_ends_on: null,
    });
    assert(assigned && assigned.ok, "Owner-audited Finance Head Office assignment failed.");
  }

  // Grant exactly Finance through the tenant-scoped audited RPC. The RPC
  // rejects non-Owner actors and is idempotent; never use global profile ACLs.
  const granted = await rpc("dlice_set_tenant_member_permissions_audited", {
    p_actor_user_id: ownerId, p_tenant_id: tenantId, p_target_user_id: userId,
    p_permissions: ["finance"],
  });
  assert(granted && granted.ok, "Owner-audited Finance-only tenant permission grant failed.");
  assert.deepEqual(granted.permissions, ["finance"], "Approver must receive Finance-only permission.");
}

async function loadActor(kind, role) {
  const prefix = kind === "cashier" ? "STAGING_CASHIER" : "STAGING_FINANCE";
  const userId = String(process.env[prefix + "_USER_ID"] || "").trim();
  const email = String(process.env[prefix + "_EMAIL"] || "").trim().toLowerCase();
  const password = String(process.env[prefix + "_PASSWORD"] || "");
  assert.match(userId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    prefix + "_USER_ID must be an existing Supabase Auth UUID; refusing to create an identity.");
  assert.match(email, new RegExp("^qa_res_e6_" + kind + "_[a-z0-9]+@accounts\\.dlice\\.internal$"),
    prefix + "_EMAIL must identify the approved QA fixture.");
  assert(password.length >= 20, prefix + "_PASSWORD must be supplied through the protected staging environment.");

  const memberships = await rest("tenant_memberships?select=tenant_id,role,status,permissions&user_id=eq." +
    encodeURIComponent(userId) + "&status=eq.active");
  assert.equal(memberships.length, 1, "Fixture must have exactly one active tenant membership.");
  assert.equal(memberships[0].tenant_id, tenantId, "Fixture membership is outside the approved Reseller QA tenant.");
  assert.equal(memberships[0].role, role, "Fixture tenant role does not match its approved role.");
  const membershipPermissions = Array.isArray(memberships[0].permissions) ? memberships[0].permissions : [];
  const expectedPermissions = kind === "cashier" ? ["pos"] : ["finance"];
  assert.deepEqual([...membershipPermissions].sort(), expectedPermissions,
    kind === "cashier"
      ? "Cashier membership must be POS-only; Finance must not be granted to Cashier."
      : "Approver membership must be Finance-only; POS must not be granted to Approver.");

  const profiles = await rest("admin_profiles?select=user_id,role,is_active,permissions&user_id=eq." + encodeURIComponent(userId));
  assert.equal(profiles.length, 1, "Fixture must have exactly one administrative profile.");
  assert.equal(profiles[0].is_active, true, "Fixture administrative profile must be active.");
  if (kind === "cashier") assert.equal(profiles[0].role, "branch_worker",
    "Cashier profile role must be branch_worker after the Owner-audited Cashier access workflow.");
  if (kind === "cashier") {
    const assignments = await rest("branch_assignments?select=branch_id,job_position_id,employment_status&user_id=eq." +
      encodeURIComponent(userId) + "&employment_status=eq.active");
    assert.equal(assignments.length, 1, "Cashier fixture must have exactly one active branch assignment.");
    assert.equal(assignments[0].branch_id, branchId, "Cashier fixture must be assigned only to the approved Reseller branch.");
    assert.equal(assignments[0].job_position_id, cashierPositionId, "Cashier fixture must use the Cashier / POS job position.");
  }

  const session = await request(base + "/auth/v1/token?grant_type=password", {
    method: "POST", headers: { apikey: anon, "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  assert(session && session.access_token && session.user && session.user.id === userId,
    "Fixture login did not resolve to the configured stable Auth UUID.");
  return { id: userId, email, accessToken: session.access_token };
}
async function verifySale(saleId, method) {
  const sales = await rest("pos_sales?select=id,payment_method,payment_status,total_idr&id=eq." + saleId);
  assert.equal(sales.length, 1);
  assert.equal(sales[0].payment_method, method);
  assert.equal(sales[0].payment_status, "paid");
  const [tenders, receipts, journals, tickets] = await Promise.all([
    rest("pos_sale_tenders?select=id,payment_method,amount_idr&sale_id=eq." + saleId),
    rest("pos_sale_receipts?select=id&sale_id=eq." + saleId),
    rest("finance_journal_entries?select=id,source_type&source_id=eq." + saleId + "&source_type=eq.pos_sale_payment"),
    rest("kitchen_tickets?select=id&pos_sale_id=eq." + saleId),
  ]);
  assert.equal(tenders.length, 1);
  assert.equal(tenders[0].payment_method, method);
  assert.equal(Number(tenders[0].amount_idr), Number(sales[0].total_idr));
  assert.equal(receipts.length, 1);
  assert.equal(journals.length, 1);
  assert.equal(tickets.length, 1);
  const ticketItems = await rest("kitchen_ticket_items?select=id,tenant_id,branch_id&kitchen_ticket_id=eq." + tickets[0].id);
  assert.equal(ticketItems.length, 1);
  assert.equal(ticketItems[0].tenant_id, tenantId);
  assert.equal(ticketItems[0].branch_id, branchId);
  return { saleId, method, totalIdr: Number(sales[0].total_idr), tenderId: tenders[0].id, receiptId: receipts[0].id, financeJournalId: journals[0].id, kdsTicketId: tickets[0].id };
}
async function createSale(actor, shiftId, method, suffix) {
  return edge("dlice-orders", actor.accessToken, {
    action: "erp-create-pos-sale", branch_id: branchId, shift_id: shiftId,
    idempotency_key: "qa-reseller-e6-" + runKey + "-" + suffix,
    items: [{ slug: "es-buah-premium", quantity: 1, modifiers: [], substitutions: [] }],
    payment_method: method, discount_idr: 0, customer_reference: "QA-E6-" + suffix + "-" + runKey,
    notes: "QA disposable payment E2E; no real customer funds",
    fulfillment: { order_type: "takeaway" },
  });
}
async function settleManual(sale, method, approver) {
  const created = await edge("dlice-orders", approver.accessToken, {
    action: "erp-create-settlement", tenant_id: tenantId,
    settlement_code: ("QA-E6-" + method.toUpperCase() + "-" + runKey).slice(0, 60),
    payment_method: method, provider_reference: "QA-NOT-A-REAL-SETTLEMENT",
    settlement_date: new Date().toISOString().slice(0, 10), gross_amount_idr: sale.totalIdr,
    fee_amount_idr: 0, received_amount_idr: sale.totalIdr,
    notes: "QA-only settlement fixture; not a real bank/QRIS credit",
  });
  const settlement = created?.settlement;
  assert(settlement && settlement.id, "Official Finance API settlement creation failed");
  const match = await edge("dlice-orders", approver.accessToken, {
    action: "erp-match-settlement", settlement_id: settlement.id,
    items: [{ pos_sale_id: sale.saleId, amount_idr: sale.totalIdr }],
  });
  assert.equal(match.status, "matched");
  const [items, journals] = await Promise.all([
    rest("payment_settlement_items?select=id&settlement_id=eq." + settlement.id),
    rest("finance_journal_entries?select=id,source_type&source_id=eq." + settlement.id),
  ]);
  assert.equal(items.length, 1);
  assert(journals.some((j) => j.source_type === "pos_manual_settlement"));
  return { settlementId: settlement.id, itemId: items[0].id, financeJournalIds: journals.map((j) => j.id), status: match.status };
}

await verifyResellerChannelAccess();
await prepareApproverAccess();
await prepareCashierAccess();
const cashier = await loadActor("cashier", "cashier");
const approver = await loadActor("approver", "tenant_admin");
const branchProbe = await edge("dlice-orders", cashier.accessToken, { action: "erp-list-shifts", branch_id: branchId });
assert(Array.isArray(branchProbe.shifts), "Authenticated Cashier could not read the assigned Reseller branch shifts.");
const opened = await edge("dlice-orders", cashier.accessToken, { action: "erp-open-shift", branch_id: branchId, opening_cash_idr: 100000 });
const shift = opened?.shift;
assert(shift && shift.id, "Official POS API failed to open the Cashier shift.");
results.fixture.cashierUserId = cashier.id;
results.fixture.approverUserId = approver.id;
results.fixture.shiftId = shift.id;

const python = [
"import qrcode",
"from PIL import Image, ImageDraw",
"qr = qrcode.QRCode(box_size=8, border=3)",
"qr.add_data('D\\'LICE QA ONLY - NOT A VALID PAYMENT QR')",
"qr.make(fit=True)",
"qr_img = qr.make_image(fill_color='black', back_color='white').convert('RGB')",
"canvas = Image.new('RGB', (640, 760), 'white')",
"canvas.paste(qr_img.resize((520, 520)), (60, 40))",
"draw = ImageDraw.Draw(canvas)",
"draw.text((60, 600), 'QA TEST ONLY - NOT A PAYMENT QR', fill='black')",
"draw.text((60, 640), 'Do not use for any transfer or payment', fill='black')",
"canvas.save('qris-qa.png', format='PNG')",
"proof = Image.new('RGB', (900, 500), 'white')",
"d = ImageDraw.Draw(proof)",
"d.text((40, 80), 'D\\'LICE QA PAYMENT PROOF FIXTURE', fill='black')",
"d.text((40, 140), 'NOT A REAL TRANSFER - NO FUNDS MOVED', fill='black')",
"d.text((40, 200), 'Only exercises authenticated upload and approval workflow', fill='black')",
"proof.save('proof-qa.png', format='PNG')",
].join("\n");
execFileSync("python", ["-c", python], { stdio: "inherit" });
const qris = await readFile("qris-qa.png");
const proof = await readFile("proof-qa.png");
const qrisPath = tenantId + "/reseller-qris/" + runKey + ".png";
await request(base + "/storage/v1/object/dlice-payment-assets/" + qrisPath.split("/").map(encodeURIComponent).join("/"), {
  method: "POST", headers: headers(service, { "Content-Type": "image/png", "x-upsert": "false" }), body: qris,
});
const instruction = await rpc("pos_publish_reseller_payment_instructions_atomic", {
  p_tenant_id: tenantId, p_actor_user_id: ownerId, p_bank_name: "QA BANK - NOT A REAL ACCOUNT",
  p_account_holder: "[TEST] D'Lice Reseller", p_account_number: "0000000000000000",
  p_qris_storage_path: qrisPath, p_idempotency_key: "qa-instructions-" + runKey,
});
assert(instruction && instruction.instructionId);
const instructions = await edge("pos-manual-payment", cashier.accessToken, { action: "get_instructions", tenant_id: tenantId, branch_id: branchId });
assert(instructions && instructions.ok && instructions.instructions.qrisImageUrl);
assert(instructions.instructions.accountNumber.endsWith("0000"));
results.fixture.instructionsVersion = instructions.instructions.version;

for (const method of ["bank_transfer", "qris"]) {
  const sale = await createSale(cashier, shift.id, method, method);
  assert.equal(sale.payment_status, "pending");
  const submitted = await edge("pos-manual-payment", cashier.accessToken, {
    action: "submit", tenant_id: tenantId, branch_id: branchId, sale_id: sale.sale_id,
    payment_method: method, amount_idr: sale.total_idr, reference: "QA-NOT-A-REAL-" + method + "-" + runKey,
    idempotency_key: "qa-proof-" + method + "-" + runKey, mime_type: "image/png", file_base64: proof.toString("base64"),
  });
  assert(submitted && submitted.ok && submitted.submission && submitted.submission.submissionId);
  const decision = await edge("pos-manual-payment", approver.accessToken, {
    action: "decide", tenant_id: tenantId, branch_id: branchId,
    submission_id: submitted.submission.submissionId, decision: "approved",
    reason: "QA disposable fixture approval; no real payment or funds",
  });
  assert(decision && decision.ok && decision.decision.paymentStatus === "paid");
  const verified = await verifySale(sale.sale_id, method);
  const settlement = await settleManual(verified, method, approver);
  results.manual[method] = { sale: verified, submissionId: submitted.submission.submissionId, decisionId: decision.decision.decisionId, settlement };
}

const cashSale = await createSale(cashier, shift.id, "cash", "cash");
assert.equal(cashSale.payment_status, "paid");
results.cash = await verifySale(cashSale.sale_id, "cash");
const shifts = await rest("pos_shifts?select=id,expected_cash_idr,status&id=eq." + shift.id);
assert.equal(Number(shifts[0].expected_cash_idr), 160000);
results.cash.expectedDrawerCashIdr = Number(shifts[0].expected_cash_idr);

const denied = await edge("dlice-orders", cashier.accessToken, {
  action: "erp-create-pos-sale", branch_id: otherTenantBranchId, shift_id: shift.id,
  idempotency_key: "qa-cross-tenant-" + runKey,
  items: [{ slug: "es-buah-premium", quantity: 1, modifiers: [], substitutions: [] }],
  payment_method: "cash", discount_idr: 0, customer_reference: "QA-CROSS-TENANT",
  notes: "Expected authenticated cross-tenant denial", fulfillment: { order_type: "takeaway" },
}).then(() => false).catch((error) => /403|Akses cabang|branch|tenant/i.test(error.message));
assert.equal(denied, true);
results.crossTenantDenied = true;

const midtransSale = await createSale(cashier, shift.id, "midtrans", "midtrans");
try {
  const snap = await edge("pos-midtrans-payment", cashier.accessToken, {
    tenant_id: tenantId, branch_id: branchId, sale_id: midtransSale.sale_id, idempotency_key: "qa-midtrans-" + runKey,
  });
  assert(snap && snap.snap && snap.snap.token && snap.snap.redirect_url);
  results.midtrans = { status: "snap_created", providerOrderId: snap.paymentIntent.providerOrderId, amountIdr: snap.paymentIntent.amountIdr };
  let snapBrowser;
  try {
    const { chromium } = await import("playwright");
    snapBrowser = await chromium.launch({ headless: true });
    const page = await snapBrowser.newPage({ viewport: { width: 1365, height: 900 } });
    await page.goto(snap.snap.redirect_url, { waitUntil: "domcontentloaded", timeout: 60000 });
    await page.waitForLoadState("networkidle", { timeout: 20000 }).catch(() => {});
    await page.waitForTimeout(6000);
    const find = async (selectors) => {
      for (const frame of page.frames()) for (const selector of selectors) {
        const locator = frame.locator(selector).first();
        if (!(await locator.count().catch(() => 0))) continue;
        if (!(await locator.isVisible().catch(() => false))) continue;
        if (!(await locator.isEnabled().catch(() => false))) continue;
        return locator;
      }
      return null;
    };
    const diagnostics = async () => Promise.all(page.frames().map(async (frame) => {
      let host = "unknown", pathname = "/";
      try { const u = new URL(frame.url()); host = u.host; pathname = u.pathname; } catch {}
      const inputs = await frame.locator("input").evaluateAll((els) => els.slice(0, 20).map((el) => ({
        type: el.getAttribute("type"), name: el.getAttribute("name"),
        placeholder: el.getAttribute("placeholder"), autocomplete: el.getAttribute("autocomplete"),
        visible: !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length),
      }))).catch(() => []);
      const buttons = await frame.locator("button").evaluateAll((els) => els.slice(0, 20).map((el) => (el.innerText || el.getAttribute("aria-label") || "").trim().slice(0, 80))).catch(() => []);
      const bodyText = await frame.locator("body").innerText().catch(() => "");
      return { host, pathname, inputs, buttons, text: bodyText.replace(/\b[A-Za-z0-9_-]{24,}\b/g, "[REDACTED]").slice(0, 700) };
    }));
    let choice = await find(["text=/credit\\s*\\/?\\s*debit\\s*card/i", "text=/credit\\s*card/i", "button:has-text('Card')", "text=/card payment/i"]);
    if (choice) await choice.click().catch(() => {});
    await page.waitForTimeout(3000);
    let number = await find(["input[name='cardnumber']", "input[placeholder*='Card number' i]", "input[autocomplete='cc-number']", "input[name*='card' i]"]);
    if (!number) {
      const all = await diagnostics();
      const cardChoice = await find(["text=/card/i", "button:has-text('Credit')", "button:has-text('Debit')"]);
      if (cardChoice) { await cardChoice.click().catch(() => {}); await page.waitForTimeout(3000); }
      number = await find(["input[name='cardnumber']", "input[placeholder*='Card number' i]", "input[autocomplete='cc-number']", "input[name*='card' i]"]);
      results.midtrans.browserDiagnostics = all;
    }
    const month = await find(["input[name='card_exp_month']", "input[autocomplete='cc-exp-month']", "input[placeholder='MM' i]", "input[placeholder*='month' i]"]);
    const year = await find(["input[name='card_exp_year']", "input[autocomplete='cc-exp-year']", "input[placeholder='YY' i]", "input[placeholder*='year' i]"]);
    const expiry = await find(["input[autocomplete='cc-exp']", "input[name*='exp' i]", "input[placeholder*='MM/YY' i]", "input[placeholder*='MM / YY' i]"]);
    const cvv = await find(["input[name='card_cvv']", "input[autocomplete='cc-csc']", "input[placeholder*='CVV' i]", "input[name*='cvv' i]"]);
    if (number && cvv && ((month && year) || expiry)) {
      results.midtrans.browserDiagnostics = await diagnostics();
      await number.fill("4811 1111 1111 1114", { timeout: 8000 });
      if (month && year) { await month.fill("01", { timeout: 8000 }); await year.fill("30", { timeout: 8000 }); }
      else await expiry.fill("01/30", { timeout: 8000 });
      await cvv.fill("123", { timeout: 8000 });
      await cvv.press("Tab").catch(() => {});
      await page.waitForTimeout(1500);
      results.midtrans.cardFieldState = {
        numberLength: (await number.inputValue().catch(() => "")).replace(/\\D/g, "").length,
        expiryLength: (month && year) ? [await month.inputValue().catch(() => ""), await year.inputValue().catch(() => "")] : (await expiry.inputValue().catch(() => "")).length,
        cvvLength: (await cvv.inputValue().catch(() => "")).length,
      };
      let pay = null;
      for (const frame of page.frames()) {
        const candidate = frame.locator("button:has-text('Pay now')").first();
        if (await candidate.count().catch(() => 0) && await candidate.isVisible().catch(() => false)) { pay = candidate; break; }
      }
      if (!pay) throw new Error("Midtrans Pay now button was not found in a visible frame");
      results.midtrans.payButtonState = {
        enabled: await pay.isEnabled().catch(() => false),
        disabled: await pay.getAttribute("disabled").catch(() => null),
        ariaDisabled: await pay.getAttribute("aria-disabled").catch(() => null),
        className: await pay.getAttribute("class").catch(() => null),
      };
      if (!results.midtrans.payButtonState.enabled) throw new Error("Midtrans Pay now remains disabled after card fields were filled");
      const popupPromise = page.waitForEvent("popup", { timeout: 8000 }).catch(() => null);
      await pay.click({ timeout: 8000 });
      const challengePage = await popupPromise;
      const paymentPage = challengePage || page;
      if (challengePage) await challengePage.waitForLoadState("domcontentloaded", { timeout: 15000 }).catch(() => {});
      await paymentPage.waitForTimeout(5000);
      const findOnPaymentPage = async (selectors) => {
        for (const frame of paymentPage.frames()) for (const selector of selectors) {
          const locator = frame.locator(selector).first();
          if (!(await locator.count().catch(() => 0))) continue;
          if (!(await locator.isVisible().catch(() => false))) continue;
          if (!(await locator.isEnabled().catch(() => false))) continue;
          return locator;
        }
        return null;
      };
      const otp = await findOnPaymentPage(["input[name='otp']", "input[placeholder*='OTP' i]", "input[type='password']"]);
      if (otp) {
        await otp.fill("112233", { timeout: 8000 });
        const verify = await findOnPaymentPage(["button:has-text('OK')", "button:has-text('Verify')", "button:has-text('Submit')"]);
        if (!verify) throw new Error("Midtrans 3DS challenge has no visible verification control");
        await verify.click({ timeout: 8000 });
      }
      await paymentPage.waitForTimeout(10000);
      results.midtrans.browserAttempt = challengePage ? "submitted_sandbox_test_card_popup_challenge" : "submitted_sandbox_test_card_same_page";
      if (challengePage) results.midtrans.challengePageUrl = challengePage.url();
      results.midtrans.browserDiagnostics = await diagnostics();
    } else {
      results.midtrans.browserAttempt = "snap_loaded_card_fields_not_detected";
      results.midtrans.browserDiagnostics = await diagnostics();
    }
  } catch (error) {
    results.midtrans.browserAttempt = "snap_created_browser_flow_unconfirmed: " + String(error).slice(0, 200);
  } finally {
    if (snapBrowser) await snapBrowser.close().catch(() => {});
  }
  for (let i = 0; i < 18; i++) {
    const current = await rest("pos_sales?select=id,payment_status&id=eq." + midtransSale.sale_id);
    const events = await rest("pos_provider_events?select=id,applied,transaction_status&sale_id=eq." + midtransSale.sale_id);
    if (current[0] && current[0].payment_status === "paid" && events.some((e) => e.applied === true && ["settlement", "capture"].includes(String(e.transaction_status).toLowerCase()))) {
      results.midtrans.status = "provider_event_applied";
      results.midtrans.providerEventIds = events.filter((e) => e.applied).map((e) => e.id);
      break;
    }
    await sleep(5000);
  }
} catch (error) {
  results.midtrans = { status: "blocked_or_failed", reason: String(error).slice(0, 400) };
}

if (results.midtrans?.status === "provider_event_applied") {
  const expectedCash = 100000 + results.cash.totalIdr;
  const reconciliation = await edge("dlice-orders", cashier.accessToken, {
    action: "erp-reconcile-cash-drawer", branch_id: branchId, shift_id: shift.id,
    counted_cash_idr: expectedCash, reason: "QA E6 exact cash drawer count after verified payments",
  });
  assert(reconciliation?.reconciliation?.reconciliationId, "Cash drawer reconciliation snapshot was not persisted.");
  const closed = await edge("dlice-orders", cashier.accessToken, {
    action: "erp-close-shift", shift_id: shift.id, counted_cash_idr: expectedCash,
    notes: "QA E6 shift close after verified payment and cash reconciliation",
  });
  assert(closed?.ok && closed?.shift?.status === "closed", "Cashier shift close did not complete.");
  const [cashSnapshots, closeSnapshots] = await Promise.all([
    rest("pos_cash_reconciliation_snapshots?select=id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot&shift_id=eq." + shift.id),
    rest("pos_shift_close_snapshots?select=id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot&shift_id=eq." + shift.id),
  ]);
  assert.equal(cashSnapshots.length, 1, "Exactly one immutable cash reconciliation snapshot is required.");
  assert.equal(closeSnapshots.length, 1, "Exactly one immutable shift-close snapshot is required.");
  assert.equal(Number(cashSnapshots[0].expected_cash_idr), expectedCash);
  assert.equal(Number(cashSnapshots[0].counted_cash_idr), expectedCash);
  assert.equal(Number(closeSnapshots[0].expected_cash_idr), expectedCash);
  assert.equal(Number(closeSnapshots[0].counted_cash_idr), expectedCash);
  results.cashReconciliation = { status: "reconciled", snapshotId: cashSnapshots[0].id, expectedCashIdr: expectedCash, countedCashIdr: expectedCash };
  results.shiftClose = { status: "closed", snapshotId: closeSnapshots[0].id, varianceIdr: Number(closeSnapshots[0].variance_idr) };
} else {
  results.cashReconciliation = { status: "blocked", reason: "Pending/unverified Midtrans payment prevents cash drawer reconciliation." };
  results.shiftClose = { status: "blocked", reason: "Shift close requires zero pending payments and a matching cash reconciliation snapshot." };
}

console.log(JSON.stringify(results, null, 2));
assert(results.manual.bank_transfer && results.manual.bank_transfer.settlement.status === "matched");
assert(results.manual.qris && results.manual.qris.settlement.status === "matched");
assert(results.cash && results.cash.receiptId);
assert(results.crossTenantDenied);
assert(results.cashReconciliation?.status === "reconciled", "POS E6 requires a persisted cash reconciliation snapshot.");
assert(results.shiftClose?.status === "closed", "POS E6 requires an immutable shift-close snapshot.");
if (!results.midtrans || results.midtrans.status !== "provider_event_applied") {
  console.error("Midtrans E6 remains BLOCKED: no applied provider event was observed.");
  process.exitCode = 2;
}
