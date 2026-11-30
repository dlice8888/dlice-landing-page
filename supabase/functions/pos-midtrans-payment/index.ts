// Retired staging endpoint. Preserve the historical midtrans-pos-webhook separately.
const allowedOrigins = new Set(
  (Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter((value) => /^https:\/\/[a-z0-9.-]+(?::\d+)?$/.test(value)),
);

const cors = (origin: string | null) => ({
  ...(origin && allowedOrigins.has(origin) ? { "Access-Control-Allow-Origin": origin } : {}),
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});

export const retiredResponse = (origin: string | null, method: string) => {
  if (method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) {
      return new Response(JSON.stringify({ error: "origin_not_allowed" }), {
        status: 403,
        headers: { ...cors(origin), "Content-Type": "application/json", "Cache-Control": "no-store" },
      });
    }
    return new Response(null, { status: 204, headers: cors(origin) });
  }

  if (origin && !allowedOrigins.has(origin)) {
    return new Response(JSON.stringify({ error: "origin_not_allowed" }), {
      status: 403,
      headers: { ...cors(origin), "Content-Type": "application/json", "Cache-Control": "no-store" },
    });
  }

  return new Response(JSON.stringify({
    error: "payment_provider_retired",
    code: "POS_MIDTRANS_CREATION_RETIRED",
    message: "Midtrans payment creation is retired. Use HQ-managed bank transfer or QRIS.",
  }), {
    status: 410,
    headers: { ...cors(origin), "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
};

Deno.serve((req: Request) => retiredResponse(req.headers.get("Origin"), req.method));
