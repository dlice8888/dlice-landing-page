import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const MAX_BYTES = 5 * 1024 * 1024;
const ALLOWED_MIME = new Set([
  "application/pdf",
  "image/jpeg",
  "image/png",
  "image/webp",
]);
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

function detectMime(bytes: Uint8Array): string | null {
  const starts = (...values: number[]) => values.every((value, index) => bytes[index] === value);
  if (starts(0x25, 0x50, 0x44, 0x46, 0x2d)) return "application/pdf";
  if (starts(0xff, 0xd8, 0xff)) return "image/jpeg";
  if (starts(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a)) return "image/png";
  if (bytes.length >= 12 &&
      String.fromCharCode(...bytes.slice(0, 4)) === "RIFF" &&
      String.fromCharCode(...bytes.slice(8, 12)) === "WEBP") return "image/webp";
  return null;
}

async function readBounded(response: Response): Promise<Uint8Array> {
  const declared = Number(response.headers.get("content-length") ?? "0");
  if (Number.isFinite(declared) && declared > MAX_BYTES) throw new Error("ATTACHMENT_TOO_LARGE");
  if (!response.body) throw new Error("ATTACHMENT_BODY_MISSING");
  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_BYTES) {
        await reader.cancel();
        throw new Error("ATTACHMENT_TOO_LARGE");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  if (total < 1) throw new Error("ATTACHMENT_EMPTY");
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return result;
}

function extensionFor(mime: string): string {
  switch (mime) {
    case "application/pdf": return "pdf";
    case "image/jpeg": return "jpg";
    case "image/png": return "png";
    case "image/webp": return "webp";
    default: throw new Error("ATTACHMENT_MIME_UNSUPPORTED");
  }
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
    bytes = await readBounded(objectResponse);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "ATTACHMENT_READ_FAILED" }, 422);
  }
  const actualMime = detectMime(bytes);
  if (!actualMime || !ALLOWED_MIME.has(actualMime)) {
    return json({ error: "ATTACHMENT_CONTENT_TYPE_INVALID" }, 422);
  }
  const responseMime = (objectResponse.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  if (responseMime && responseMime !== actualMime && !(responseMime === "image/jpg" && actualMime === "image/jpeg")) {
    return json({ error: "ATTACHMENT_MIME_METADATA_MISMATCH" }, 422);
  }

  const digestInput = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(digestInput).set(bytes);
  const digest = await crypto.subtle.digest("SHA-256", digestInput);
  const sha256 = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
  const expectedPath = `${pathPrefix}${idempotencyKey}-${sha256}.${extensionFor(actualMime)}`;
  if (objectPath !== expectedPath) return json({ error: "ATTACHMENT_DIGEST_PATH_MISMATCH" }, 422);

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
      p_attachment_mime_type: actualMime,
      p_attachment_size_bytes: bytes.byteLength,
      p_idempotency_key: idempotencyKey,
      p_actor_user_id: authUser.id,
    }),
  });
  const rpcBody = await rpcResponse.text();
  if (!rpcResponse.ok) {
    return json({ error: "SUPPLIER_INVOICE_RPC_REJECTED", status: rpcResponse.status }, 422);
  }
  try {
    return json({ result: JSON.parse(rpcBody), evidence: { sha256, mime_type: actualMime, size_bytes: bytes.byteLength } }, 201);
  } catch {
    return json({ error: "SUPPLIER_INVOICE_RPC_INVALID_RESPONSE" }, 502);
  }
});
