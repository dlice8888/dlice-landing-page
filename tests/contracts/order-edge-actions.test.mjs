import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("Order queue endpoint authenticates actor and calls the stable keyset RPC", () => {
  const start = edge.indexOf('if (action === "list-order-queue")');
  const end = edge.indexOf('if (action === "get-order-timeline")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /const actor = await getAdmin\(req\)/);
  assert.match(block, /p_actor_user_id: actor\.user\.id/);
  assert.match(block, /p_cursor_created_at: cursorCreatedAt/);
  assert.match(block, /p_cursor_source_id: cursorSourceId/);
  assert.match(block, /ORDER_QUEUE|Antrean pesanan/);
  assert.match(block, /limit > 200/);
});

test("Order timeline endpoint is actor and tenant-branch scoped", () => {
  const start = edge.indexOf('if (action === "get-order-timeline")');
  const end = edge.indexOf('if (action === "staff-order-cancellation-decision")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /const actor = await getAdmin\(req\)/);
  assert.match(block, /admin\.rpc\("list_order_timeline"/);
  assert.match(block, /p_tenant_id: tenantId/);
  assert.match(block, /p_branch_id: branchId/);
  assert.match(block, /p_actor_user_id: actor\.user\.id/);
});

test("staff cancellation decision requires authenticated actor, request ID and optimistic version", () => {
  const start = edge.indexOf('if (action === "staff-order-cancellation-decision")');
  const end = edge.indexOf('if (action === "request-order-cancellation")', start);
  assert.ok(start >= 0 && end > start);
  const block = edge.slice(start, end);
  assert.match(block, /const actor = await getAdmin\(req\)/);
  assert.match(block, /p_action: decision/);
  assert.match(block, /p_expected_version: expectedVersion/);
  assert.match(block, /p_cancellation_request_id: requestId/);
  assert.match(block, /p_tracking_token: null/);
});
