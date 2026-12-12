import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) return json({ error: "SERVER_CONFIGURATION_MISSING" }, 500);

  const bearer = request.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!bearer) return json({ error: "AUTHENTICATION_REQUIRED" }, 401);
  const authResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization: `Bearer ${bearer}` },
  });
  if (!authResponse.ok) return json({ error: "AUTHENTICATION_INVALID" }, 401);
  const user: unknown = await authResponse.json();
  if (!isRecord(user) || typeof user.id !== "string" || !UUID_RE.test(user.id)) {
    return json({ error: "AUTHENTICATION_INVALID" }, 401);
  }

  let input: unknown;
  try { input = await request.json(); } catch { return json({ error: "INVALID_JSON" }, 400); }
  if (!isRecord(input) || typeof input.action !== "string") return json({ error: "INVALID_REQUEST" }, 400);

  let rpc: string;
  let args: Record<string, unknown>;
  switch (input.action) {
    case "create_account":
      if (typeof input.tenant_id !== "string" || !UUID_RE.test(input.tenant_id) ||
          typeof input.account_code !== "string" || typeof input.account_name !== "string" ||
          !["asset","liability","equity","revenue","expense"].includes(String(input.account_nature)) ||
          typeof input.is_postable !== "boolean") {
        return json({ error: "INVALID_COA_INPUT" }, 400);
      }
      rpc = "finance_create_chart_of_account";
      args = {
        p_tenant_id: input.tenant_id,
        p_account_code: input.account_code,
        p_account_name: input.account_name,
        p_account_nature: input.account_nature,
        p_is_postable: input.is_postable,
        p_actor_user_id: user.id,
      };
      break;
    case "create_ap_mapping":
      if (typeof input.tenant_id !== "string" || !UUID_RE.test(input.tenant_id) ||
          typeof input.branch_id !== "string" || !UUID_RE.test(input.branch_id) ||
          typeof input.inventory_expense_account_id !== "string" || !UUID_RE.test(input.inventory_expense_account_id) ||
          typeof input.accounts_payable_account_id !== "string" || !UUID_RE.test(input.accounts_payable_account_id)) {
        return json({ error: "INVALID_AP_MAPPING_INPUT" }, 400);
      }
      rpc = "procurement_create_supplier_ap_account_mapping";
      args = {
        p_tenant_id: input.tenant_id,
        p_branch_id: input.branch_id,
        p_inventory_expense_account_id: input.inventory_expense_account_id,
        p_accounts_payable_account_id: input.accounts_payable_account_id,
        p_actor_user_id: user.id,
      };
      break;
    case "approve_ap_mapping":
      if (typeof input.mapping_id !== "string" || !UUID_RE.test(input.mapping_id)) {
        return json({ error: "INVALID_AP_MAPPING_INPUT" }, 400);
      }
      rpc = "procurement_approve_supplier_ap_account_mapping";
      args = { p_mapping_id: input.mapping_id, p_actor_user_id: user.id };
      break;
    default:
      return json({ error: "UNSUPPORTED_ACTION" }, 400);
  }

  const response = await fetch(`${supabaseUrl}/rest/v1/rpc/${rpc}`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
  });
  const result = await response.text();
  if (!response.ok) return json({ error: "FINANCE_COA_RPC_REJECTED", status: response.status }, 422);
  try { return json({ result: JSON.parse(result) }); }
  catch { return json({ error: "FINANCE_COA_RPC_INVALID_RESPONSE" }, 502); }
});
