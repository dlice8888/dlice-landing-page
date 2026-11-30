import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
const MIDTRANS_SERVER_KEY = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const MIDTRANS_ENV = Deno.env.get("MIDTRANS_ENV") ?? "sandbox";
const EXPECTED_GROSS_AMOUNT = 60000;
const ORDER_IDS = Object.freeze([
  "DLC-2693a73e36bf4248a5107fdc11df8478",
  "DLC-7561d83298944312b481cca27f3b52e5",
  "DLC-9273865698434d9a9d339e68f507e613",
  "DLC-353bc660a92e44fe9914a7bceeabb154",
  "DLC-82306c973ed64af59ed9a0b2aa8e5426",
  "DLC-49e749569eb84bd9857a31dc0acdd347",
  "DLC-2f4d8be74fe74b96978ccd3c472bef93",
  "DLC-ce681511a413458d9b648228f482ca5b",
  "DLC-d4bfc604d681443fa5b80c2e3ec6f3de",
  "DLC-6e3ed2a8d3844d749c7fdee5300da090",
  "DLC-1e0c32201eb94fb6b21842f005d5ee0c",
  "DLC-7afc9ef21f78465bac77f273b7225164",
  "DLC-af8de95b4c7b4846a25f5a3c3c36a124",
  "DLC-b3517caac96f446da61f13ddd75e25bd",
  "DLC-f55ecbb577df463eb59ba3ee9b35755e",
  "DLC-1e1aabd223804dd1b158aba921d3c447",
  "DLC-9ea64345196c44aead3bf8625358e5c9",
  "DLC-d6ac1b7d85e24fc28ed46c4767f95203",
]);

const json = (body: unknown, status = 200, origin = "") => {
  const allowed = (Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
    .split(",").map((value) => value.trim()).filter(Boolean);
  const headers = new Headers({
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    "Vary": "Origin",
  });
  if (origin && allowed.includes(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, apikey, content-type, x-client-info");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
};

const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  if (req.method === "OPTIONS") {
    const allowed = (Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
      .split(",").map((value) => value.trim()).filter(Boolean);
    if (origin && !allowed.includes(origin)) return new Response(null, { status: 403 });
    const headers = new Headers({ "Vary": "Origin", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" });
    if (origin) headers.set("Access-Control-Allow-Origin", origin);
    return new Response(null, { status: 204, headers });
  }
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405, origin);
  if (origin) {
    const allowed = (Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
      .split(",").map((value) => value.trim()).filter(Boolean);
    if (!allowed.includes(origin)) return json({ error: "origin_not_allowed" }, 403);
  }
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !MIDTRANS_SERVER_KEY) {
    return json({ error: "status_lookup_not_configured" }, 503, origin);
  }
  if (MIDTRANS_ENV !== "sandbox") return json({ error: "sandbox_only" }, 503, origin);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1] ?? "";
  if (!token) return json({ error: "authentication_required" }, 401, origin);

  const authClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: userData, error: userError } = await authClient.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "invalid_session" }, 401, origin);
  if (userData.user.app_metadata?.platform_owner !== true) {
    return json({ error: "platform_owner_required" }, 403, origin);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json({ error: "invalid_request" }, 400, origin);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400, origin);
  }
  if (body.confirm !== "READ_ONLY_STATUS_LOOKUP_18_FIXED_ORDERS") {
    return json({ error: "explicit_read_only_confirmation_required" }, 400, origin);
  }

  const checkedAt = new Date().toISOString();
  const rows = [];
  for (const orderId of ORDER_IDS) {
    const row: Record<string, unknown> = {
      order_id: orderId,
      transaction_id: null,
      transaction_status: null,
      fraud_status: null,
      gross_amount: null,
      currency: null,
      settlement_time: null,
      checked_at: new Date().toISOString(),
      http_status: null,
      result_class: null,
    };
    try {
      const response = await fetch(
        "https://api.sandbox.midtrans.com/v2/" + encodeURIComponent(orderId) + "/status",
        {
          method: "GET",
          headers: {
            Authorization: "Basic " + btoa(MIDTRANS_SERVER_KEY + ":"),
            Accept: "application/json",
          },
          signal: AbortSignal.timeout(5000),
        },
      );
      row.http_status = response.status;
      if (response.status === 404) {
        row.result_class = "NOT_FOUND_AT_CHECK_TIME";
      } else if (!response.ok) {
        row.result_class = response.status === 401
          ? "AUTHENTICATION_ERROR"
          : "HTTP_ERROR";
      } else {
        const payload = await response.json();
        const payloadIsObject = !!payload && typeof payload === "object" && !Array.isArray(payload);
        const providerOrderId = payloadIsObject && typeof payload.order_id === "string" ? payload.order_id : null;
        const rawAmount = payloadIsObject ? payload.gross_amount : null;
        const amount = Number(rawAmount);
        const currency = payloadIsObject && typeof payload.currency === "string" ? payload.currency : null;
        const orderIdMatches = providerOrderId === orderId;
        const amountIsValid = Number.isFinite(amount) && amount === EXPECTED_GROSS_AMOUNT;
        const currencyIsValid = currency === null || currency === "IDR";

        // Safe diagnostics only: never return the raw provider body or headers.
        // These fields explain which exact invariant failed without exposing credentials.
        row.diagnostic = {
          payload_shape: payloadIsObject ? "object" : Array.isArray(payload) ? "array" : typeof payload,
          provider_order_id: providerOrderId,
          order_id_matches: orderIdMatches,
          provider_gross_amount: rawAmount === null || ["string", "number"].includes(typeof rawAmount) ? String(rawAmount ?? "") : "non_scalar",
          gross_amount_numeric: Number.isFinite(amount) ? amount : null,
          gross_amount_matches: amountIsValid,
          provider_currency: currency,
          currency_matches: currencyIsValid,
          mismatch_fields: [
            ...(!orderIdMatches ? ["order_id"] : []),
            ...(!amountIsValid ? ["gross_amount"] : []),
            ...(!currencyIsValid ? ["currency"] : []),
          ],
        };
        if (!orderIdMatches || !amountIsValid || !currencyIsValid) {
          row.result_class = "RESPONSE_MISMATCH";
        } else {
          row.transaction_id = typeof payload.transaction_id === "string" ? payload.transaction_id : null;
          row.transaction_status = typeof payload.transaction_status === "string" ? payload.transaction_status : null;
          row.fraud_status = typeof payload.fraud_status === "string" ? payload.fraud_status : null;
          row.gross_amount = String(payload.gross_amount);
          row.currency = currency;
          row.settlement_time = typeof payload.settlement_time === "string" ? payload.settlement_time : null;
          row.result_class = "FOUND";
        }
      }
    } catch {
      row.result_class = "REQUEST_ERROR";
    }
    rows.push(row);
    await wait(250);
  }

  return json({
    ok: true,
    mode: "read_only_get_status",
    checked_at: checkedAt,
    order_count: rows.length,
    rows,
    warning: "404 means not found at check time only; this endpoint does not change D'Lice records or Midtrans transactions.",
  }, 200, origin);
});
