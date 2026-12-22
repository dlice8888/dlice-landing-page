import {
  detectSupplierProofMime,
  readSupplierProofBytes,
  verifySupplierProofBytes,
  MAX_SUPPLIER_PROOF_BYTES,
} from "./proof-validation.ts";

Deno.test("detects PDF magic bytes, not filename or caller metadata", () => {
  assertEquals(detectSupplierProofMime(new TextEncoder().encode("%PDF-1.7")), "application/pdf");
  assertEquals(detectSupplierProofMime(new TextEncoder().encode("not a PDF")), null);
});

Deno.test("detects JPEG, PNG and WebP signatures", () => {
  assertEquals(detectSupplierProofMime(new Uint8Array([0xff,0xd8,0xff,0x00])), "image/jpeg");
  assertEquals(detectSupplierProofMime(new Uint8Array([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a])), "image/png");
  assertEquals(detectSupplierProofMime(new Uint8Array([0x52,0x49,0x46,0x46,0,0,0,0,0x57,0x45,0x42,0x50])), "image/webp");
});

Deno.test("reads actual streamed bytes and enforces byte limit", async () => {
  const bytes = new TextEncoder().encode("%PDF-1.7 actual bytes");
  const response = new Response(new ReadableStream({
    start(controller) {
      controller.enqueue(bytes.slice(0, 6));
      controller.enqueue(bytes.slice(6));
      controller.close();
    },
  }));
  const actual = await readSupplierProofBytes(response);
  assertEquals(actual, bytes);

  const tooLarge = new Response(new Uint8Array(MAX_SUPPLIER_PROOF_BYTES + 1));
  await assertRejects(() => readSupplierProofBytes(tooLarge), Error, "ATTACHMENT_TOO_LARGE");
});

Deno.test("rejects empty content and MIME metadata mismatch", async () => {
  await assertRejects(() => readSupplierProofBytes(new Response(new Uint8Array())), Error, "ATTACHMENT_EMPTY");
  const bytes = new TextEncoder().encode("%PDF-1.7");
  await assertRejects(
    () => verifySupplierProofBytes(bytes, "image/png", "11111111-1111-4111-8111-111111111111",
      "22222222-2222-4222-8222-222222222222", "33333333-3333-4333-8333-333333333333", "path"),
    Error,
    "ATTACHMENT_MIME_METADATA_MISMATCH",
  );
});

Deno.test("computes SHA-256 from actual bytes and binds digest to tenant/branch object path", async () => {
  const bytes = new TextEncoder().encode("%PDF-1.7 proof bytes");
  const tenant = "11111111-1111-4111-8111-111111111111";
  const branch = "22222222-2222-4222-8222-222222222222";
  const key = "33333333-3333-4333-8333-333333333333";
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const expectedHash = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
  const path = `tenants/${tenant}/branches/${branch}/invoice-proofs/${key}-${expectedHash}.pdf`;
  const evidence = await verifySupplierProofBytes(bytes, "application/pdf", tenant, branch, key, path);
  assertEquals(evidence.sha256, expectedHash);
  assertEquals(evidence.sizeBytes, bytes.byteLength);
  assertEquals(evidence.mimeType, "application/pdf");

  await assertRejects(
    () => verifySupplierProofBytes(bytes, "application/pdf", tenant, branch, key, path.replace(tenant, "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")),
    Error,
    "ATTACHMENT_DIGEST_PATH_MISMATCH",
  );
});

function assertEquals<T>(actual: T, expected: T): void {
  if (actual instanceof Uint8Array && expected instanceof Uint8Array) {
    if (actual.length !== expected.length || actual.some((v, i) => v !== expected[i])) {
      throw new Error(`Expected bytes ${expected}, got ${actual}`);
    }
    return;
  }
  if (actual !== expected) throw new Error(`Expected ${expected}, got ${actual}`);
}

async function assertRejects(
  action: () => Promise<unknown>,
  errorType: new (...args: never[]) => Error,
  message: string,
): Promise<void> {
  try {
    await action();
  } catch (error) {
    if (!(error instanceof errorType) || error.message !== message) {
      throw new Error(`Expected ${message}, got ${String(error)}`);
    }
    return;
  }
  throw new Error(`Expected rejection: ${message}`);
}
