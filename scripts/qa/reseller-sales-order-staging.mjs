import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";
import { discoverResellerE6Fixture } from "./reseller-e6-fixture-discovery.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const anon = process.env.STAGING_SUPABASE_ANON_KEY || process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const service = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const resellerUserId = String(process.env.STAGING_RESELLER_USER_ID || "").trim();

const runKey = String(process.env.GITHUB_RUN_ID || Date.now()) + "-" +
  String(process.env.GITHUB_RUN_ATTEMPT || "1") + "-" + randomBytes(4).toString("hex");

assert(base && anon && service, "Staging URL, public key, and service-role key are required.");
const fixture = await discoverResellerE6Fixture({ baseUrl: base, serviceRoleKey: service });
const resellerTenantId = fixture.tenantId;
const resellerBranchId = fixture.branchId;
assert.match(resellerUserId, /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
  "STAGING_RESELLER_USER_ID must identify the existing approved Reseller fixture.");

const headers = (key = service, extra = {}) => ({
  apikey: key,
  Authorization: "Bearer " + key,
  ...extra,
});

async function request(url, options = {}) {
  const response = await fetch(url, options);
  const raw = await response.text();
  let body;
  try { body = raw ? JSON.parse(raw) : null; } catch { body = raw; }
  if (!response.ok) {
    throw new Error((options.method || "GET") + " " + url + " -> " +
      response.status + ": " + JSON.stringify(body));
  }
  return body;
}

const rest = (path) => request(base + "/rest/v1/" + path, {
  headers: headers(service),
});

const edge = (name, accessToken, body) => request(base + "/functions/v1/" + name, {
  method: "POST",
  headers: {
    apikey: anon,
    Authorization: "Bearer " + accessToken,
    "Content-Type": "application/json",
  },
  body: JSON.stringify(body),
});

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

const session = await tokenForExistingUser({
  baseUrl: base,
  publicKey: anon,
  serviceRoleKey: service,
  userId: resellerUserId,
});

try {
  const catalogResponse = await edge("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-order-catalog",
    branch_id: resellerBranchId,
  });
  assert.equal(catalogResponse.reseller_tenant_id, resellerTenantId);
  assert.equal(catalogResponse.branch_id, resellerBranchId);
  const catalog = Array.isArray(catalogResponse.catalog) ? catalogResponse.catalog : [];
  assert(catalog.length > 0, "No published D'Lice reseller catalog with active quantity tiers is available.");

  const selectedProduct = catalog.find((product) => Array.isArray(product.tiers) && product.tiers.length > 0);
  assert(selectedProduct, "Published reseller catalog contains no active quantity price tier.");
  const selectedTier = [...selectedProduct.tiers].sort((a, b) =>
    Number(a.min_quantity) - Number(b.min_quantity))[0];
  const quantity = Number(selectedTier.min_quantity);
  assert(Number.isSafeInteger(quantity) && quantity > 0, "Selected tier has an invalid minimum quantity.");
  if (selectedTier.max_quantity !== null && typeof selectedTier.max_quantity !== "undefined") {
    assert(quantity <= Number(selectedTier.max_quantity), "Selected tier has an invalid quantity range.");
  }

  const fulfillmentDate = jakartaDatePlus(10);
  const idempotencyKey = "qa-reseller-order-e2e-" + runKey;
  const customerReference = "QA-RESELLER-ORDER-" + runKey;
  const payload = {
    action: "erp-create-reseller-sales-order",
    branch_id: resellerBranchId,
    fulfillment_date: fulfillmentDate,
    items: [{ product_id: selectedProduct.product_id, quantity }],
    idempotency_key: idempotencyKey,
    customer_reference: customerReference,
  };

  const created = await edge("dlice-orders", session.accessToken, payload);
  assert(created && created.orderId, "Authenticated reseller Edge action did not return an order ID.");
  assert.equal(created.replayed, false, "First submission unexpectedly replayed an existing order.");

  const replayed = await edge("dlice-orders", session.accessToken, payload);
  assert.equal(replayed.orderId, created.orderId, "Idempotent retry returned a different order.");
  assert.equal(replayed.replayed, true, "Same idempotency key and payload did not replay the original order.");

  const orderFilter = encodeURIComponent(created.orderId);
  const [orders, items, snapshots, events, idempotency] = await Promise.all([
    rest("reseller_sales_orders?select=id,seller_tenant_id,reseller_tenant_id,reseller_branch_id,submitted_by,order_status,payment_status,fulfillment_status,subtotal_idr,total_idr&id=eq." + orderFilter),
    rest("reseller_sales_order_items?select=id,order_id,product_id,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderFilter),
    rest("reseller_order_price_snapshots?select=id,order_id,order_item_id,seller_tenant_id,policy_id,policy_version,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderFilter),
    rest("reseller_order_events?select=id,order_id,event_type,actor_user_id&order_id=eq." + orderFilter),
    rest("reseller_order_idempotency?select=reseller_tenant_id,actor_user_id,idempotency_key,order_id&order_id=eq." + orderFilter),
  ]);

  assert.equal(orders.length, 1, "Exactly one reseller order must be persisted.");
  assert.equal(items.length, 1, "Exactly one reseller order item must be persisted.");
  assert.equal(snapshots.length, 1, "Exactly one immutable price snapshot must be persisted.");
  assert.equal(events.filter((event) => event.event_type === "order.submitted").length, 1,
    "Exactly one order.submitted timeline event must be persisted.");
  assert.equal(idempotency.length, 1, "Exactly one idempotency record must be persisted.");

  const order = orders[0];
  const item = items[0];
  const snapshot = snapshots[0];
  assert.equal(order.seller_tenant_id, catalogResponse.seller_tenant_id);
  assert.equal(order.reseller_tenant_id, resellerTenantId);
  assert.equal(order.reseller_branch_id, resellerBranchId);
  assert.equal(order.submitted_by, resellerUserId);
  assert.equal(order.order_status, "submitted");
  assert.equal(order.payment_status, "unpaid");
  assert.equal(order.fulfillment_status, "unassigned");
  assert.equal(item.product_id, selectedProduct.product_id);
  assert.equal(Number(item.quantity), quantity);
  assert.equal(Number(item.unit_price_idr), Number(selectedTier.unit_price_idr));
  assert.equal(Number(item.line_total_idr), quantity * Number(selectedTier.unit_price_idr));
  assert.equal(Number(order.subtotal_idr), Number(item.line_total_idr));
  assert.equal(Number(order.total_idr), Number(item.line_total_idr));
  assert.equal(snapshot.seller_tenant_id, catalogResponse.seller_tenant_id);
  assert.equal(snapshot.order_item_id, item.id);
  assert.equal(snapshot.policy_id, selectedTier.policy_id);
  assert.equal(Number(snapshot.policy_version), Number(selectedTier.policy_version));
  assert.equal(Number(snapshot.quantity), quantity);
  assert.equal(Number(snapshot.unit_price_idr), Number(selectedTier.unit_price_idr));
  assert.equal(events[0].actor_user_id, resellerUserId);
  assert.equal(idempotency[0].reseller_tenant_id, resellerTenantId);
  assert.equal(idempotency[0].actor_user_id, resellerUserId);
  assert.equal(idempotency[0].idempotency_key, idempotencyKey);

  const history = await edge("dlice-orders", session.accessToken, {
    action: "erp-list-reseller-sales-orders",
    branch_id: resellerBranchId,
    limit: 20,
  });
  const historyRows = Array.isArray(history.orders) ? history.orders :
    Array.isArray(history.sales_orders) ? history.sales_orders : [];
  assert(historyRows.some((row) => row.id === created.orderId || row.order_id === created.orderId),
    "Authenticated reseller order history does not include the newly created order.");

  const result = {
    status: "PASS",
    orderId: created.orderId,
    productId: selectedProduct.product_id,
    quantity,
    unitPriceIdr: Number(item.unit_price_idr),
    lineTotalIdr: Number(item.line_total_idr),
    policyId: snapshot.policy_id,
    policyVersion: Number(snapshot.policy_version),
    evidence: {
      order: true,
      item: true,
      immutablePriceSnapshot: true,
      submittedTimelineEvent: true,
      idempotencyRecord: true,
      retryReplay: true,
      authenticatedHistoryRead: true,
    },
    releaseBoundary: "order-only; payment, stock, production, fulfillment and Finance E6 remain separate",
  };
  process.stdout.write(JSON.stringify(result, null, 2) + "\n");
} finally {
  await revokeLocalSession({
    baseUrl: base,
    publicKey: anon,
    accessToken: session.accessToken,
  }).catch(() => false);
}
