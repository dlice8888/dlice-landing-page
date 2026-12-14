import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("Order queue endpoint authenticates actor, checks order permission and calls stable keyset RPC", () => {
  const start = edge.indexOf('if (action === "list-order-queue")');
  const end = edge.indexOf('if (action === "get-order-timeline")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /const actor = await getAdmin\(req\)/);
  assert.match(block, /actor\.profile\.permissions\.includes\("orders"\)/);
  assert.match(block, /p_actor_user_id: actor\.user\.id/);
  assert.match(block, /p_cursor_created_at: cursorCreatedAt/);
  assert.match(block, /p_cursor_source_id: cursorSourceId/);
  assert.match(block, /limit > 200/);
});

test("Order timeline endpoint authenticates actor and checks tenant, branch and order permission", () => {
  const start = edge.indexOf('if (action === "get-order-timeline")');
  const end = edge.indexOf('if (action === "request-order-cancellation")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /const actor = await getAdmin\(req\)/);
  assert.match(block, /actor\.profile\.permissions\.includes\("orders"\)/);
  assert.match(block, /admin\.rpc\("list_order_timeline"/);
  assert.match(block, /p_tenant_id: tenantId/);
  assert.match(block, /p_branch_id: branchId/);
  assert.match(block, /p_actor_user_id: actor\.user\.id/);
});

test("staff cancellation decisions use the existing permission- and branch-scoped ERP action", () => {
  const start = edge.indexOf('if (action === "erp-cancel-order")');
  const end = edge.indexOf('if (action === "erp-materialize-order-cancellation-refund")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /actor\.profile\.permissions\.includes\("orders"\)/);
  assert.match(block, /actorCanAccessBranch/);
  assert.match(block, /p_expected_version\\s*:\\s*expectedVersion/);
  assert.match(block, /p_cancellation_request_id: requestId/);
});
