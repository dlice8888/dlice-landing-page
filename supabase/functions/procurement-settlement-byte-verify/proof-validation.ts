export const MAX_SETTLEMENT_PROOF_BYTES = 5 * 1024 * 1024;

export function detectSettlementProofMime(bytes: Uint8Array): string | null {
  const starts = (...values: number[]) => values.every((value, index) => bytes[index] === value);
  if (starts(0x25,0x50,0x44,0x46,0x2d)) return "application/pdf";
  if (starts(0xff,0xd8,0xff)) return "image/jpeg";
  if (starts(0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a)) return "image/png";
  if (bytes.length >= 12 && String.fromCharCode(...bytes.slice(0,4)) === "RIFF" &&
      String.fromCharCode(...bytes.slice(8,12)) === "WEBP") return "image/webp";
  return null;
}

export async function readBoundedSettlementProof(stream: ReadableStream<Uint8Array>): Promise<Uint8Array> {
  const reader = stream.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const {done,value} = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_SETTLEMENT_PROOF_BYTES) {
        await reader.cancel();
        throw new Error("SETTLEMENT_PROOF_TOO_LARGE");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  if (total < 1) throw new Error("SETTLEMENT_PROOF_EMPTY");
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk,offset); offset += chunk.byteLength; }
  return bytes;
}

export async function verifySettlementProofBytes(
  bytes: Uint8Array,
  responseMimeHeader: string | null,
  tenantId: string,
  branchId: string,
  idempotencyKey: string,
): Promise<{sha256:string;mimeType:string;sizeBytes:number;objectPath:string}> {
  if (!/^[A-Za-z0-9_-]{8,120}$/.test(idempotencyKey)) throw new Error("SETTLEMENT_IDEMPOTENCY_KEY_INVALID");
  if (bytes.byteLength < 1 || bytes.byteLength > MAX_SETTLEMENT_PROOF_BYTES) throw new Error("SETTLEMENT_PROOF_SIZE_INVALID");
  const mimeType = detectSettlementProofMime(bytes);
  if (!mimeType) throw new Error("SETTLEMENT_PROOF_CONTENT_TYPE_INVALID");
  const responseMime = (responseMimeHeader ?? "").split(";")[0].trim().toLowerCase();
  if (responseMime && responseMime !== mimeType && !(responseMime === "image/jpg" && mimeType === "image/jpeg")) {
    throw new Error("SETTLEMENT_PROOF_MIME_METADATA_MISMATCH");
  }
  const digestInput = new ArrayBuffer(bytes.byteLength);
  new Uint8Array(digestInput).set(bytes);
  const digest = await crypto.subtle.digest("SHA-256",digestInput);
  const sha256 = Array.from(new Uint8Array(digest),byte=>byte.toString(16).padStart(2,"0")).join("");
  const extension = mimeType === "application/pdf" ? "pdf" : mimeType === "image/jpeg" ? "jpg" : mimeType === "image/png" ? "png" : "webp";
  const objectPath = `tenants/${tenantId}/branches/${branchId}/settlement-proofs/${idempotencyKey}-${sha256}.${extension}`;
  return {sha256,mimeType,sizeBytes:bytes.byteLength,objectPath};
}
