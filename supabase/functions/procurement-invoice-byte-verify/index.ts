import "jsr:@supabase/functions-js/edge-runtime.d.ts";

import { readSupplierProofBytes, verifySupplierProofBytes } from "./proof-validation.ts";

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
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "SERVER_CONFIGURATION_MISSING" }, 500);
  }

  const authorization = request.headers.get("authorization") ?? "";
  const tokenMatch = authorization.match(/^Bearer\s+(.+)$/i);
  if (!tokenMatch) return json({ error: "AUTHENTICATION_REQUIRED" }, 401);

  // Resolve the actor from Supabase Auth; never accept actor_user_id from request JSON.
  const authResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization: `Bearer ${tokenMatch[1]}` },
  });
  if (!authResponse.ok) return json({ error: "AUTHENTICATION_INVALID" }, 401);
  const authUser: unknown = await authResponse.json();
  if (!isRecord(authUser) || typeof authUser.id !== "string" || !UUID_RE.test(authUser.id)) {
    return json({ error: "AUTHENTICATION_INVALID" }, 401);
  }

  let input: unknown;
  try {
    input = await request.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }
  if (!isRecord(input)) return json({ error: "INVALID_REQUEST" }, 400);

  const requiredStrings = [
    "tenant_id", "branch_id", "purchase_order_id", "supplier_id",
    "supplier_invoice_number", "invoice_date", "attachment_object_path", "idempotency_key",
  ] as const;
  for (const key of requiredStrings) {
    if (typeof input[key] !== "string" || input[key].trim() === "") {
      return json({ error: "INVALID_REQUEST", field: key }, 400);
    }
  }
  for (const key of ["tenant_id", "branch_id", "purchase_order_id", "supplier_id", "idempotency_key"] as const) {
    if (!UUID_RE.test(input[key] as string)) return json({ error: "INVALID_UUID", field: key }, 400);
  }
  if (typeof input.invoice_date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(input.invoice_date)) {
    return json({ error: "INVALID_INVOICE_DATE" }, 400);
  }
  if (input.due_date !== undefined && input.due_date !== null &&
      (typeof input.due_date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(input.due_date))) {
    return json({ error: "INVALID_DUE_DATE" }, 400);
  }
  for (const key of ["subtotal_idr", "tax_idr"] as const) {
    if (!Number.isSafeInteger(input[key]) || (input[key] as number) < 0) {
      return json({ error: "INVALID_AMOUNT", field: key }, 400);
    }
  }
  if ((input.subtotal_idr as number) + (input.tax_idr as number) > Number.MAX_SAFE_INTEGER) {
    return json({ error: "INVALID_AMOUNT" }, 400);
  }

  const tenantId = input.tenant_id as string;
  const branchId = input.branch_id as string;
  const idempotencyKey = input.idempotency_key as string;
  const objectPath = input.attachment_object_path as string;
  const pathPrefix = `tenants/${tenantId}/branches/${branchId}/invoice-proofs/`;
  if (!objectPath.startsWith(pathPrefix) || objectPath.includes("..") ||
      objectPath.includes("\\") || objectPath.startsWith("/")) {
    return json({ error: "ATTACHMENT_PATH_SCOPE_INVALID" }, 403);
  }

  // Download the private object using server credentials, then hash the actual bytes.
  const encodedPath = objectPath.split("/").map(encodeURIComponent).join("/");
  const objectUrl = `${supabaseUrl}/storage/v1/object/dlice-supplier-invoice-proofs/${encodedPath}`;
  const objectResponse = await fetch(objectUrl, {
    headers: { apikey: serviceRoleKey, authorization: `Bearer ${serviceRoleKey}` },
  });
  if (!objectResponse.ok) return json({ error: "ATTACHMENT_OBJECT_NOT_FOUND" }, 422);

  let bytes: Uint8Array;
  try {
    bytes = await readSupplierProofBytes(objectResponse);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "ATTACHMENT_READ_FAILED" }, 422);
  }
  let evidence: { sha256: string; mimeType: string; sizeBytes: number };
  try {
    evidence = await verifySupplierProofBytes(
      bytes,
      objectResponse.headers.get("content-type"),
      tenantId,
      branchId,
      idempotencyKey,
      objectPath,
    );
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "ATTACHMENT_VERIFICATION_FAILED" }, 422);
  }
  const { sha256 } = evidence;

  // The RPC is service-role-only. Its actor argument is derived exclusively from Auth.
  const rpcResponse = await fetch(`${supabaseUrl}/rest/v1/rpc/procurement_receive_supplier_invoice`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      p_tenant_id: tenantId,
      p_branch_id: branchId,
      p_purchase_order_id: input.purchase_order_id,
      p_supplier_id: input.supplier_id,
      p_supplier_invoice_number: input.supplier_invoice_number,
      p_invoice_date: input.invoice_date,
      p_due_date: input.due_date ?? null,
      p_subtotal_idr: input.subtotal_idr,
      p_tax_idr: input.tax_idr,
      p_attachment_object_path: objectPath,
      p_attachment_sha256: sha256,
      p_attachment_mime_type: evidence.mimeType,
      p_attachment_size_bytes: evidence.sizeBytes,
      p_idempotency_key: idempotencyKey,
      p_actor_user_id: authUser.id,
    }),
  });
  const rpcBody = await rpcResponse.text();
  if (!rpcResponse.ok) {
    return json({ error: "SUPPLIER_INVOICE_RPC_REJECTED", status: rpcResponse.status }, 422);
  }
  try {
    return json({ result: JSON.parse(rpcBody), evidence: { sha256, mime_type: evidence.mimeType, size_bytes: evidence.sizeBytes } }, 201);
  } catch {
    return json({ error: "SUPPLIER_INVOICE_RPC_INVALID_RESPONSE" }, 502);
  }
});
