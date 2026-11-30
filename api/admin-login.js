// Same-origin login relay for Vercel Preview deployments.
// The browser must not call dlice-orders directly: that function intentionally
// uses an exact DLICE_ALLOWED_ORIGINS allowlist. This fixed relay removes the
// browser Origin from the server-to-server request without weakening CORS.
const PROJECTS = {
  production: {
    url: "https://gdjlkrmlsurcdbwnmqgg.supabase.co",
    publishableKey: "sb_publishable_5Y2R3Z33ovSH7rC9IDImvw_hKFLdGR0",
  },
  staging: {
    url: "https://higoadrzxnhzbbwhdbmh.supabase.co",
    publishableKey: "sb_publishable_IdIMH7cyqSpQzlOttr2HNw_EA0kJOVo",
  },
};

module.exports = async function adminLogin(req, res) {
  res.setHeader("Cache-Control", "no-store, max-age=0");
  res.setHeader("X-Content-Type-Options", "nosniff");

  if (req.method !== "POST") {
    res.setHeader("Allow", "POST");
    return res.status(405).json({ error: "method_not_allowed" });
  }

  const rawLength = Number(req.headers["content-length"] || 0);
  if (Number.isFinite(rawLength) && rawLength > 8192) {
    return res.status(413).json({ error: "request_too_large" });
  }

  let body = req.body;
  if (typeof body === "string") {
    try {
      body = JSON.parse(body);
    } catch {
      return res.status(400).json({ error: "invalid_json" });
    }
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return res.status(400).json({ error: "invalid_request" });
  }

  const username = typeof body.username === "string" ? body.username.trim().toLowerCase() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!/^[a-zA-Z0-9._-]{3,32}$/.test(username) || password.length < 1 || password.length > 128) {
    return res.status(400).json({ error: "invalid_credentials_format" });
  }

  const project = process.env.VERCEL_ENV === "production" ? PROJECTS.production : PROJECTS.staging;

  try {
    const upstream = await fetch(project.url + "/functions/v1/dlice-orders", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "apikey": project.publishableKey,
      },
      body: JSON.stringify({ action: "admin-login", username, password }),
      cache: "no-store",
      redirect: "error",
      signal: AbortSignal.timeout(15000),
    });

    const responseText = await upstream.text();
    let responseBody;
    try {
      responseBody = JSON.parse(responseText);
    } catch {
      responseBody = { error: "authentication_service_invalid_response" };
    }
    return res.status(upstream.status).json(responseBody);
  } catch {
    return res.status(502).json({ error: "authentication_service_unavailable" });
  }
};
