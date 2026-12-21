#!/usr/bin/env node
/**
 * Authenticated reseller-order price resolver boundary acceptance.
 * Creates disposable Staging reseller orders so the database RPC, not browser input,
 * selects the active unit price and persists the immutable item price snapshot.
 */
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { tokenForExistingUser, revokeLocalSession } from "../../tests/runtime/staging-passwordless-auth.mjs";
import { serviceRoleHeaders } from "../../tests/runtime/supabase-api-key.mjs";

const base = (process.env.STAGING_SUPABASE_URL || "").replace(/\/+$/, "");
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const resellerUserId = process.env.STAGING_RESELLER_USER_ID || "";
const expectedBase = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const resellerTenantId = "aa712d6a-ffc5-44c5-a15b-11054b83b26c";
const resellerBranchId = "a4f985a5-21bd-4ec6-b3e0-627fc2c32a9a";
const productSlug = "sagoon-taro-keju";
const runKey = String(process.env.GITHUB_RUN_ID || Date.now()) + "-" +
  String(process.env.GITHUB_RUN_ATTEMPT || "1") + "-" + randomBytes(4).toString("hex");
const quantities = [1,2,3,9,10,24,25,49,50,99,100,499,500];
const expectedUnitPrice = new Map([
  [1,120000],[2,120000],[3,105000],[9,105000],[10,100000],[24,100000],
  [25,95000],[49,95000],[50,90000],[99,90000],[100,85000],[499,85000],[500,80000],
]);
const invalidQuantities = [0,-1,1.5];
assert.equal(quantities.length, 13);

function validateEnvironment() {
  assert.equal(base, expectedBase, "Refusing to operate outside the approved Staging project.");
  assert.ok(publicKey && !publicKey.startsWith("sb_secret_"), "A public Supabase key is required.");
  assert.ok(serviceRoleKey, "Staging service-role key is required.");
  assert.equal(process.env.CONFIRM_STAGING_MUTATIONS, "true",
    "Set confirm_staging_mutations=true before creating disposable reseller orders.");
  assert.match(resellerUserId,
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    "STAGING_RESELLER_USER_ID must identify the approved existing reseller fixture.");
}
const adminHeaders = () => ({ ...serviceRoleHeaders(serviceRoleKey), accept: "application/json" });
async function rest(path) {
  const response = await fetch(base + "/rest/v1/" + path, {
    headers: adminHeaders(), signal: AbortSignal.timeout(20000),
  });
  const body = await response.json().catch(() => null);
  assert.equal(response.ok, true, `Read-only verification failed HTTP ${response.status} for ${path.split("?")[0]}.`);
  assert.ok(Array.isArray(body), "Read-only verification returned an invalid result.");
  return body;
}
async function edge(accessToken, payload) {
  if (payload.action === "erp-create-reseller-sales-order" && lastOrderRequestAt) {
    const waitMs = Math.max(0, 5100 - (Date.now() - lastOrderRequestAt));
    if (waitMs) await new Promise((resolve) => setTimeout(resolve, waitMs));
  }
  const response = await fetch(base + "/functions/v1/dlice-orders", {
    method: "POST",
    headers: { apikey: publicKey, authorization: "Bearer " + accessToken, "content-type": "application/json" },
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(30000),
    redirect: "manual",
  });
  const body = await response.json().catch(() => ({}));
  if (payload.action === "erp-create-reseller-sales-order") lastOrderRequestAt = Date.now();
  return { status: response.status, body };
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

let session;
let lastOrderRequestAt = 0;
const orderEvidence = [];
try {
  validateEnvironment();
  session = await tokenForExistingUser({
    baseUrl: base, publicKey, serviceRoleKey, userId: resellerUserId,
  });
  const auth = await fetch(base + "/auth/v1/user", {
    headers: { apikey: publicKey, authorization: "Bearer " + session.accessToken },
    signal: AbortSignal.timeout(20000),
  });
  const authUser = await auth.json().catch(() => ({}));
  assert.equal(auth.ok, true, "Supabase Auth did not validate the reseller session.");
  assert.equal(authUser.id, resellerUserId, "Authenticated reseller identity mismatch.");

  const memberships = await rest("tenant_memberships?select=tenant_id,role,status&user_id=eq." +
    encodeURIComponent(resellerUserId) + "&tenant_id=eq." + encodeURIComponent(resellerTenantId) + "&status=eq.active");
  assert.equal(memberships.length, 1, "Reseller must have exactly one active tenant membership.");
  assert.equal(memberships[0].tenant_id, resellerTenantId);
  const productRows = await rest("products?select=id,slug,name,is_active&slug=eq." + productSlug);
  assert.equal(productRows.length, 1, "Imported product is not present exactly once.");
  assert.equal(productRows[0].is_active, true);
  const productId = productRows[0].id;

  const catalog = await edge(session.accessToken, {
    action: "erp-list-reseller-order-catalog",
    branch_id: resellerBranchId,
  });
  assert.equal(catalog.status, 200, "Authenticated reseller catalog request failed.");
  assert.equal(catalog.body.reseller_tenant_id, resellerTenantId);
  assert.equal(catalog.body.branch_id, resellerBranchId);
  assert.ok(catalog.body.seller_tenant_id, "Seller tenant was not returned.");
  const item = (catalog.body.catalog || []).find((entry) => entry.product_id === productId);
  assert.ok(item, "Imported Sagoon Taro Keju is not available in the reseller catalog.");
  const tiers = [...(item.tiers || [])].sort((a,b) => Number(a.min_quantity)-Number(b.min_quantity));
  assert.equal(tiers.length, 7, "Sagoon Taro Keju must expose all seven approved tiers.");
  for (let i=0;i<tiers.length;i++) {
    const expectedMin = [1,3,10,25,50,100,500][i];
    const expectedPrice = [120000,105000,100000,95000,90000,85000,80000][i];
    assert.equal(Number(tiers[i].min_quantity), expectedMin);
    assert.equal(Number(tiers[i].unit_price_idr), expectedPrice);
    assert.equal(tiers[i].max_quantity === null ? null : Number(tiers[i].max_quantity),
      i===6 ? null : [2,9,24,49,99,499][i]);
  }

  const fulfillmentDate = jakartaDatePlus(10);
  for (const quantity of quantities) {
    const payload = {
      action: "erp-create-reseller-sales-order",
      branch_id: resellerBranchId,
      fulfillment_date: fulfillmentDate,
      items: [{ product_id: productId, quantity }],
      idempotency_key: "qa-price-boundary-" + runKey + "-" + quantity,
      customer_reference: "QA-PRICE-BOUNDARY-" + runKey + "-" + quantity,
    };
    const created = await edge(session.accessToken, payload);
    assert.ok(created.status === 201 || created.status === 200,
      `Quantity ${quantity} order failed HTTP ${created.status}: ${String(created.body.error || "")}`);
    assert.ok(created.body.orderId, `Quantity ${quantity} returned no order ID.`);
    assert.equal(created.body.replayed, false);

    const replay = await edge(session.accessToken, payload);
    assert.equal(replay.status, 200, `Quantity ${quantity} idempotent replay failed.`);
    assert.equal(replay.body.orderId, created.body.orderId);
    assert.equal(replay.body.replayed, true);

    const orderId = encodeURIComponent(created.body.orderId);
    const [orders, items, snapshots] = await Promise.all([
      rest("reseller_sales_orders?select=id,seller_tenant_id,reseller_tenant_id,reseller_branch_id,submitted_by,order_status,payment_status,fulfillment_status,subtotal_idr,total_idr&id=eq." + orderId),
      rest("reseller_sales_order_items?select=id,order_id,product_id,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderId),
      rest("reseller_order_price_snapshots?select=id,order_id,order_item_id,seller_tenant_id,policy_id,policy_version,quantity,unit_price_idr,line_total_idr&order_id=eq." + orderId),
    ]);
    assert.equal(orders.length, 1);
    assert.equal(items.length, 1);
    assert.equal(snapshots.length, 1);
    const order = orders[0], line = items[0], snapshot = snapshots[0];
    const expectedPrice = expectedUnitPrice.get(quantity);
    assert.equal(order.seller_tenant_id, catalog.body.seller_tenant_id);
    assert.equal(order.reseller_tenant_id, resellerTenantId);
    assert.equal(order.reseller_branch_id, resellerBranchId);
    assert.equal(order.submitted_by, resellerUserId);
    assert.equal(order.order_status, "submitted");
    assert.equal(order.payment_status, "unpaid");
    assert.equal(order.fulfillment_status, "unassigned");
    assert.equal(line.product_id, productId);
    assert.equal(Number(line.quantity), quantity);
    assert.equal(Number(line.unit_price_idr), expectedPrice);
    assert.equal(Number(line.line_total_idr), quantity * expectedPrice);
    assert.equal(Number(order.total_idr), quantity * expectedPrice);
    assert.equal(snapshot.order_item_id, line.id);
    assert.equal(snapshot.policy_id, tiers.find((tier) => Number(tier.min_quantity) ===
      Math.max(...[1,3,10,25,50,100,500].filter((minimum) => minimum <= quantity)))?.policy_id);
    assert.equal(Number(snapshot.quantity), quantity);
    assert.equal(Number(snapshot.unit_price_idr), expectedPrice);
    assert.equal(Number(snapshot.line_total_idr), quantity * expectedPrice);
    orderEvidence.push({ quantity, unit_price_idr: expectedPrice, line_total_idr: quantity * expectedPrice,
      order_id: created.body.orderId, immutable_snapshot_verified: true, idempotent_replay_verified: true });
  }

  for (const quantity of invalidQuantities) {
    const payload = {
      action: "erp-create-reseller-sales-order",
      branch_id: resellerBranchId,
      fulfillment_date: fulfillmentDate,
      items: [{ product_id: productId, quantity }],
      idempotency_key: "qa-price-invalid-" + runKey + "-" + String(quantity),
      customer_reference: "QA-PRICE-INVALID-" + runKey + "-" + String(quantity),
    };
    const result = await edge(session.accessToken, payload);
    assert.equal(result.status, 409, `Invalid quantity ${quantity} must be rejected; received HTTP ${result.status}.`);
    assert.match(String(result.body.error || ""), /gagal dibuat|Quantity|item/i);
  }

  const tamperPayload = {
    action: "erp-create-reseller-sales-order",
    branch_id: resellerBranchId,
    fulfillment_date: fulfillmentDate,
    items: [{ product_id: productId, quantity: 3, unit_price_idr: 1, line_total_idr: 1, price: 1 }],
    idempotency_key: "qa-price-tamper-" + runKey,
    customer_reference: "QA-PRICE-TAMPER-" + runKey,
  };
  const tampered = await edge(session.accessToken, tamperPayload);
  assert.ok(tampered.status === 201 || tampered.status === 200,
    "Tampered browser price payload should be resolved server-side, not trusted.");
  const tamperedOrderId = encodeURIComponent(tampered.body.orderId);
  const [tamperedItems, tamperedSnapshots] = await Promise.all([
    rest("reseller_sales_order_items?select=id,quantity,unit_price_idr,line_total_idr&order_id=eq." + tamperedOrderId),
    rest("reseller_order_price_snapshots?select=order_item_id,quantity,unit_price_idr,line_total_idr&order_id=eq." + tamperedOrderId),
  ]);
  assert.equal(tamperedItems.length, 1);
  assert.equal(tamperedSnapshots.length, 1);
  assert.equal(Number(tamperedItems[0].unit_price_idr), 105000);
  assert.equal(Number(tamperedItems[0].line_total_idr), 315000);
  assert.equal(Number(tamperedSnapshots[0].unit_price_idr), 105000);
  assert.equal(Number(tamperedSnapshots[0].line_total_idr), 315000);

  const evidence = {
    status: "PASS",
    project_ref: "higoadrzxnhzbbwhdbmh",
    reseller_authenticated: true,
    product_slug: productSlug,
    valid_quantity_count: orderEvidence.length,
    valid_quantities: orderEvidence,
    invalid_quantities_rejected: invalidQuantities,
    browser_price_tampering: "PASS — server-side price and immutable snapshot retained approved tier",
    immutable_price_snapshot: "PASS",
    idempotency_replay: "PASS",
    finance_boundary: "order pricing acceptance only; Finance settlement E6 remains a separate workflow",
    completed_at: new Date().toISOString(),
  };
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/reseller-price-boundary-acceptance.json", JSON.stringify(evidence, null, 2) + "\n");
  console.log(JSON.stringify(evidence));
} catch (error) {
  console.error("Reseller price-boundary acceptance failed:", String(error?.message || error));
  process.exitCode = 1;
} finally {
  if (session?.accessToken) {
    await revokeLocalSession({ baseUrl: base, publicKey, accessToken: session.accessToken }).catch(() => false);
  }
}
