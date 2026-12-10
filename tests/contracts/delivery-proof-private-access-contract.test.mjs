import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const edge = await readFile(new URL("supabase/functions/dlice-orders/index.ts", root), "utf8");

test("private delivery proof retrieval is branch-authorized and short-lived", () => {
  const start = edge.indexOf('if (action === "erp-get-delivery-proof-url")');
  const end = edge.indexOf('if (action === "erp-transition-delivery-dispatch")', start);
  assert.ok(start >= 0 && end > start, "delivery proof retrieval action must exist before dispatch transitions");
  const handler = edge.slice(start, end);
  assert.match(handler, /hasPerm\("orders"\).*hasPerm\("pos"\)/s);
  assert.match(handler, /delivery_storage_evidence/);
  assert.match(handler, /branchAccess\(evidence\.branch_id\)/);
  assert.match(handler, /evidence\.bucket_id!==["']delivery-proof["']/);
  assert.match(handler, /expectedPrefix/);
  assert.match(handler, /createSignedUrl\(evidence\.object_path,60\)/);
  assert.match(handler, /delivery\.proof\.storage_accessed/);
  assert.match(handler, /expires_in_seconds:60/);
  assert.ok(!/createSignedUrl\([^,]+,\s*(?:3600|86400)\)/.test(handler), "delivery proof URLs must not outlive the short access window");
});
