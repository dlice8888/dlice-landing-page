import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const authProbe = await readFile(new URL("../runtime/dlice-orders-auth-action-probes.mjs", import.meta.url), "utf8");

test("private delivery proof retrieval is branch-authorized, audited, and short-lived", () => {
  const start = edge.indexOf('if (action === "erp-get-delivery-proof-url")');
  const end = edge.indexOf('if (action === "erp-transition-delivery-dispatch")', start);
  assert.ok(start >= 0 && end > start, "delivery proof retrieval action must exist before dispatch transitions");
  const handler = edge.slice(start, end);
  assert.match(handler, /hasPerm\("orders"\).*hasPerm\("pos"\)/s);
  assert.match(handler, /delivery_storage_evidence/);
  assert.match(handler, /branchAccess\(evidence\.branch_id\)/);
  assert.match(handler, /evidence\.bucket_id!==["']delivery-proof["']/);
  assert.match(handler, /expectedPrefix/);
  assert.match(handler, /object_path\.includes\(["']\.\.["']\)/);
  assert.match(handler, /createSignedUrl\(evidence\.object_path,60\)/);
  assert.match(handler, /delivery\.proof\.storage_accessed/);
  assert.match(handler, /if\(auditError\).*return fail/s);
  assert.match(handler, /expires_in_seconds:60/);
  assert.ok(!/createSignedUrl\([^,]+,\s*(?:3600|86400)\)/.test(handler), "delivery proof URLs must not outlive the short access window");
});

test("custom auth probe inventory exactly matches the current staging edge action set", () => {
  const explicitActions = [...edge.matchAll(/action\s*===\s*"([^"]+)"/g)].map((match) => match[1]);
  const groupedActions = [...edge.matchAll(/const\s+\w+\s*=\s*new Set\(\[([\s\S]*?)\]\)/g)]
    .flatMap((match) => [...match[1].matchAll(/"([^"]+)"/g)].map((item) => item[1]));
  const actions = [...new Set([...explicitActions, ...groupedActions])]
    .filter((action) => action.startsWith("admin-") || action.startsWith("erp-"));
  assert.equal(actions.length, 296);
  assert.ok(actions.includes('erp-map-tenant-inventory-item'));
  assert.ok(actions.includes('erp-list-reseller-order-approvals'));
  assert.ok(actions.includes('erp-decide-reseller-order-approval'));
  assert.match(authProbe, /actions\.length !== 296/);
});
