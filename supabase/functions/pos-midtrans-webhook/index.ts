import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";
import { applyMidtransNotification } from "../_shared/midtrans-pos-webhook.mjs";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
const SERVICE_KEY = secretKeysRaw ? JSON.parse(secretKeysRaw)["default"] : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const signatureKeysRaw = Deno.env.get("MIDTRANS_SIGNATURE_SECRET_KEYS") ?? Deno.env.get("MIDTRANS_SIGNATURE_SECRET_KEY") ?? "";
const signatureKeys = (() => {
  try {
    const parsed = JSON.parse(signatureKeysRaw);
    if (Array.isArray(parsed)) return parsed.filter((value) => typeof value === "string" && value.length >= 16);
  } catch { /* comma-separated rotation list below */ }
  return signatureKeysRaw.split(",").map((value) => value.trim()).filter((value) => value.length >= 16);
})();
const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });
const response = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") return response({ error: "METHOD_NOT_ALLOWED" }, 405);
  if (req.headers.get("Origin")) return response({ error: "ORIGIN_NOT_ALLOWED" }, 403);
  if (!SUPABASE_URL || !SERVICE_KEY) return response({ error: "SUPABASE_SERVICE_CONFIGURATION_MISSING" }, 503);
  if (!signatureKeys.length) return response({ error: "MIDTRANS_SIGNATURE_SECRET_NOT_CONFIGURED" }, 503);
  const contentLength = Number(req.headers.get("content-length") ?? "0");
  if (contentLength > 1_000_000) return response({ error: "MIDTRANS_WEBHOOK_BODY_INVALID" }, 413);
  let rawBody = "";
  try { rawBody = await req.text(); } catch { return response({ error: "MIDTRANS_WEBHOOK_BODY_INVALID" }, 400); }
  try {
    const result = await applyMidtransNotification(rawBody, signatureKeys, {
      findPaymentIntent: async (providerOrderId: string) => {
        const { data, error } = await admin.from("pos_payment_intents")
          .select("id,tenant_id,branch_id,sale_id,provider_id,provider_order_id,amount_idr")
          .eq("provider_id", "midtrans").eq("provider_order_id", providerOrderId).maybeSingle();
        if (error) throw Object.assign(new Error("Payment intent lookup failed"), { code: "POS_PAYMENT_INTENT_LOOKUP_FAILED" });
        if (!data) return null;
        return {
          providerId: data.provider_id, providerOrderId: data.provider_order_id,
          tenantId: data.tenant_id, branchId: data.branch_id, saleId: data.sale_id,
          amountIdr: Number(data.amount_idr),
        };
      },
      applyVerifiedProviderEventAtomically: async (payload: Record<string, unknown>) => {
        const { data, error } = await admin.rpc("pos_apply_provider_event_atomic", {
          p_tenant_id: payload.tenantId, p_branch_id: payload.branchId, p_provider_id: "midtrans",
          p_event_id: payload.eventId, p_timestamp: payload.timestamp, p_signature_verified: true,
          p_payload_hash: payload.payloadHash, p_sale_id: payload.saleId, p_amount_idr: payload.amountIdr,
          p_provider_order_id: payload.providerOrderId, p_provider_transaction_id: payload.providerTransactionId,
          p_transaction_status: payload.transactionStatus, p_status_code: payload.statusCode,
          p_fraud_status: payload.fraudStatus,
        });
        if (error) throw Object.assign(new Error("Atomic provider event persistence failed"), { code: "POS_PAYMENT_EVENT_APPLY_FAILED" });
        return data;
      },
    });
    return response({ ok: true, ...result }, 200);
  } catch (error) {
    const code = typeof (error as any)?.code === "string" ? (error as any).code : "MIDTRANS_WEBHOOK_FAILED";
    const status = code === "MIDTRANS_SIGNATURE_INVALID" ? 401 :
      code === "POS_PAYMENT_INTENT_NOT_FOUND" ? 404 :
      code === "MIDTRANS_WEBHOOK_BODY_INVALID" || code === "MIDTRANS_NOTIFICATION_INVALID" ? 400 :
      code === "MIDTRANS_AMOUNT_MISMATCH" || code === "MIDTRANS_ORDER_MISMATCH" ? 409 : 503;
    return response({ error: code }, status);
  }
});
