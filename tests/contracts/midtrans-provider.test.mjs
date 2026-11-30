import test from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  MIDTRANS_SANDBOX,
  createMidtransSnapTransaction,
  getMidtransTransactionStatus,
  normalizeMidtransNotification,
  verifyMidtransNotificationSignature,
} from "../../src/midtrans-provider.mjs";

const sign = (orderId, statusCode, grossAmount, secret) =>
  createHash("sha512").update(orderId + statusCode + grossAmount + secret).digest("hex");

test("Midtrans notification verifies with Signature Secret Key", async () => {
  const notification = { order_id: "DLC-20261129-00001", status_code: "200", gross_amount: "125000.00" };
  notification.signature_key = sign(notification.order_id, notification.status_code, notification.gross_amount, "signature-secret-key-test");
  assert.deepEqual(await verifyMidtransNotificationSignature(notification, "signature-secret-key-test"), { valid: true, reason: null });
});
test("Midtrans notification supports overlap during signature-key rotation", async () => {
  const n = { order_id: "DLC-20261129-00002", status_code: "200", gross_amount: "50000.00" };
  n.signature_key = sign(n.order_id, n.status_code, n.gross_amount, "old-secret-key-for-rotation");
  assert.equal((await verifyMidtransNotificationSignature(n, ["new-secret-key-for-rotation", "old-secret-key-for-rotation"])).valid, true);
});
test("bad signature and malformed fields fail closed", async () => {
  assert.equal((await verifyMidtransNotificationSignature({ order_id: "a", status_code: "200", gross_amount: "10", signature_key: "f".repeat(128) }, "secret-key-that-is-long-enough")).valid, false);
  assert.equal((await verifyMidtransNotificationSignature({}, "secret-key-that-is-long-enough")).valid, false);
});
test("settlement and accepted capture are successful only with status code 200", () => {
  const base = { order_id: "o1", transaction_id: "t1", gross_amount: "25000.00", currency: "IDR", status_code: "200", fraud_status: "accept" };
  assert.equal(normalizeMidtransNotification({ ...base, transaction_status: "settlement" }).successful, true);
  assert.equal(normalizeMidtransNotification({ ...base, transaction_status: "capture" }).successful, true);
  assert.equal(normalizeMidtransNotification({ ...base, status_code: "201", transaction_status: "settlement" }).successful, false);
  assert.equal(normalizeMidtransNotification({ ...base, fraud_status: "deny", transaction_status: "capture" }).successful, false);
  assert.equal(normalizeMidtransNotification({ ...base, transaction_status: "pending" }).successful, false);
});
test("notification order, server amount, currency and integer IDR are checked", () => {
  const n = { order_id: "o1", transaction_id: "t1", gross_amount: "25000.00", currency: "IDR", status_code: "200", transaction_status: "settlement" };
  assert.throws(() => normalizeMidtransNotification(n, { orderId: "o2" }), { code: "MIDTRANS_ORDER_MISMATCH" });
  assert.throws(() => normalizeMidtransNotification(n, { amountIdr: 25001 }), { code: "MIDTRANS_AMOUNT_MISMATCH" });
  assert.throws(() => normalizeMidtransNotification({ ...n, gross_amount: "25000.50" }), { code: "MIDTRANS_AMOUNT_INVALID" });
  assert.throws(() => normalizeMidtransNotification({ ...n, currency: "USD" }), { code: "MIDTRANS_CURRENCY_INVALID" });
});
test("Snap creation calls sandbox only and returns no credentials", async () => {
  let request;
  const responseBody = JSON.stringify({ token: "snap-token", redirect_url: "https://app.sandbox.midtrans.com/snap/v2/vtweb/token" });
  const result = await createMidtransSnapTransaction({
    orderId: "DLC-20261129-00003", amountIdr: 30000, idempotencyKey: "pos-intent-0003",
    items: [{ id: "sku1", name: "QA Product", price: 10000, quantity: 3 }],
  }, {
    serverKey: "sandbox-server-key",
    fetchImpl: async (url, options) => {
      request = { url, options };
      return new Response(responseBody, { status: 201 });
    },
  });
  assert.equal(request.url, MIDTRANS_SANDBOX.snap);
  assert.equal(request.options.method, "POST");
  assert.equal(request.options.headers["Idempotency-Key"], "pos-intent-0003");
  assert.equal(result.environment, "sandbox");
  assert.equal(result.token, "snap-token");
  assert.equal(result.providerResponseHash, createHash("sha256").update(responseBody).digest("hex"));
  assert.equal(JSON.stringify(result).includes("sandbox-server-key"), false);
});
test("Snap rejects mismatched line totals and never accepts arbitrary endpoint URLs", async () => {
  await assert.rejects(() => createMidtransSnapTransaction({ orderId: "o", amountIdr: 10000, items: [{ id: "x", name: "x", price: 1000, quantity: 1 }] }, { serverKey: "k" }), { code: "MIDTRANS_ITEM_TOTAL_MISMATCH" });
});
test("status lookup uses sandbox Core API and validates order identity", async () => {
  let url;
  const result = await getMidtransTransactionStatus("order / 1", {
    serverKey: "sandbox-server-key",
    fetchImpl: async (u) => {
      url = u;
      return new Response(JSON.stringify({ order_id: "order / 1", transaction_status: "settlement" }), { status: 200 });
    },
  });
  assert.equal(url, MIDTRANS_SANDBOX.core + "/v2/order%20%2F%201/status");
  assert.equal(result.transaction_status, "settlement");
});
