import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const url = Deno.env.get("SUPABASE_URL") ?? "";
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const publicKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
const authClient = createClient(url, publicKey, { auth: { persistSession: false } });
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});
const uuid = (value: unknown) => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
const fail = (message: string, status = 400) => json({ error: message }, status);
const decodeBase64 = (value: string) => {
  const raw = atob(value);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes;
};
const sha256 = async (bytes: Uint8Array) => {
  const copy = new Uint8Array(bytes.byteLength);
  copy.set(bytes);
  return [...new Uint8Array(await crypto.subtle.digest("SHA-256", copy.buffer))].map((v) => v.toString(16).padStart(2, "0")).join("");
};
const validMagic = (bytes: Uint8Array, mime: string) => {
  if (mime === "image/jpeg") return bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  if (mime === "image/png") return bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47;
  if (mime === "image/webp") return String.fromCharCode(...bytes.slice(0, 4)) === "RIFF" && String.fromCharCode(...bytes.slice(8, 12)) === "WEBP";
  if (mime === "application/pdf") return String.fromCharCode(...bytes.slice(0, 4)) === "%PDF";
  return false;
};

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  if (!url || !serviceKey || !publicKey) return fail("payment_service_not_configured", 503);
  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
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
  const action = body.action;
  const tenantId = body.tenant_id;
  const branchId = body.branch_id;
  if (!uuid(tenantId)) return fail("tenant_required");
  if (body.action !== "publish_instructions" && !uuid(branchId)) return fail("branch_required");

  if (action === "publish_instructions") {
    const bankName = body.bank_name;
    const accountHolder = body.account_holder;
    const accountNumber = body.bank_account_number;
    const idempotencyKey = body.idempotency_key;
    const mime = body.mime_type;
    const base64 = body.qris_file_base64;
    if (typeof bankName !== "string" || bankName.trim().length < 2 || bankName.length > 120 ||
        typeof accountHolder !== "string" || accountHolder.trim().length < 2 || accountHolder.length > 120 ||
        typeof accountNumber !== "string" || !/^[0-9]{8,24}$/.test(accountNumber) ||
        typeof idempotencyKey !== "string" || idempotencyKey.trim().length < 8 || idempotencyKey.length > 120 ||
        typeof mime !== "string" || !["image/jpeg", "image/png", "image/webp"].includes(mime) ||
        typeof base64 !== "string" || base64.length > 8_000_000) return fail("reseller_payment_instructions_invalid");
    let bytes: Uint8Array;
    try { bytes = decodeBase64(base64); } catch { return fail("qris_image_invalid"); }
    if (bytes.byteLength < 64 || bytes.byteLength > 5_000_000 || !validMagic(bytes, mime)) return fail("qris_image_type_or_size_invalid");
    const extension = ({ "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp" } as Record<string, string>)[mime];
    const keyDigest = await sha256(new TextEncoder().encode(idempotencyKey));
    const path = tenantId + "/reseller-qris/" + keyDigest + "." + extension;
    const bucket = admin.storage.from("dlice-payment-assets");
    const existing = await bucket.download(path);
    let uploaded = false;
    if (existing.data) {
      const existingBytes = new Uint8Array(await existing.data.arrayBuffer());
      if (await sha256(existingBytes) !== await sha256(bytes)) return fail("instruction_idempotency_key_reused_with_different_qris", 409);
    } else {
      const { error: uploadError } = await bucket.upload(path, bytes, { contentType: mime, upsert: false, cacheControl: "3600" });
      if (uploadError) return fail("qris_instruction_upload_failed", 500);
      uploaded = true;
    }
    const { data, error } = await admin.rpc("pos_publish_reseller_payment_instructions_atomic", {
      p_tenant_id: tenantId, p_actor_user_id: actorId, p_bank_name: bankName.trim(),
      p_account_holder: accountHolder.trim(), p_account_number: accountNumber,
      p_qris_storage_path: path, p_idempotency_key: idempotencyKey.trim(),
    });
    if (error || !data) {
      if (uploaded) await bucket.remove([path]);
      return fail(error?.message ?? "reseller_payment_instructions_publish_failed", 409);
    }
    return json({ ok: true, instructions: { ...data, accountNumberMasked: "••••" + accountNumber.slice(-4) } });
  }

  if (action === "get_instructions") {
    const { data: instructions, error: instructionError } = await admin.rpc("pos_get_reseller_payment_instructions_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
    });
    if (instructionError || !instructions) return fail(instructionError?.message ?? "reseller_payment_instructions_unavailable", 404);
    const { data: accountNumber, error: accountError } = await admin.rpc("pos_get_reseller_bank_account_number_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
    });
    if (accountError || typeof accountNumber !== "string" || !accountNumber) return fail("bank_account_instructions_unavailable", 404);
    const { data: signed, error: signedError } = await admin.storage.from("dlice-payment-assets")
      .createSignedUrl(String(instructions.qrisStoragePath), 300);
    if (signedError || !signed?.signedUrl) return fail("qris_instructions_unavailable", 404);
    return json({ ok: true, instructions: { tenantId, branchId, version: instructions.version,
      bankName: instructions.bankName, accountHolder: instructions.accountHolder,
      accountNumber, accountNumberMasked: instructions.accountNumberMasked, qrisImageUrl: signed.signedUrl } });
  }

  if (action === "submit") {
    const saleId = body.sale_id;
    const method = body.payment_method;
    const amountIdr = body.amount_idr;
    const reference = body.reference;
    const idempotencyKey = body.idempotency_key;
    const mime = body.mime_type;
    const base64 = body.file_base64;
    if (!uuid(saleId) || !["bank_transfer", "qris"].includes(String(method)) ||
        !Number.isSafeInteger(amountIdr) || Number(amountIdr) <= 0 ||
        typeof reference !== "string" || !reference.trim() || reference.length > 120 ||
        typeof idempotencyKey !== "string" || idempotencyKey.length < 8 || idempotencyKey.length > 120 ||
        typeof mime !== "string" || typeof base64 !== "string" || base64.length > 8_000_000) {
      return fail("manual_payment_input_invalid");
    }
    let bytes: Uint8Array;
    try { bytes = decodeBase64(base64); } catch { return fail("proof_file_invalid"); }
    if (bytes.byteLength < 64 || bytes.byteLength > 5_000_000 || !validMagic(bytes, mime)) return fail("proof_file_type_or_size_invalid");
    const extension = ({ "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp", "application/pdf": "pdf" } as Record<string, string>)[mime];
    if (!extension) return fail("proof_mime_not_allowed");
    const keyDigest = await sha256(new TextEncoder().encode(idempotencyKey));
    const path = tenantId + "/" + branchId + "/" + saleId + "/" + keyDigest + "." + extension;
    const bucket = admin.storage.from("dlice-payment-proofs");
    const existing = await bucket.download(path);
    if (existing.data) {
      const existingBytes = new Uint8Array(await existing.data.arrayBuffer());
      if (await sha256(existingBytes) !== await sha256(bytes)) return fail("idempotency_key_reused_with_different_proof", 409);
    } else {
      const { error: uploadError } = await bucket.upload(path, bytes, {
        contentType: mime, upsert: false, cacheControl: "3600",
      });
      if (uploadError) return fail("proof_upload_failed", 500);
    }
    const { data, error } = await admin.rpc("pos_submit_manual_payment_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId, p_sale_id: saleId,
      p_payment_method: method, p_amount_idr: amountIdr, p_reference: reference.trim(),
      p_proof_storage_path: path, p_idempotency_key: idempotencyKey,
    });
    if (error || !data) {
      await admin.storage.from("dlice-payment-proofs").remove([path]);
      return fail(error?.message === "POS_MANUAL_PAYMENT_RESELLER_ONLY" ? "reseller_manual_payment_only" : "manual_payment_submission_failed", 409);
    }
    return json({ ok: true, submission: data });
  }

  if (action === "decide") {
    const submissionId = body.submission_id;
    const decision = body.decision;
    const reason = body.reason;
    if (!uuid(submissionId) || !["approved", "rejected"].includes(String(decision)) ||
        typeof reason !== "string" || reason.trim().length < 8 || reason.length > 500) {
      return fail("manual_payment_decision_invalid");
    }
    const { data, error } = await admin.rpc("pos_decide_manual_payment_atomic", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_actor_user_id: actorId,
      p_submission_id: submissionId, p_decision: decision, p_reason: reason.trim(),
    });
    if (error || !data) return fail(error?.message ?? "manual_payment_decision_failed", 409);
    return json({ ok: true, decision: data });
  }
  return fail("unsupported_action", 404);
});
