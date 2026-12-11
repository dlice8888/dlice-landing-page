export const MAX_SUPPLIER_PROOF_BYTES = 5 * 1024 * 1024;

export function detectSupplierProofMime(bytes: Uint8Array): string | null {
  const starts = (...values: number[]) => values.every((value, index) => bytes[index] === value);
  if (starts(0x25, 0x50, 0x44, 0x46, 0x2d)) return "application/pdf";
  if (starts(0xff, 0xd8, 0xff)) return "image/jpeg";
  if (starts(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a)) return "image/png";
  if (bytes.length >= 12 &&
      String.fromCharCode(...bytes.slice(0, 4)) === "RIFF" &&
      String.fromCharCode(...bytes.slice(8, 12)) === "WEBP") return "image/webp";
  return null;
}

export async function readSupplierProofBytes(response: Response): Promise<Uint8Array> {
  const declared = Number(response.headers.get("content-length") ?? "0");
  if (Number.isFinite(declared) && declared > MAX_SUPPLIER_PROOF_BYTES) {
    throw new Error("ATTACHMENT_TOO_LARGE");
  }
  if (!response.body) throw new Error("ATTACHMENT_BODY_MISSING");
  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_SUPPLIER_PROOF_BYTES) {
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

export async function verifySupplierProofBytes(
  bytes: Uint8Array,
  responseMimeHeader: string | null,
  tenantId: string,
  branchId: string,
  idempotencyKey: string,
  objectPath: string,
): Promise<{ sha256: string; mimeType: string; sizeBytes: number }> {
  const mimeType = detectSupplierProofMime(bytes);
  if (!mimeType) throw new Error("ATTACHMENT_CONTENT_TYPE_INVALID");
  const responseMime = (responseMimeHeader ?? "").split(";")[0].trim().toLowerCase();
  if (responseMime && responseMime !== mimeType &&
      !(responseMime === "image/jpg" && mimeType === "image/jpeg")) {
    throw new Error("ATTACHMENT_MIME_METADATA_MISMATCH");
  }
  const digestInput = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(digestInput).set(bytes);
  const digest = await crypto.subtle.digest("SHA-256", digestInput);
  const sha256 = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
  const prefix = `tenants/${tenantId}/branches/${branchId}/invoice-proofs/`;
  const expectedPath = `${prefix}${idempotencyKey}-${sha256}.${extensionFor(mimeType)}`;
  if (objectPath !== expectedPath) throw new Error("ATTACHMENT_DIGEST_PATH_MISMATCH");
  return { sha256, mimeType, sizeBytes: bytes.byteLength };
}
