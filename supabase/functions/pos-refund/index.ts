import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const url = Deno.env.get("SUPABASE_URL") ?? "";
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const publicKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
const midtransServerKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const midtransEnv = Deno.env.get("MIDTRANS_ENV") ?? "sandbox";
const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
const authClient = createClient(url, publicKey, { auth: { persistSession: false } });
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const fail = (message: string, status = 400) => json({ error: message }, status);
const uuid = (value: unknown) => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
const required = (value: unknown) => typeof value === "string" && value.trim().length > 0 ? value.trim() : null;

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  if (!url || !serviceKey || !publicKey) return fail("refund_service_not_configured", 503);
  const token = (req.headers.get("Authorization") ?? "").match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return fail("authentication_required", 401);
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  const actorId = authData.user?.id;
  if (authError || !actorId) return fail("invalid_session", 401);
  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return fail("invalid_payload");
    body = parsed as Record<string, unknown>;
  } catch {
    return fail("invalid_json");
  }
  const tenantId = body.tenant_id, branchId = body.branch_id;
  if (!uuid(tenantId) || !uuid(branchId)) return fail("tenant_branch_required");

  if (body.action === "request") {
    if (!uuid(body.sale_id) || !Number.isSafeInteger(body.amount_idr) || Number(body.amount_idr) <= 0 ||
        !required(body.idempotency_key) || !required(body.reason) || !Array.isArray(body.items)) return fail("refund_request_invalid");
    const { data, error } = await admin.rpc("pos_request_refund_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
      p_sale_id: body.sale_id, p_idempotency_key: body.idempotency_key,
      p_amount_idr: body.amount_idr, p_reason: body.reason, p_items: body.items,
    });
    if (error || !data) return fail(error?.message ?? "refund_request_failed", 409);
    return json({ ok: true, refund: data });
  }

  if (body.action === "decide") {
    if (!uuid(body.refund_id) || !["approve", "reject", "approved", "rejected"].includes(String(body.decision)) ||
        !required(body.reason) || !Number.isInteger(body.expected_version)) return fail("refund_decision_invalid");
    const { data, error } = await admin.rpc("pos_decide_refund_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
      p_refund_id: body.refund_id, p_decision: body.decision, p_reason: body.reason,
      p_expected_version: body.expected_version,
    });
    if (error || !data) return fail(error?.message ?? "refund_decision_failed", 409);
    return json({ ok: true, decision: data });
  }

  if (body.action === "process") {
    if (!uuid(body.refund_id) || !required(body.idempotency_key)) return fail("refund_process_invalid");
    const { data: replay } = await admin.from("pos_refund_process_requests").select("response,payload_fingerprint")
      .eq("tenant_id", tenantId).eq("idempotency_key", body.idempotency_key).maybeSingle();
    if (replay?.response) {\n      if (replay.response.refundId !== body.refund_id) return fail("refund_idempotency_key_mismatch", 409);\n      return json({ ok: true, refund: { ...replay.response, idempotentReplay: true } });\n    }

    const { data: refund, error: refundError } = await admin.from("refund_records")
      .select("id,tenant_id,branch_id,pos_sale_id,amount_idr,reason,status,refund_code,requested_by,reviewed_by")
      .eq("id", body.refund_id).eq("tenant_id", tenantId).eq("branch_id", branchId).maybeSingle();
    if (refundError || !refund || refund.status !== "approved" || !refund.pos_sale_id) return fail("refund_not_approved_or_not_pos", 409);
    const { data: sale, error: saleError } = await admin.from("pos_sales")
      .select("id,payment_method,transaction_code,total_idr").eq("id", refund.pos_sale_id).eq("branch_id", branchId).maybeSingle();
    if (saleError || !sale) return fail("refund_sale_not_found", 404);

    let providerReference = required(body.payout_reference);
    if (sale.payment_method === "midtrans") {
      if (!midtransServerKey || midtransEnv !== "sandbox") return fail("midtrans_refund_not_configured_for_sandbox", 503);
      const { data: intent, error: intentError } = await admin.from("pos_payment_intents")
        .select("provider_order_id,status").eq("sale_id", sale.id).eq("tenant_id", tenantId).maybeSingle();
      if (intentError || !intent?.provider_order_id || intent.status !== "paid") return fail("midtrans_paid_intent_not_found", 409);
      const refundKey = "DLC-RF-" + refund.id.replaceAll("-", "");
      const response = await fetch("https://api.sandbox.midtrans.com/v2/" + encodeURIComponent(intent.provider_order_id) + "/refund", {
        method: "POST",
        headers: {
          Authorization: "Basic " + btoa(midtransServerKey + ":"),
          "Content-Type": "application/json",
          Accept: "application/json",
        },
        body: JSON.stringify({ refund_key: refundKey, amount: Number(refund.amount_idr), reason: String(refund.reason).slice(0, 255) }),
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok || String(result.status_code ?? "") !== "200" || !result.refund_key || result.refund_key !== refundKey) {
        return fail("midtrans_refund_provider_rejected", 409);
      }
      providerReference = String(result.refund_key) + ":" + String(result.transaction_id ?? intent.provider_order_id);
    }
    if (!providerReference) return fail("payout_reference_required_for_manual_refund");
    const { data, error } = await admin.rpc("pos_process_refund_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
      p_refund_id: refund.id, p_idempotency_key: body.idempotency_key,
      p_provider_reference: providerReference,
    });
    if (error || !data) return fail(error?.message ?? "refund_process_failed", 409);
    return json({ ok: true, refund: data });
  }
  return fail("unsupported_action", 404);
});
