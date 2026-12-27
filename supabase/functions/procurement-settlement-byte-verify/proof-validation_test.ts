import { assertEquals, assertRejects } from "jsr:@std/assert@1.0.14";
import {
  detectSettlementProofMime,
  readBoundedSettlementProof,
  verifySettlementProofBytes,
} from "./proof-validation.ts";

Deno.test("settlement proof MIME is detected from actual file signatures",()=>{
  assertEquals(detectSettlementProofMime(new TextEncoder().encode("%PDF-1.7")), "application/pdf");
  assertEquals(detectSettlementProofMime(new Uint8Array([0xff,0xd8,0xff,0x00])), "image/jpeg");
  assertEquals(detectSettlementProofMime(new Uint8Array([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a])), "image/png");
  const webp=new Uint8Array(12);webp.set(new TextEncoder().encode("RIFF"),0);webp.set(new TextEncoder().encode("WEBP"),8);
  assertEquals(detectSettlementProofMime(webp),"image/webp");
  assertEquals(detectSettlementProofMime(new TextEncoder().encode("not a proof")),null);
});

Deno.test("settlement proof reader enforces the byte limit while streaming",async()=>{
  const stream=new ReadableStream<Uint8Array>({
    start(controller){controller.enqueue(new Uint8Array(1024));controller.close();}
  });
  assertEquals((await readBoundedSettlementProof(stream)).byteLength,1024);
  const oversized=new ReadableStream<Uint8Array>({
    start(controller){controller.enqueue(new Uint8Array(5*1024*1024));controller.enqueue(new Uint8Array(1));}
  });
  await assertRejects(()=>readBoundedSettlementProof(oversized),Error,"SETTLEMENT_PROOF_TOO_LARGE");
});

Deno.test("settlement proof digest and object path are derived from actual bytes",async()=>{
  const bytes=new TextEncoder().encode("%PDF-1.7 test bank advice");
  const result=await verifySettlementProofBytes(bytes,"application/pdf","tenant-1","branch-1","settlement_20261212");
  assertEquals(result.mimeType,"application/pdf");
  assertEquals(result.sizeBytes,bytes.byteLength);
  assertEquals(result.sha256.length,64);
  assertEquals(result.objectPath,`tenants/tenant-1/branches/branch-1/settlement-proofs/settlement_20261212-${result.sha256}.pdf`);
  await assertRejects(()=>verifySettlementProofBytes(bytes,"image/png","t","b","settlement_20261212"),Error,"SETTLEMENT_PROOF_MIME_METADATA_MISMATCH");
  await assertRejects(()=>verifySettlementProofBytes(bytes,"application/pdf","t","b","../bad-key-000"),Error,"SETTLEMENT_IDEMPOTENCY_KEY_INVALID");
});
