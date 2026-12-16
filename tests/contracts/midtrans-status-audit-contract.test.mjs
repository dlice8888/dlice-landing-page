import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile("supabase/functions/midtrans-status-audit/index.ts", "utf8");

test("Midtrans status audit has no hard-coded transaction identifiers", () => {
  assert.doesNotMatch(source, /["']DLC-[a-f0-9]{32}["']/i);
  assert.match(source, /const MAX_ORDER_IDS = 18/);
  assert.match(source, /const ORDER_ID_PATTERN = \/\^DLC-\[a-f0-9\]\{32\}\$\/i/);
});

test("status audit accepts only a bounded, unique, validated order-id list", () => {
  assert.match(source, /const parseOrderIds = \(value: unknown\)/);
  assert.match(source, /value\.length < 1 \|\| value\.length > MAX_ORDER_IDS/);
  assert.match(source, /ORDER_ID_PATTERN\.test\(id\)/);
  assert.match(source, /new Set\(ids\)\.size !== ids\.length/);
  assert.match(source, /body\.order_ids/);
  assert.match(source, /READ_ONLY_MIDTRANS_STATUS_LOOKUP/);
});

test("status lookup remains sandbox-only, Platform-Owner-only and read-only", () => {
  assert.match(source, /MIDTRANS_ENV !== "sandbox"/);
  assert.match(source, /userData\.user\.app_metadata\?\.platform_owner !== true/);
  assert.match(source, /https:\/\/api\.sandbox\.midtrans\.com\/v2\//);
  assert.match(source, /method: "GET"/);
  assert.doesNotMatch(source, /\.from\s*\(|\.rpc\s*\(|\.insert\s*\(|\.update\s*\(|\.delete\s*\(|\.upsert\s*\(/);
});

test("status audit does not expose the raw Midtrans response or provider credentials", () => {
  assert.match(source, /MIDTRANS_SERVER_KEY = Deno\.env\.get\("MIDTRANS_SERVER_KEY"\)/);
  assert.match(source, /Cache-Control/);
  assert.match(source, /row\.diagnostic/);
  assert.doesNotMatch(source, /console\.(log|error)\s*\(/);
});
