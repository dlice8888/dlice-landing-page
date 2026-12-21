#!/usr/bin/env node
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY || process.env.STAGING_SUPABASE_ANON_KEY || "";
const serviceKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const resellerUserId = String(process.env.STAGING_RESELLER_USER_ID || "").trim();
const tenantId = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const branchId = "a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a";
const sellerTenantId = "00000000-0000-4000-8000-000000000001";
const effectiveFrom = "2026-12-21T17:00:00+00:00";
const runKey = String(process.env.GITHUB_RUN_ID || Date.now()) + "-" +
  String(process.env.GITHUB_RUN_ATTEMPT || "1") + "-" + randomBytes(4).toString("hex");
const quantities = [1, 2, 3, 9, 10, 24, 25, 49, 50, 99, 100, 499, 500];
const productSpecs = [
  { slug: "bola-salju", name: "Bola Salju", retail: 100000, prices: [100000, 85000, 80000, 75000, 70000, 65000, 60000] },
  { slug: "nastar", name: "Nastar", retail: 120000, prices: [120000, 105000, 100000, 95000, 90000, 85000, 80000] },
  { slug: "lidah-kucing-rainbow", name: "Lidah Kucing Rainbow", retail: 115000, prices: [115000, 100000, 95000, 90000, 85000, 80000, 75000] },
  { slug: "rambutan-cookies", name: "Rambutan Cookies", retail: 130000, prices: [130000, 115000, 110000, 105000, 100000, 95000, 90000] },
];
const tierMins = [1, 3, 10, 25, 50, 100, 500];
const tierMaxes = [2, 9, 24, 49, 99, 499, null];
const expectedPrice = (spec, quantity) => {
  let index = 0;
  for (let i = 0; i < tierMins.length; i++) if (quantity >= tierMins[i]) index = i;
  return spec.prices[index];
};
const expectedTierMin = (quantity) => {
  let min = 1;
  for (const candidate of tierMins) if (quantity >= candidate) min = candidate;
  return min;
};
assert.equal(process.env.CONFIRM_STAGING_MUTATIONS, "true",
  "Explicit Staging mutation confirmation is required.");
assert.equal(base, "https://higoadrzxnhzbbwhdbmh.supabase.co",
  "Refusing to operate outside the approved D'Lice Staging project.");
assert.ok(publicKey && serviceKey, "Staging public and service-role keys are required.");
assert.match(resellerUserId,
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
  "STAGING_RESELLER_USER_ID must identify the existing approved reseller identity.");

const headers = (key, extra = {}) => ({ apikey: key, Authorization: "Bearer " + key, ...extra });
async function request(url, options = {}) {
  const response = await fetch(url, options);
  const raw = await response.text();
  let body;
  try { body = raw ? JSON.parse(raw) : null; } catch { body = raw; }
  return { status: response.status, body };
}
async function rest(path) {
  const result = await request(base + "/rest/v1/" + path, { headers: headers(serviceKey) });
  assert.equal(result.status, 200, "Read-only Staging verification failed HTTP " + result.status + ".");
  assert.ok(Array.isArray(result.body), "Read-only Staging verification returned a non-array response.");
  return result.body;
}
async function edge(accessToken, payload) {
  const result = await request(base + "/functions/v1/dlice-orders", {
    method: "POST",
    headers: { apikey: publicKey, Authorization: "Bearer " + accessToken, "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  return result;
}
let lastCreateAt = 0;
async function createOrder(accessToken, payload) {
  const waitMs = Math.max(0, 5100 - (Date.now() - lastCreateAt));
  if (waitMs) await new Promise((resolve) => setTimeout(resolve, waitMs));
  const result = await edge(accessToken, payload);
  lastCreateAt = Date.now();
  return result;
}
function jakartaDatePlus(days) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Jakarta", year: "numeric", month: "2-digit", day: "2-digit",
  }).formatToParts(new Date());
  const get = (key) => parts.find((part) => part.type === key)?.value || "";
  const date = new Date(Date.UTC(Number(get("year")), Number(get("month")) - 1, Number(get("day"))));
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}
const query = (entries) => {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(entries)) params.set(key, value);
  return params.toString();
};
let session;
try {
  session = await tokenForExistingUser({
    baseUrl: base, publicKey, serviceRoleKey: serviceKey, userId: resellerUserId,
  });
  const auth = await request(base + "/auth/v1/user", {
    headers: { apikey: publicKey, Authorization: "Bearer " + session.accessToken },
  });
  assert.equal(auth.status, 200, "Supabase Auth did not validate the reseller session.");
  assert.equal(auth.body.id, resellerUserId, "Authenticated reseller identity mismatch.");

  const memberships = await rest("tenant_memberships?" + query({
    select: "tenant_id,role,status", user_id: "eq." + resellerUserId, tenant_id: "eq." + tenantId, status: "eq.active",
  }));
  assert.equal(memberships.length, 1, "Reseller must have exactly one active tenant membership.");
  assert.equal(memberships[0].tenant_id, tenantId);
  assert.ok(["tenant_owner", "tenant_admin"].includes(memberships[0].role),
    "This fixture must be an authorized reseller tenant owner/admin; non-admin members require branch assignment.");

  const branches = await rest("branches?" + query({
    select: "id,tenant_id,status,timezone", id: "eq." + branchId,
  }));
  assert.equal(branches.length, 1);
  assert.equal(branches[0].tenant_id, tenantId);
  assert.equal(branches[0].status, "active");
  assert.equal(branches[0].timezone, "Asia/Jakarta");

  const products = await rest("products?" + query({
    select: "id,slug,name,is_active", slug: "in.(" + productSpecs.map((p) => p.slug).join(",") + ")",
  }));
  assert.equal(products.length, 4, "All four approved Cookies products must exist exactly once.");
  const productBySlug = new Map(products.map((p) => [p.slug, p]));
  for (const spec of productSpecs) {
    const product = productBySlug.get(spec.slug);
    assert.ok(product && product.is_active, "Cookies product is missing or inactive: " + spec.slug);
    assert.equal(product.name, spec.name);
  }

  const policies = await rest("customer_price_policies?" + query({
    select: "id,product_id,customer_type,scope,min_quantity,max_quantity,unit_price_idr,effective_from,effective_to,version,created_by",
    seller_tenant_id: "eq." + sellerTenantId,
    effective_from: "eq." + effectiveFrom,
    product_id: "in.(" + products.map((p) => p.id).join(",") + ")",
  }));
  assert.equal(policies.length, 32, "Expected exactly 32 effective Cookies price policies.");
  assert.equal(policies.filter((p) => p.customer_type === "standard").length, 4);
  assert.equal(policies.filter((p) => p.customer_type === "reseller").length, 28);
  assert.ok(policies.every((p) => p.scope === "central" && p.effective_to === null));
  for (const spec of productSpecs) {
    const product = productBySlug.get(spec.slug);
    const standardPolicy = policies.find((p) => p.product_id === product.id && p.customer_type === "standard");
    assert.ok(standardPolicy, "Retail policy is missing for " + spec.slug);
    assert.equal(Number(standardPolicy.min_quantity), 1);
    assert.equal(standardPolicy.max_quantity, null);
    assert.equal(Number(standardPolicy.unit_price_idr), spec.retail);
  }
  assert.equal(new Set(policies.map((p) => p.created_by)).size, 1,
    "All approved price policies must retain the same Owner audit actor.");

  const catalogResult = await edge(session.accessToken, {
    action: "erp-list-reseller-order-catalog", branch_id: branchId,
  });
  assert.equal(catalogResult.status, 200, "Authenticated reseller catalog read failed.");
  const catalog = catalogResult.body.catalog || [];
  assert.equal(catalogResult.body.seller_tenant_id, sellerTenantId);
  assert.equal(catalogResult.body.reseller_tenant_id, tenantId);
  assert.equal(catalogResult.body.branch_id, branchId);
  assert.equal(catalog.length, 4, "Published reseller catalog must contain exactly four Cookies products.");

  const fulfillmentDate = jakartaDatePlus(3);
  const evidence = [];
  const orderPayloads = [];
  const tiersBySlug = new Map();
  for (const spec of productSpecs) {
    const product = productBySlug.get(spec.slug);
    const catalogProduct = catalog.find((p) => p.product_id === product.id);
    assert.ok(catalogProduct, "Product is missing from the published reseller catalog: " + spec.slug);
    const tiers = [...(catalogProduct.tiers || [])].sort((a, b) => Number(a.min_quantity) - Number(b.min_quantity));
    assert.equal(tiers.length, 7, "Each Cookies product must expose seven active reseller tiers.");
    for (let i = 0; i < 7; i++) {
      assert.equal(Number(tiers[i].min_quantity), tierMins[i]);
      assert.equal(tiers[i].max_quantity === null ? null : Number(tiers[i].max_quantity), tierMaxes[i]);
      assert.equal(Number(tiers[i].unit_price_idr), spec.prices[i]);
      const policy = policies.find((p) => p.id === tiers[i].policy_id);
      assert.ok(policy, "Catalog tier must reference the approved effective policy.");
    }
    tiersBySlug.set(spec.slug, tiers);
  }

  // One order contains all four Cookies SKUs at the same quantity. This covers
  // 52 SKU/quantity combinations with 13 persistent QA orders, not 52 orders.
  for (const quantity of quantities) {
    const itemsPayload = productSpecs.map((spec) => ({
      product_id: productBySlug.get(spec.slug).id,
      quantity,
    }));
    const payload = {
      action: "erp-create-reseller-sales-order",
      branch_id: branchId,
      fulfillment_date: fulfillmentDate,
      items: itemsPayload,
      idempotency_key: "qa-cookies-" + runKey + "-all-products-" + quantity,
      customer_reference: "QA-COOKIES-" + runKey + "-ALL-" + quantity,
    };
    const created = await createOrder(session.accessToken, payload);
    assert.equal(created.status, 201,
      "Cookies order creation failed at quantity " + quantity + " (HTTP " + created.status + ").");
    assert.ok(created.body.orderId);
    assert.equal(created.body.replayed, false);
    orderPayloads.push({ orderId: created.body.orderId, quantity });

    const [orders, items, snapshots, events, idem] = await Promise.all([
      rest("reseller_sales_orders?" + query({
        select: "id,seller_tenant_id,reseller_tenant_id,reseller_branch_id,submitted_by,fulfillment_date,timezone,order_status,payment_status,fulfillment_status,subtotal_idr,total_idr",
        id: "eq." + created.body.orderId,
      })),
      rest("reseller_sales_order_items?" + query({
        select: "id,order_id,product_id,product_name_snapshot,quantity,unit_price_idr,line_total_idr",
        order_id: "eq." + created.body.orderId,
      })),
      rest("reseller_order_price_snapshots?" + query({
        select: "id,order_id,order_item_id,seller_tenant_id,policy_id,policy_version,policy_scope,quantity,unit_price_idr,line_total_idr",
        order_id: "eq." + created.body.orderId,
      })),
      rest("reseller_order_events?" + query({
        select: "id,order_id,event_type,actor_user_id", order_id: "eq." + created.body.orderId,
      })),
      rest("reseller_order_idempotency?" + query({
        select: "reseller_tenant_id,actor_user_id,idempotency_key,order_id",
        order_id: "eq." + created.body.orderId,
      })),
    ]);
    assert.equal(orders.length, 1);
    assert.equal(items.length, 4);
    assert.equal(snapshots.length, 4);
    assert.equal(events.filter((e) => e.event_type === "order.submitted").length, 1);
    assert.equal(idem.length, 1);
    const order = orders[0];
    let expectedSubtotal = 0;
    assert.equal(order.seller_tenant_id, sellerTenantId);
    assert.equal(order.reseller_tenant_id, tenantId);
    assert.equal(order.reseller_branch_id, branchId);
    assert.equal(order.submitted_by, resellerUserId);
    assert.equal(order.fulfillment_date, fulfillmentDate);
    assert.equal(order.timezone, "Asia/Jakarta");
    assert.equal(order.order_status, "submitted");
    assert.equal(order.payment_status, "unpaid");
    assert.equal(order.fulfillment_status, "unassigned");
    for (const spec of productSpecs) {
      const product = productBySlug.get(spec.slug);
      const item = items.find((row) => row.product_id === product.id);
      assert.ok(item, "Missing order line for " + spec.slug);
      const snapshot = snapshots.find((row) => row.order_item_id === item.id);
      assert.ok(snapshot, "Missing immutable price snapshot for " + spec.slug);
      const tiers = tiersBySlug.get(spec.slug);
      const price = expectedPrice(spec, quantity);
      const expectedPolicy = tiers.find((t) => Number(t.min_quantity) === expectedTierMin(quantity));
      assert.equal(item.product_name_snapshot, spec.name);
      assert.equal(Number(item.quantity), quantity);
      assert.equal(Number(item.unit_price_idr), price);
      assert.equal(Number(item.line_total_idr), quantity * price);
      assert.equal(snapshot.seller_tenant_id, sellerTenantId);
      assert.equal(snapshot.policy_id, expectedPolicy.policy_id);
      assert.equal(Number(snapshot.policy_version), Number(expectedPolicy.policy_version));
      assert.equal(snapshot.policy_scope, "central");
      assert.equal(Number(snapshot.quantity), quantity);
      assert.equal(Number(snapshot.unit_price_idr), price);
      assert.equal(Number(snapshot.line_total_idr), quantity * price);
      expectedSubtotal += quantity * price;
      evidence.push({
        product: spec.name, quantity, unit_price_idr: price, line_total_idr: quantity * price,
        order_id: created.body.orderId, snapshot_verified: true,
      });
    }
    assert.equal(Number(order.subtotal_idr), expectedSubtotal);
    assert.equal(Number(order.total_idr), expectedSubtotal);
    assert.equal(events[0].actor_user_id, resellerUserId);
    assert.equal(idem[0].reseller_tenant_id, tenantId);
    assert.equal(idem[0].actor_user_id, resellerUserId);
    assert.equal(idem[0].idempotency_key, payload.idempotency_key);
  }

  const replayPayload = {
    action: "erp-create-reseller-sales-order",
    branch_id: branchId,
    fulfillment_date: fulfillmentDate,
    items: productSpecs.map((spec) => ({ product_id: productBySlug.get(spec.slug).id, quantity: 1 })),
    idempotency_key: "qa-cookies-replay-" + runKey,
    customer_reference: "QA-COOKIES-REPLAY-" + runKey,
  };
  const first = await createOrder(session.accessToken, replayPayload);
  assert.equal(first.status, 201);
  const replay = await createOrder(session.accessToken, replayPayload);
  assert.equal(replay.status, 200);
  assert.equal(replay.body.orderId, first.body.orderId);
  assert.equal(replay.body.replayed, true);

  const tamperProduct = productBySlug.get("bola-salju");
  const tamper = await createOrder(session.accessToken, {
    action: "erp-create-reseller-sales-order", branch_id: branchId,
    fulfillment_date: fulfillmentDate,
    items: [{ product_id: tamperProduct.id, quantity: 3, unit_price_idr: 1, line_total_idr: 1, price: 1 }],
    idempotency_key: "qa-cookies-tamper-" + runKey,
    customer_reference: "QA-COOKIES-TAMPER-" + runKey,
  });
  assert.equal(tamper.status, 201, "Server-side resolver must ignore browser-supplied price fields.");
  const tamperItems = await rest("reseller_sales_order_items?" + query({
    select: "id,quantity,unit_price_idr,line_total_idr", order_id: "eq." + tamper.body.orderId,
  }));
  assert.equal(tamperItems.length, 1);
  assert.equal(Number(tamperItems[0].quantity), 3);
  assert.equal(Number(tamperItems[0].unit_price_idr), 85000);
  assert.equal(Number(tamperItems[0].line_total_idr), 255000);

  const cutoffDate = jakartaDatePlus(2);
  const cutoffKey = "qa-cookies-cutoff-" + runKey;
  const cutoff = await createOrder(session.accessToken, {
    action: "erp-create-reseller-sales-order", branch_id: branchId,
    fulfillment_date: cutoffDate,
    items: [{ product_id: tamperProduct.id, quantity: 1 }],
    idempotency_key: cutoffKey,
    customer_reference: "QA-COOKIES-CUTOFF-" + runKey,
  });
  assert.equal(cutoff.status, 409, "New reseller order at/after the H-2 midnight cutoff must be rejected.");
  assert.match(String(cutoff.body.error || ""), /Cutoff pemesanan H-2/i);
  const cutoffIdem = await rest("reseller_order_idempotency?" + query({
    select: "idempotency_key", idempotency_key: "eq." + cutoffKey,
  }));
  assert.equal(cutoffIdem.length, 0, "Rejected H-2 order must not leave an idempotency record.");

  const persistentOrderIds = [...orderPayloads.map((row) => row.orderId), first.body.orderId, tamper.body.orderId];
  const persistedOrders = await rest("reseller_sales_orders?" + query({
    select: "id", id: "in.(" + persistentOrderIds.join(",") + ")",
  }));
  const persistedItems = await rest("reseller_sales_order_items?" + query({
    select: "id", order_id: "in.(" + persistentOrderIds.join(",") + ")",
  }));
  assert.equal(persistedOrders.length, 15, "Exactly 15 successful QA orders should persist.");
  assert.equal(persistedItems.length, 57, "Exactly 57 QA order lines should persist across the 15 orders.");

  const history = await edge(session.accessToken, {
    action: "erp-list-reseller-sales-orders", branch_id: branchId, limit: 100,
  });
  assert.equal(history.status, 200);
  const historyRows = history.body.orders || [];
  for (const item of orderPayloads) {
    assert.ok(historyRows.some((row) => row.id === item.orderId),
      "Authenticated reseller history must contain order " + item.orderId);
  }

  const result = {
    status: "PASS",
    project_ref: "higoadrzxnhzbbwhdbmh",
    authenticated_reseller_user: "…"+resellerUserId.slice(-4),
    reseller_tenant_id: tenantId,
    reseller_branch_id: branchId,
    timezone: "Asia/Jakarta",
    effective_from: effectiveFrom,
    product_count: 4,
    price_policy_count: 32,
    reseller_tier_count: 28,
    quantity_boundary_order_count: orderPayloads.length,
    quantity_boundary_line_count: evidence.length,
    persistent_qa_orders: orderPayloads.length + 2,
    orders: evidence,
    idempotent_replay_products: productSpecs.map((p) => p.slug),
    browser_price_tampering: "PASS — server-side approved tier retained",
    h2_cutoff: "PASS — new order at D-2 00:00 local rejected with no idempotency row",
    authenticated_history_read: "PASS",
    approval_boundary: "ORDER APPROVAL IS NOT IMPLEMENTED IN THE CURRENT RPC/API; no approval is claimed by this test",
    payment_inventory_production_fulfillment_finance: "OUT OF SCOPE FOR ORDER-ONLY ACCEPTANCE",
    completed_at: new Date().toISOString(),
  };
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/reseller-cookies-order-acceptance.json", JSON.stringify(result, null, 2) + "\n");
  process.stdout.write(JSON.stringify(result, null, 2) + "\n");
} finally {
  if (session?.accessToken) {
    await revokeLocalSession({ baseUrl: base, publicKey, accessToken: session.accessToken }).catch(() => false);
  }
}
