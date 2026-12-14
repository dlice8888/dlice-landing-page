import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createSupabaseOrderWorkflowAdapter } from "../../src/supabase-order-workflow-adapter.mjs";

const migration = await readFile(new URL("../../supabase/migrations/20261214120000_order_queue_stable_keyset_cursor.sql", import.meta.url), "utf8");

test("queue keyset cursor uses timestamp plus source id to avoid ties being skipped", () => {
  assert.match(migration, /p_cursor_created_at timestamptz/);
  assert.match(migration, /p_cursor_source_id uuid/);
  assert.match(migration, /q\.created_at<p_cursor_created_at/);
  assert.match(migration, /q\.created_at=p_cursor_created_at and q\.source_id<p_cursor_source_id/);
  assert.match(migration, /order by q\.created_at desc,q\.source_id desc/);
  assert.match(migration, /ORDER_QUEUE_CURSOR_INVALID/);
});

test("queue cursor requires both values and forwards exact keyset arguments", async () => {
  const calls = [];
  const adapter = createSupabaseOrderWorkflowAdapter({
    rpc: async (name, args) => {
      calls.push({ name, args });
      return { data: { rows: [], nextCursor: null }, error: null };
    },
  });
  await assert.rejects(
    adapter.listUnifiedOrderQueueAtomically({
      tenantId: "tenant-1", actorId: "actor-1", cursor: { createdAt: "2026-12-14T10:00:00Z" },
    }),
    { code: "ORDER_QUEUE_CURSOR_INVALID" },
  );
  await adapter.listUnifiedOrderQueueAtomically({
    tenantId: "tenant-1",
    actorId: "actor-1",
    cursor: { createdAt: "2026-12-14T10:00:00Z", sourceId: "00000000-0000-4000-8000-000000000001" },
    limit: 25,
  });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].name, "list_unified_order_queue");
  assert.equal(calls[0].args.p_cursor_created_at, "2026-12-14T10:00:00Z");
  assert.equal(calls[0].args.p_cursor_source_id, "00000000-0000-4000-8000-000000000001");
  assert.equal(calls[0].args.p_limit, 25);
});
