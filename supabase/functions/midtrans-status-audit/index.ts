import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
const MIDTRANS_SERVER_KEY = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const MIDTRANS_ENV = Deno.env.get("MIDTRANS_ENV") ?? "sandbox";
const EXPECTED_GROSS_AMOUNT = Number(Deno.env.get("MIDTRANS_AUDIT_EXPECTED_GROSS_AMOUNT") ?? "60000");
const MAX_ORDER_IDS = 18;
const ORDER_ID_PATTERN = /^DLC-[a-f0-9]{32}$/i;
const CONFIRMATION = "READ_ONLY_MIDTRANS_STATUS_LOOKUP";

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

const parseOrderIds = (value: unknown): string[] | null => {
  if (!Array.isArray(value) || value.length < 1 || value.length > MAX_ORDER_IDS) return null;
  const ids = value.map((entry: unknown) => typeof entry === "string" ? entry.trim() : "");
  if (ids.some((id) => !ORDER_ID_PATTERN.test(id))) return null;
  if (new Set(ids).size !== ids.length) return null;
  return ids;
};

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  const allowed = (Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
    .split(",").map((value) => value.trim()).filter(Boolean);

  if (req.method === "OPTIONS") {
    if (origin && !allowed.includes(origin)) return new Response(null, { status: 403 });
    const headers = new Headers({
      "Vary": "Origin",
      "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
    });
    if (origin) headers.set("Access-Control-Allow-Origin", origin);
    return new Response(null, { status: 204, headers });
  }

  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405, origin);
  if (origin && !allowed.includes(origin)) return json({ error: "origin_not_allowed" }, 403, origin);

  if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !MIDTRANS_SERVER_KEY) {
    return json({ error: "status_lookup_not_configured" }, 503, origin);
  }
  if (MIDTRANS_ENV !== "sandbox") return json({ error: "sandbox_only" }, 503, origin);
  if (!Number.isSafeInteger(EXPECTED_GROSS_AMOUNT) || EXPECTED_GROSS_AMOUNT <= 0) {
    return json({ error: "expected_amount_configuration_invalid" }, 503, origin);
  }

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.match(/^Bearer\\s+(.+)$/i)?.[1] ?? "";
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
    const parsed: unknown = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json({ error: "invalid_request" }, 400, origin);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400, origin);
  }

  if (body.confirm !== CONFIRMATION) {
    return json({ error: "explicit_read_only_confirmation_required" }, 400, origin);
  }
  const orderIds = parseOrderIds(body.order_ids);
  if (!orderIds) return json({ error: "invalid_order_ids" }, 400, origin);

  const checkedAt = new Date().toISOString();
  const rows: Record<string, unknown>[] = [];

  for (const orderId of orderIds) {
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
        row.result_class = response.status === 401 ? "AUTHENTICATION_ERROR" : "HTTP_ERROR";
      } else {
        const payload: unknown = await response.json();
        const payloadIsObject = !!payload && typeof payload === "object" && !Array.isArray(payload);
        const providerPayload = payloadIsObject ? payload as Record<string, unknown> : {};
        const providerOrderId = typeof providerPayload.order_id === "string" ? providerPayload.order_id : null;
        const rawAmount = providerPayload.gross_amount ?? null;
        const amount = Number(rawAmount);
        const currency = typeof providerPayload.currency === "string" ? providerPayload.currency : null;
        const orderIdMatches = providerOrderId === orderId;
        const amountIsValid = Number.isFinite(amount) && amount === EXPECTED_GROSS_AMOUNT;
        const currencyIsValid = currency === null || currency === "IDR";

        // Return only bounded diagnostic fields; never expose provider headers or raw payload.
        row.diagnostic = {
          payload_shape: payloadIsObject ? "object" : Array.isArray(payload) ? "array" : typeof payload,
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
          row.transaction_id = typeof providerPayload.transaction_id === "string" ? providerPayload.transaction_id : null;
          row.transaction_status = typeof providerPayload.transaction_status === "string" ? providerPayload.transaction_status : null;
          row.fraud_status = typeof providerPayload.fraud_status === "string" ? providerPayload.fraud_status : null;
          row.gross_amount = String(providerPayload.gross_amount);
          row.currency = currency;
          row.settlement_time = typeof providerPayload.settlement_time === "string" ? providerPayload.settlement_time : null;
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
