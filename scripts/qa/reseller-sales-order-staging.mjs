import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const anon = process.env.STAGING_SUPABASE_ANON_KEY || process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const service = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const resellerUserId = String(process.env.STAGING_RESELLER_USER_ID || "").trim();
const resellerTenantId = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const resellerBranchId = "a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a";
const wrongTenantBranchId = "90000000-0000-4000-8000-000000000001";
const platformOwnerUserId = "378f02bc-2719-4b07-9107-4ce94299aa27";
const runKey = String(process.env.GITHUB_RUN_ID || Date.now()) + "-" +
  String(process.env.GITHUB_RUN_ATTEMPT || "1") + "-" + randomBytes(4).toString("hex");

assert(base && anon && service, "Staging URL, public key, and service-role key are required.");
assert.match(resellerUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
  "STAGING_RESELLER_USER_ID must identify the existing approved Reseller fixture.");

const headers = (key = service, extra = {}) => ({
  apikey: key,
  Authorization: "Bearer " + key,
  ...extra,
});

async function request(url, options = {}, allowHttpError = false) {
  const response = await fetch(url, options);
  const raw = await response.text();
  let body;
  try { body = raw ? JSON.parse(raw) : null; } catch { body = raw; }
  if (!response.ok && !allowHttpError) {
    throw new Error((options.method || "GET") + " " + url + " -> " +
      response.status + ": " + JSON.stringify(body));
  }
  return { status: response.status, body };
}

async function rest(path) {
  const result = await request(base + "/rest/v1/" + path, { headers: headers(service) });
  assert.equal(result.status, 200, "Read-only Staging verification failed HTTP " + result.status + ".");
  assert.ok(Array.isArray(result.body), "Read-only Staging verification returned a non-array response.");
  return result.body;
}

const edgeRaw = (name, accessToken, payload) => request(base + "/functions/v1/" + name, {
  method: "POST",
  headers: {
    apikey: anon,
    Authorization: "Bearer " + accessToken,
    "Content-Type": "application/json",
  },
  body: JSON.stringify(payload),
}, true);
async function edge(name, accessToken, payload) {
  const result = await edgeRaw(name, accessToken, payload);
  if (result.status < 200 || result.status >= 300) {
    throw new Error("Edge action " + name + " failed HTTP " + result.status + ": " + JSON.stringify(result.body));
  }
  return result.body;
}

function jakartaDatePlus(days) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Jakarta",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date());
  const value = (key) => parts.find((part) => part.type === key)?.value || "";
  const date = new Date(Date.UTC(Number(value("year")), Number(value("month")) - 1, Number(value("day"))));
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

const memberships = await rest(
  "tenant_memberships?select=tenant_id,role,status&user_id=eq." +
  encodeURIComponent(resellerUserId) + "&status=eq.active",
);
assert.equal(memberships.length, 1, "Reseller fixture must have exactly one active membership.");
assert.equal(memberships[0].tenant_id, resellerTenantId,
  "Reseller fixture membership must be scoped to the approved staging reseller tenant.");
  const profile = await rest(
    "admin_profiles?select=role,is_active,permissions&user_id=eq." + encodeURIComponent(resellerUserId),
  );
  assert.equal(profile.length, 1, "Reseller fixture must have one active application profile.");
  assert.equal(profile[0].role, "sales_admin");
  assert.equal(profile[0].is_active, true);
  assert.deepEqual([...profile[0].permissions].sort(), ["catalog", "orders"]);

  const assignments = await rest(
    "branch_assignments?select=branch_id,job_position_id,employment_status,starts_on,ends_on&user_id=eq." +
      encodeURIComponent(resellerUserId) + "&branch_id=eq." + resellerBranchId + "&employment_status=eq.active",
  );
  assert.equal(assignments.length, 1, "Reseller fixture must have exactly one active branch assignment.");
  assert.equal(assignments[0].branch_id, resellerBranchId);
  assert.ok(assignments[0].starts_on <= new Date().toISOString().slice(0, 10));
  assert.ok(!assignments[0].ends_on || assignments[0].ends_on >= new Date().toISOString().slice(0, 10));


const session = await tokenForExistingUser({
  baseUrl: base,
  publicKey: anon,
  serviceRoleKey: service,
  userId: resellerUserId,
});
let ownerSession = null;

try {
  ownerSession = await tokenForExistingUser({
    baseUrl: base,
    publicKey: anon,
    serviceRoleKey: service,
    userId: platformOwnerUserId,
  });
  const ownerAuth = await request(base + "/auth/v1/user", {
    headers: { apikey: anon, Authorization: "Bearer " + ownerSession.accessToken },
  });
  assert.equal(ownerAuth.status, 200, "Supabase Auth did not validate the Platform Owner session.");
  assert.equal(ownerAuth.body.id, platformOwnerUserId, "Platform Owner identity mismatch.");
  const catalogResponse = await edge("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-order-catalog",
    branch_id: resellerBranchId,
  });
  assert.equal(catalogResponse.reseller_tenant_id, resellerTenantId);
  assert.equal(catalogResponse.branch_id, resellerBranchId);
  const wrongBranchCatalog = await edgeRaw("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-order-catalog", branch_id: wrongTenantBranchId,
  });
  assert.equal(wrongBranchCatalog.status, 403,
    "A reseller member must not read the D'Lice standard tenant catalog through another tenant branch.");
  const wrongBranchHistory = await edgeRaw("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-sales-orders", branch_id: wrongTenantBranchId, limit: 20,
  });
  assert.equal(wrongBranchHistory.status, 403,
    "A reseller member must not list orders through another tenant branch.");
  const catalog = Array.isArray(catalogResponse.catalog) ? catalogResponse.catalog : [];
  assert(catalog.length > 0, "No published D'Lice reseller catalog with active quantity tiers is available.");

  const selectedProduct = catalog.find((product) => Array.isArray(product.tiers) && product.tiers.length > 0);
  assert(selectedProduct, "Published reseller catalog contains no active quantity price tier.");
  const sortedTiers = [...selectedProduct.tiers].sort((a, b) =>
    Number(a.min_quantity) - Number(b.min_quantity));
  const selectedTier = sortedTiers.find((tier) => Number(tier.min_quantity) === 3) || sortedTiers[0];
  const quantity = Number(selectedTier.min_quantity);
  assert(Number.isSafeInteger(quantity) && quantity > 0, "Selected tier has an invalid minimum quantity.");
  if (selectedTier.max_quantity !== null && typeof selectedTier.max_quantity !== "undefined") {
    assert(quantity <= Number(selectedTier.max_quantity), "Selected tier has an invalid quantity range.");
  }

  const fulfillmentDate = jakartaDatePlus(3);
  const idempotencyKey = "qa-reseller-provisional-e2e-" + runKey;
  const customerReference = "QA-RESELLER-PROVISIONAL-" + runKey;
  const payload = {
    action: "erp-create-reseller-sales-order",
    branch_id: resellerBranchId,
    fulfillment_date: fulfillmentDate,
    items: [{ product_id: selectedProduct.product_id, quantity }],
    idempotency_key: idempotencyKey,
    customer_reference: customerReference,
  };

  const deniedCreateKey = "qa-reseller-wrong-tenant-create-" + runKey;
  const deniedCreate = await edgeRaw("dlice-orders", session.accessToken, {
    ...payload, branch_id: wrongTenantBranchId, idempotency_key: deniedCreateKey,
  });
  assert.equal(deniedCreate.status, 403,
    "A reseller member must not create an order in a branch belonging to another tenant.");
  const deniedCreateIdempotency = await rest(
    "reseller_order_idempotency?select=idempotency_key&idempotency_key=eq." + encodeURIComponent(deniedCreateKey),
  );
  assert.equal(deniedCreateIdempotency.length, 0,
    "Cross-tenant order creation must not leave an idempotency record.");

  const created = await edge("dlice-orders", session.accessToken, payload);
  assert(created && created.orderId, "Authenticated reseller Edge action did not return an order ID.");
  assert.equal(created.replayed, false, "First submission unexpectedly replayed an existing order.");
  assert.equal(created.pricingState, "provisional",
    "Order submitted before the H-2 cutoff must remain provisional.");

  const replayed = await edge("dlice-orders", session.accessToken, payload);
  assert.equal(replayed.orderId, created.orderId, "Idempotent retry returned a different order.");
  assert.equal(replayed.replayed, true, "Same idempotency key and payload did not replay the original order.");
  assert.equal(replayed.pricingState, "provisional");

  const deniedEdit = await edgeRaw("dlice-orders", session.accessToken, {
    action: "erp-edit-reseller-sales-order",
    branch_id: wrongTenantBranchId,
    order_id: created.orderId,
    expected_version: 1,
    items: payload.items,
    idempotency_key: "qa-reseller-wrong-tenant-edit-" + runKey,
  });
  assert.equal(deniedEdit.status, 403,
    "A reseller member must not edit an order using another tenant branch context.");

  const orderFilter = encodeURIComponent(created.orderId);
  const [orders, provisionalItems, pricedItems, snapshots, events, idempotency, approvals] = await Promise.all([
    rest("reseller_sales_orders?select=id,seller_tenant_id,reseller_tenant_id,reseller_branch_id,submitted_by,order_status,payment_status,fulfillment_status,subtotal_idr,total_idr,pricing_state,cutoff_at,approval_status,timezone&id=eq." + orderFilter),
    rest("reseller_sales_order_provisional_items?select=id,order_id,product_id,product_name_snapshot,quantity&order_id=eq." + orderFilter),
    rest("reseller_sales_order_items?select=id,order_id,product_id,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderFilter),
    rest("reseller_order_price_snapshots?select=id,order_id,order_item_id,seller_tenant_id,policy_id,policy_version,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderFilter),
    rest("reseller_order_events?select=id,order_id,event_type,actor_user_id&order_id=eq." + orderFilter),
    rest("reseller_order_idempotency?select=reseller_tenant_id,actor_user_id,idempotency_key,order_id&order_id=eq." + orderFilter),
    rest("reseller_order_approvals?select=order_id,approval_type,decision,requested_by&order_id=eq." + orderFilter),
  ]);

  assert.equal(orders.length, 1, "Exactly one provisional reseller order must be persisted.");
  assert.equal(provisionalItems.length, 1, "Exactly one provisional item must be persisted.");
  assert.equal(pricedItems.length, 0, "No priced order item may exist before the cutoff.");
  assert.equal(snapshots.length, 0, "No immutable price snapshot may exist before the cutoff.");
  assert.equal(events.filter((event) => event.event_type === "order.provisional").length, 1,
    "Exactly one order.provisional timeline event must be persisted.");
  assert.equal(idempotency.length, 1, "Exactly one idempotency record must be persisted.");
  assert.equal(approvals.length, 1, "Exactly one HQ approval request must be persisted.");
  assert.equal(approvals[0].decision, "pending");

  const order = orders[0];
  const item = provisionalItems[0];
  assert.equal(order.seller_tenant_id, catalogResponse.seller_tenant_id);
  assert.equal(order.reseller_tenant_id, resellerTenantId);
  assert.equal(order.reseller_branch_id, resellerBranchId);
  assert.equal(order.submitted_by, resellerUserId);
  assert.equal(order.order_status, "submitted");
  assert.equal(order.payment_status, "unpaid");
  assert.equal(order.fulfillment_status, "unassigned");
  assert.equal(order.pricing_state, "provisional");
  assert.equal(order.approval_status, "pending");
  assert.equal(order.timezone, "Asia/Jakarta");
  assert.equal(Number(order.subtotal_idr), 0);
  assert.equal(Number(order.total_idr), 0);
  assert.ok(new Date(order.cutoff_at).getTime() > Date.now(),
    "Persisted Asia/Jakarta H-2 cutoff must still be in the future.");
  assert.equal(item.product_id, selectedProduct.product_id);
  assert.equal(Number(item.quantity), quantity);
  assert.equal(events[0].actor_user_id, resellerUserId);
  assert.equal(idempotency[0].reseller_tenant_id, resellerTenantId);
  assert.equal(idempotency[0].actor_user_id, resellerUserId);
  assert.equal(idempotency[0].idempotency_key, idempotencyKey);

  const nonOwnerApprovalInbox = await edgeRaw("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-order-approvals", limit: 50,
  });
  assert.equal(nonOwnerApprovalInbox.status, 423,
    "Reseller members must not access the Platform Owner approval inbox.");

  const ownerApprovalInbox = await edgeRaw("dlice-orders", ownerSession.accessToken, {
    action: "erp-list-reseller-order-approvals", limit: 50,
  });
  assert.equal(ownerApprovalInbox.status, 200,
    "Platform Owner approval inbox must work without a reseller branch_id.");
  assert.ok(Array.isArray(ownerApprovalInbox.body.approvals),
    "Platform Owner approval inbox must return an approvals array.");

  const prematureApproval = await edgeRaw("dlice-orders", ownerSession.accessToken, {
    action: "erp-decide-reseller-order-approval",
    order_id: created.orderId,
    decision: "approved",
    reason: "QA verifies approval is blocked before cutoff finalization.",
  });
  assert.equal(prematureApproval.status, 409,
    "Platform Owner must not approve a provisional order before cutoff finalization.");
  assert.match(JSON.stringify(prematureApproval.body), /Harga order belum final/i);

  const paymentGuard = await request(base + "/rest/v1/reseller_sales_orders?id=eq." + orderFilter, {
    method: "PATCH",
    headers: headers(service, { "Content-Type": "application/json", Prefer: "return=representation" }),
    body: JSON.stringify({ payment_status: "paid" }),
  }, true);
  assert.notEqual(paymentGuard.status, 204,
    "Payment must not advance while the reseller order price remains provisional.");
  assert.match(JSON.stringify(paymentGuard.body), /RESELLER_PRICE_FINALIZATION_REQUIRED/,
    "Payment guard must fail with the explicit provisional-price error.");

  const cutoffDate = jakartaDatePlus(2);
  const cutoffKey = "qa-reseller-h2-cutoff-" + runKey;
  const cutoff = await edgeRaw("dlice-orders", session.accessToken, {
    action: "erp-create-reseller-sales-order",
    branch_id: resellerBranchId,
    fulfillment_date: cutoffDate,
    items: [{ product_id: selectedProduct.product_id, quantity }],
    idempotency_key: cutoffKey,
    customer_reference: "QA-RESELLER-H2-CUTOFF-" + runKey,
  });
  assert.equal(cutoff.status, 409,
    "A new reseller order at/after the H-2 00:00 Asia/Jakarta cutoff must be rejected.");
  assert.match(JSON.stringify(cutoff.body), /Cutoff pemesanan H-2/i);
  const cutoffIdempotency = await rest(
    "reseller_order_idempotency?select=idempotency_key&idempotency_key=eq." + encodeURIComponent(cutoffKey),
  );
  assert.equal(cutoffIdempotency.length, 0,
    "Rejected H-2 order must not leave an idempotency record.");

  const history = await edge("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-sales-orders",
    branch_id: resellerBranchId,
    limit: 20,
  });
  const historyRows = Array.isArray(history.orders) ? history.orders :
    Array.isArray(history.sales_orders) ? history.sales_orders : [];
  assert(historyRows.some((row) => row.id === created.orderId || row.order_id === created.orderId),
    "Authenticated reseller order history does not include the newly created provisional order.");

  const result = {
    status: "PASS",
    orderId: created.orderId,
    productId: selectedProduct.product_id,
    productName: item.product_name_snapshot,
    quantity,
    expectedAfterCutoffUnitPriceIdr: Number(selectedTier.unit_price_idr),
    expectedAfterCutoffLineTotalIdr: quantity * Number(selectedTier.unit_price_idr),
    policyId: selectedTier.policy_id,
    policyVersion: Number(selectedTier.policy_version),
    pricingState: "provisional",
    cutoffAt: order.cutoff_at,
    timezone: order.timezone,
    approvalStatus: order.approval_status,
    evidence: {
      authenticatedResellerSession: true,
      activeMembership: true,
      activeBranchAssignment: true,
      catalogRead: true,
      wrongTenantCatalogDenied: true,
      wrongTenantOrderHistoryDenied: true,
      wrongTenantCreateDenied: true,
      wrongTenantEditDenied: true,
      provisionalOrderPersisted: true,
      provisionalItemPersisted: true,
      immutablePriceSnapshotNotYetCreated: true,
      idempotentRetry: true,
      nonOwnerApprovalInboxDenied: true,
      ownerApprovalInboxReadWithoutBranchContext: true,
      ownerApprovalBlockedBeforeCutoff: true,
      paymentBlockedBeforeFinalization: true,
      h2CutoffRejected: true,
      authenticatedHistoryRead: true,
    },
    releaseBoundary: "provisional order-only; scheduled cutoff finalization, HQ approval, payment, stock, production, fulfillment and Finance E6 remain separate",
  };
  process.stdout.write(JSON.stringify(result, null, 2) + "\n");
} finally {
  if (ownerSession?.accessToken) {
    await revokeLocalSession({
      baseUrl: base,
      publicKey: anon,
      accessToken: ownerSession.accessToken,
    }).catch(() => false);
  }
  await revokeLocalSession({
    baseUrl: base,
    publicKey: anon,
    accessToken: session.accessToken,
  }).catch(() => false);
}
