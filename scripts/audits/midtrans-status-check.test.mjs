import test from "node:test";
import assert from "node:assert/strict";
import { lookupOrderStatus, runStatusCheck, ORDER_IDS } from "./midtrans-status-check.mjs";

const orderId = ORDER_IDS[0];
const secret = "test-server-key-do-not-print";

test("returns only the allowlisted transaction fields for a matching status response", async () => {
  let requestedUrl = "";
  let requestedAuthorization = "";
  const result = await lookupOrderStatus(orderId, secret, async (url, options) => {
    requestedUrl = url;
    requestedAuthorization = options.headers.Authorization;
    return new Response(JSON.stringify({
      order_id: orderId,
      transaction_id: "provider-transaction-123",
      transaction_status: "pending",
      fraud_status: "accept",
      gross_amount: "60000.00",
      currency: "IDR",
      settlement_time: null,
      signature_key: "must-not-be-returned",
    }), { status: 200, headers: { "Content-Type": "application/json" } });
  });

  assert.equal(requestedUrl, `https://api.sandbox.midtrans.com/v2/${orderId}/status`);
  assert.match(requestedAuthorization, /^Basic /);
  assert.equal(result.result_class, "FOUND");
  assert.equal(result.transaction_id, "provider-transaction-123");
  assert.equal(result.gross_amount, "60000.00");
  assert.equal(result.currency, "IDR");
  assert.equal("signature_key" in result, false);
  assert.equal(JSON.stringify(result).includes(secret), false);
});

test("accepts a matching Midtrans status response when currency is omitted", async () => {
  const result = await lookupOrderStatus(orderId, secret, async () =>
    new Response(JSON.stringify({
      order_id: orderId,
      transaction_id: "provider-transaction-no-currency",
      transaction_status: "pending",
      fraud_status: "accept",
      gross_amount: "60000.00",
    }), { status: 200 }));
  assert.equal(result.result_class, "FOUND");
  assert.equal(result.transaction_id, "provider-transaction-no-currency");
  assert.equal(result.gross_amount, "60000.00");
  assert.equal(result.currency, "");
});

test("classifies 404 as not found at check time without inventing a terminal state", async () => {
  const result = await lookupOrderStatus(orderId, secret, async () =>
    new Response(JSON.stringify({ status_code: "404" }), { status: 404 }));
  assert.equal(result.result_class, "NOT_FOUND_AT_CHECK_TIME");
  assert.equal(result.transaction_status, "");
  assert.equal(result.fraud_status, "");
});

test("rejects a response with a different order id or amount", async () => {
  const result = await lookupOrderStatus(orderId, secret, async () =>
    new Response(JSON.stringify({
      order_id: "another-order",
      transaction_id: "unexpected",
      transaction_status: "settlement",
      gross_amount: "1.00",
      currency: "IDR",
    }), { status: 200 }));
  assert.equal(result.result_class, "RESPONSE_MISMATCH");
  assert.equal(result.transaction_id, "");
});

test("does not expose raw provider errors or request secrets in CSV output", async () => {
  let output = "";
  await runStatusCheck({
    serverKey: secret,
    orderIds: [orderId],
    fetchImpl: async () => new Response("provider body containing private details", { status: 401 }),
    write: (chunk) => { output += chunk; },
    pause: async () => {},
  });
  assert.match(output, /order_id,transaction_id,transaction_status,fraud_status,gross_amount,currency,settlement_time,checked_at,http_status,result_class/);
  assert.match(output, /AUTHENTICATION_ERROR/);
  assert.equal(output.includes(secret), false);
  assert.equal(output.includes("private details"), false);
});

test("classifies network errors without exposing exception details", async () => {
  const result = await lookupOrderStatus(orderId, secret, async () => {
    throw new Error(`network failed with ${secret}`);
  });
  assert.equal(result.result_class, "REQUEST_ERROR");
  assert.equal(JSON.stringify(result).includes(secret), false);
});
