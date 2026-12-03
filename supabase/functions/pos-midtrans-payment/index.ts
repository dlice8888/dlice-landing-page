import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const url = Deno.env.get("SUPABASE_URL") ?? "";
const notificationBaseUrl = url.endsWith("/") ? url.slice(0, -1) : url;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const publicKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const clientKey = Deno.env.get("MIDTRANS_CLIENT_KEY") ?? "";
const environment = Deno.env.get("MIDTRANS_ENV") ?? "sandbox";
const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
const authClient = createClient(url, publicKey, { auth: { persistSession: false } });
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const fail = (message: string, status = 400) => json({ error: message }, status);
const uuid = (value: unknown) => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
const hash = async (value: string) => [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)))].map((v) => v.toString(16).padStart(2, "0")).join("");

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  if (!url || !serviceKey || !publicKey || !serverKey || !clientKey || environment !== "sandbox") {
    return fail("midtrans_sandbox_credentials_not_configured", 503);
  }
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
  const tenantId = body.tenant_id, branchId = body.branch_id, saleId = body.sale_id, idempotencyKey = body.idempotency_key;
  if (!uuid(tenantId) || !uuid(branchId) || !uuid(saleId) ||
      typeof idempotencyKey !== "string" || idempotencyKey.trim().length < 8 || idempotencyKey.length > 120) {
    return fail("payment_intent_input_invalid");
  }

  const { data: intent, error: intentError } = await admin.rpc("pos_create_payment_intent_atomic", {
    p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId, p_sale_id: saleId,
    p_idempotency_key: idempotencyKey, p_payment_method: "midtrans", p_provider_id: "midtrans",
  });
  if (intentError || !intent) return fail(intentError?.message ?? "payment_intent_creation_failed", 409);
  const { data: stored, error: storedError } = await admin.from("pos_payment_intents")
    .select("id,tenant_id,branch_id,sale_id,provider_order_id,amount_idr,status,snap_token,redirect_url")
    .eq("id", intent.intentId).eq("tenant_id", tenantId).eq("branch_id", branchId).maybeSingle();
  if (storedError || !stored || stored.status !== "pending") return fail("pending_payment_intent_not_found", 409);
  if (stored.snap_token && stored.redirect_url) {
    return json({ ok: true, paymentIntent: { intentId: stored.id, providerOrderId: stored.provider_order_id, amountIdr: Number(stored.amount_idr) },
      snap: { token: stored.snap_token, redirect_url: stored.redirect_url }, clientKey, idempotentReplay: true });
  }

  const snapResponse = await fetch("https://app.sandbox.midtrans.com/snap/v1/transactions", {
    method: "POST",
    headers: {
      Authorization: "Basic " + btoa(serverKey + ":"),
      "Content-Type": "application/json",
      Accept: "application/json",
      "X-Append-Notification": `${notificationBaseUrl}/functions/v1/midtrans-pos-webhook`,
    },
    body: JSON.stringify({ transaction_details: { order_id: stored.provider_order_id, gross_amount: Number(stored.amount_idr) } }),
  });
  const snap = await snapResponse.json().catch(() => ({}));
  let snapRedirectValid = false;
  try {
    const redirect = new URL(typeof snap.redirect_url === "string" ? snap.redirect_url : "");
    snapRedirectValid = redirect.protocol === "https:" &&
      redirect.hostname === "app.sandbox.midtrans.com" &&
      redirect.pathname.startsWith("/snap/v4/redirection");
  } catch { /* reject malformed provider redirect */ }
  if (!snapResponse.ok || typeof snap.token !== "string" || snap.token.length < 8 || !snapRedirectValid) {
    let redirectHost: string | null = null;
    let redirectPathPrefix: string | null = null;
    try {
      const redirect = new URL(typeof snap.redirect_url === "string" ? snap.redirect_url : "");
      redirectHost = redirect.host;
      redirectPathPrefix = redirect.pathname.split("/").slice(0, 4).join("/");
    } catch { /* invalid or absent redirect URL */ }
    const providerDiagnostics = {
      http_status: snapResponse.status,
      response_keys: Object.keys(snap).sort(),
      token_type: typeof snap.token,
      token_length: typeof snap.token === "string" ? snap.token.length : null,
      redirect_url_type: typeof snap.redirect_url,
      redirect_host: redirectHost,
      redirect_path_prefix: redirectPathPrefix,
      status_code: typeof snap.status_code === "string" ? snap.status_code : null,
      error_code: typeof snap.error_code === "string" ? snap.error_code : null,
      error_messages: Array.isArray(snap.error_messages)
        ? snap.error_messages.filter((v: unknown) => typeof v === "string").slice(0, 3).map((v: string) => v.slice(0, 180))
        : [],
    };
    console.error("MIDTRANS_SNAP_REJECTED", JSON.stringify(providerDiagnostics));
    return json({ error: "midtrans_snap_creation_failed", provider_status: snapResponse.status,
      provider_error_code: providerDiagnostics.error_code }, 502);
  }
  const { data: attached, error: attachError } = await admin.rpc("pos_attach_midtrans_snap_atomic", {
    p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId, p_sale_id: saleId,
    p_intent_id: stored.id, p_snap_token: snap.token, p_redirect_url: snap.redirect_url,
    p_provider_response_hash: await hash(JSON.stringify(snap)),
  });
  if (attachError || !attached) return fail("midtrans_snap_persistence_failed", 500);
  return json({ ok: true, paymentIntent: { intentId: stored.id, providerOrderId: stored.provider_order_id, amountIdr: Number(stored.amount_idr) },
    snap: { token: attached.snapToken, redirect_url: attached.redirectUrl }, clientKey, idempotentReplay: attached.idempotentReplay === true });
});
