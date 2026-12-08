import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const MIDTRANS_SERVER_KEY = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const MIDTRANS_SIGNATURE_SECRET_KEY = Deno.env.get("MIDTRANS_SIGNATURE_SECRET_KEY") ?? "";
const MIDTRANS_ENV = Deno.env.get("MIDTRANS_ENV") ?? "sandbox";
const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, { auth: { persistSession: false } });
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const hex = (bytes: ArrayBuffer) => [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
const equal = (a: string, b: string) => {
  if (a.length !== b.length) return false;
  let mismatch = 0;
  for (let i = 0; i < a.length; i++) mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return mismatch === 0;
};
const positiveIdr = (value: unknown) => {
  if (typeof value !== "string" || !/^\d+(?:\.\d{1,2})?$/.test(value)) return null;
  const amount = Number(value);
  return Number.isSafeInteger(amount) && amount > 0 ? amount : null;
};
const verifySignature = async (n: Record<string, unknown>) => {
  const orderId = typeof n.order_id === "string" ? n.order_id : "";
  const statusCode = typeof n.status_code === "string" ? n.status_code : "";
  const grossAmount = typeof n.gross_amount === "string" ? n.gross_amount : "";
  const supplied = typeof n.signature_key === "string" ? n.signature_key.toLowerCase() : "";
  if (!orderId || !statusCode || !grossAmount || !/^[0-9a-f]{128}$/.test(supplied) || MIDTRANS_SIGNATURE_SECRET_KEY.length < 16) return false;
  const digest = await crypto.subtle.digest("SHA-512", new TextEncoder().encode(orderId + statusCode + grossAmount + MIDTRANS_SIGNATURE_SECRET_KEY));
  return equal(hex(digest), supplied);
};

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY || !MIDTRANS_SERVER_KEY || !MIDTRANS_SIGNATURE_SECRET_KEY) {
    return json({ error: "payment_webhook_not_configured" }, 503);
  }
  if (MIDTRANS_ENV !== "sandbox") return json({ error: "only_sandbox_is_enabled" }, 503);
  const rawBody = await req.text();
  if (!rawBody || rawBody.length > 1_000_000) return json({ error: "invalid_payload_size" }, 400);
  let notification: Record<string, unknown>;
  try {
    const parsed = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return json({ error: "invalid_payload" }, 400);
    notification = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  const orderId = typeof notification.order_id === "string" ? notification.order_id : "";
  const transactionId = typeof notification.transaction_id === "string" ? notification.transaction_id : "";
  const notificationAmount = positiveIdr(notification.gross_amount);
  if (!orderId || !transactionId || !notificationAmount) return json({ error: "invalid_midtrans_fields" }, 400);
  if (!await verifySignature(notification)) return json({ error: "invalid_signature" }, 401);

  const { data: intent, error: intentError } = await admin.from("pos_payment_intents")
    .select("id,tenant_id,branch_id,sale_id,provider_order_id,amount_idr,status")
    .eq("provider_id", "midtrans").eq("provider_order_id", orderId).maybeSingle();
  if (intentError || !intent) return json({ error: "payment_intent_not_found" }, 404);
  if (intent.status !== "pending" && intent.status !== "paid") return json({ error: "payment_intent_not_pending" }, 409);
  if (Number(intent.amount_idr) !== notificationAmount) return json({ error: "notification_amount_mismatch" }, 409);

  const statusResponse = await fetch("https://api.sandbox.midtrans.com/v2/" + encodeURIComponent(orderId) + "/status", {
    method: "GET",
    headers: { Authorization: "Basic " + btoa(MIDTRANS_SERVER_KEY + ":"), Accept: "application/json" },
  });
  const authoritative = await statusResponse.json().catch(() => ({}));
  if (!statusResponse.ok || authoritative.order_id !== orderId ||
      authoritative.transaction_id !== transactionId ||
      positiveIdr(authoritative.gross_amount) !== Number(intent.amount_idr) ||
      String(authoritative.status_code ?? "") !== String(notification.status_code ?? "") ||
      String(authoritative.transaction_status ?? "") !== String(notification.transaction_status ?? "")) {
    return json({ error: "midtrans_authoritative_status_mismatch" }, 409);
  }
  const statusCode = String(authoritative.status_code ?? "");
  const transactionStatus = String(authoritative.transaction_status ?? "").toLowerCase();
  const fraudStatus = authoritative.fraud_status == null ? null : String(authoritative.fraud_status).toLowerCase();
  const payloadHash = hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(rawBody)));
  const eventId = transactionId + ":" + transactionStatus;
  const { data, error } = await admin.rpc("pos_apply_provider_event_atomic", {
    p_tenant_id: intent.tenant_id,
    p_branch_id: intent.branch_id,
    p_provider_id: "midtrans",
    p_event_id: eventId,
    p_timestamp: new Date().toISOString(),
    p_signature_verified: true,
    p_payload_hash: payloadHash,
    p_sale_id: intent.sale_id,
    p_amount_idr: notificationAmount,
    p_provider_order_id: orderId,
    p_provider_transaction_id: transactionId,
    p_transaction_status: transactionStatus,
    p_status_code: statusCode,
    p_fraud_status: fraudStatus,
  });
  if (error || !data) return json({ error: "provider_event_persistence_failed" }, 500);
  return json({ ok: true, event: data }, 200);
});
