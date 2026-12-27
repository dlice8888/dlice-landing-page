const fail = (code, message) => { throw Object.assign(new Error(message), { code }); };
const required = (value, name) => {
  if (typeof value !== "string" || !value.trim()) fail("MIDTRANS_INPUT_REQUIRED", name);
  return value.trim();
};
const safeInteger = (value, name) => {
  if (!Number.isSafeInteger(value) || value <= 0) fail("MIDTRANS_AMOUNT_INVALID", name);
  return value;
};
const hex = (bytes) => [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
const constantTimeEqual = (left, right) => {
  if (typeof left !== "string" || typeof right !== "string" || left.length !== right.length) return false;
  let mismatch = 0;
  for (let i = 0; i < left.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
};

export const MIDTRANS_SANDBOX = Object.freeze({
  snap: "https://app.sandbox.midtrans.com/snap/v1/transactions",
  core: "https://api.sandbox.midtrans.com",
});

/**
 * Midtrans legacy HTTP notification signature:
 * SHA512(order_id + status_code + gross_amount + SignatureSecretKey).
 * Use Signature Secret Key (not Server Key) for keys rotated after 2026-10-28.
 */
export async function verifyMidtransNotificationSignature(notification, signatureSecretKeys) {
  const keys = (Array.isArray(signatureSecretKeys) ? signatureSecretKeys : [signatureSecretKeys])
    .filter((key) => typeof key === "string" && key.length >= 16);
  const orderId = notification?.order_id;
  const statusCode = notification?.status_code;
  const grossAmount = notification?.gross_amount;
  const supplied = notification?.signature_key;
  if (!keys.length || typeof orderId !== "string" || typeof statusCode !== "string" ||
      typeof grossAmount !== "string" || typeof supplied !== "string" || !/^[0-9a-f]{128}$/i.test(supplied)) {
    return { valid: false, reason: "malformed_signature_fields" };
  }
  const input = new TextEncoder().encode(orderId + statusCode + grossAmount);
  let valid = false;
  for (const secret of keys) {
    const data = new Uint8Array(input.length + new TextEncoder().encode(secret).length);
    data.set(input);
    data.set(new TextEncoder().encode(secret), input.length);
    const digest = await crypto.subtle.digest("SHA-512", data);
    valid = constantTimeEqual(hex(digest), supplied.toLowerCase()) || valid;
  }
  return { valid, reason: valid ? null : "signature_mismatch" };
}

export function normalizeMidtransNotification(notification, expected = {}) {
  if (!notification || typeof notification !== "object" || Array.isArray(notification)) {
    fail("MIDTRANS_NOTIFICATION_INVALID", "Notification must be a JSON object");
  }
  const orderId = required(notification.order_id, "order_id");
  const transactionId = required(notification.transaction_id, "transaction_id");
  const gross = required(notification.gross_amount, "gross_amount");
  if (!/^\d+(?:\.\d{1,2})?$/.test(gross)) fail("MIDTRANS_AMOUNT_INVALID", "gross_amount format is invalid");
  const amount = Number(gross);
  if (!Number.isSafeInteger(amount) || amount <= 0) fail("MIDTRANS_AMOUNT_INVALID", "IDR amount must be an integer");
  if (notification.currency && notification.currency !== "IDR") fail("MIDTRANS_CURRENCY_INVALID", "Only IDR is supported");
  if (expected.orderId && orderId !== expected.orderId) fail("MIDTRANS_ORDER_MISMATCH", "Notification order_id does not match payment intent");
  if (expected.amountIdr != null && amount !== expected.amountIdr) fail("MIDTRANS_AMOUNT_MISMATCH", "Notification amount does not match server-priced intent");
  const status = required(notification.transaction_status, "transaction_status").toLowerCase();
  const statusCode = required(notification.status_code, "status_code");
  const fraudStatus = notification.fraud_status == null ? null : String(notification.fraud_status).toLowerCase();
  const success = statusCode === "200" && ["settlement", "capture"].includes(status) &&
    (fraudStatus === null || fraudStatus === "accept");
  return Object.freeze({
    provider: "midtrans",
    eventId: transactionId + ":" + status,
    orderId,
    transactionId,
    amountIdr: amount,
    currency: notification.currency ?? "IDR",
    paymentType: notification.payment_type ?? null,
    transactionStatus: status,
    statusCode,
    fraudStatus,
    successful: success,
    terminal: ["settlement", "capture", "deny", "cancel", "expire", "refund", "failure"].includes(status),
  });
}

/** Creates a Snap transaction against sandbox only. Server Key never leaves this server-side adapter. */
export async function createMidtransSnapTransaction(input, config) {
  const serverKey = required(config?.serverKey, "serverKey");
  const orderId = required(input?.orderId, "orderId");
  const amountIdr = safeInteger(input?.amountIdr, "amountIdr");
  const fetchImpl = config?.fetchImpl ?? fetch;
  const items = Array.isArray(input.items) ? input.items : [];
  const itemTotal = items.reduce((sum, item) => sum + safeInteger(item.price, "item.price") * safeInteger(item.quantity, "item.quantity"), 0);
  if (items.length && itemTotal !== amountIdr) fail("MIDTRANS_ITEM_TOTAL_MISMATCH", "Item details must equal server-priced gross amount");
  const payload = {
    transaction_details: { order_id: orderId, gross_amount: amountIdr },
    ...(items.length ? { item_details: items.map((item) => ({
      id: required(item.id, "item.id"), price: item.price, quantity: item.quantity,
      name: required(item.name, "item.name").slice(0, 50),
    })) } : {}),
    ...(input.customerDetails ? { customer_details: input.customerDetails } : {}),
    ...(input.enabledPayments?.length ? { enabled_payments: input.enabledPayments } : {}),
  };
  const response = await fetchImpl(MIDTRANS_SANDBOX.snap, {
    method: "POST",
    headers: {
      Authorization: "Basic " + btoa(serverKey + ":"),
      "Content-Type": "application/json",
      Accept: "application/json",
      ...(input.idempotencyKey ? { "Idempotency-Key": required(input.idempotencyKey, "idempotencyKey").slice(0, 46) } : {}),
    },
    body: JSON.stringify(payload),
  });
  const responseText = await response.text().catch(() => "");
  let data = {};
  try { data = JSON.parse(responseText); } catch { data = {}; }
  const providerResponseHash = hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(responseText)));
  if (!response.ok) fail("MIDTRANS_SNAP_CREATE_FAILED", "Midtrans sandbox rejected the Snap transaction (" + response.status + ")");
  if (typeof data.token !== "string" || typeof data.redirect_url !== "string" ||
      !data.redirect_url.startsWith("https://app.sandbox.midtrans.com/snap/v2/vtweb/")) {
    fail("MIDTRANS_SNAP_RESPONSE_INVALID", "Midtrans Snap response did not contain a valid sandbox token and redirect URL");
  }
  return Object.freeze({ orderId, amountIdr, token: data.token, redirectUrl: data.redirect_url,
    providerResponseHash, provider: "midtrans", environment: "sandbox" });
}

export async function getMidtransTransactionStatus(orderIdInput, config) {
  const orderId = required(orderIdInput, "orderId");
  const serverKey = required(config?.serverKey, "serverKey");
  const fetchImpl = config?.fetchImpl ?? fetch;
  const response = await fetchImpl(MIDTRANS_SANDBOX.core + "/v2/" + encodeURIComponent(orderId) + "/status", {
    method: "GET",
    headers: { Authorization: "Basic " + btoa(serverKey + ":"), Accept: "application/json" },
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) fail("MIDTRANS_STATUS_LOOKUP_FAILED", "Midtrans sandbox status lookup failed (" + response.status + ")");
  if (data.order_id !== orderId) fail("MIDTRANS_STATUS_ORDER_MISMATCH", "Status response order_id does not match requested order");
  return data;
}
