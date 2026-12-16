import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(
  new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url),
  "utf8",
);
const migration = await readFile(
  new URL("../../supabase/migrations/20261214133000_atomic_online_order_idempotency_forward.sql", import.meta.url),
  "utf8",
);
const page = await readFile(new URL("../../index.html", import.meta.url), "utf8");

test("public online checkout requires a 256-bit idempotency key", () => {
  assert.match(edge, /const idempotencyKey = safeText\(body\.idempotency_key, 64\)\.toLowerCase\(\)/);
  assert.match(edge, /trackingToken = idempotencyKey/);
  assert.match(edge, /idempotency_key_hash:\s*trackingHash/);
  assert.match(edge, /idempotency_request_fingerprint:\s*requestFingerprint/);
});

test("database serializes retries, rejects payload mismatch and preserves Owner pricing", () => {
  assert.match(migration, /pg_advisory_xact_lock\(hashtextextended\(v_idempotency_key_hash,\s*0\)\)/);
  assert.match(migration, /idempotency_key_payload_mismatch/);
  assert.match(migration, /return v_existing\.response \|\| jsonb_build_object\('idempotent_replay',\s*true\)/i);
  assert.match(migration, /insert into public\.online_order_idempotency/i);
  assert.match(migration, /v_branch\.business_day_cutoff/);
  assert.match(migration, /dlice_resolve_customer_product_price/);
  assert.match(migration, /price_snapshot/);
  assert.match(migration, /p_tracking_token_hash is distinct from v_idempotency_key_hash/i);
});

test("idempotency ledger is inaccessible to browser roles", () => {
  assert.match(migration, /ALTER TABLE public\.online_order_idempotency ENABLE ROW LEVEL SECURITY/i);
  assert.match(migration, /REVOKE ALL ON TABLE public\.online_order_idempotency FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /GRANT ALL ON TABLE public\.online_order_idempotency TO service_role/i);
});

test("browser persists one checkout key across retry and fails closed without session storage", () => {
  assert.match(page, /sessionStorage\.getItem\(ORDER_IDEMPOTENCY_STORAGE_KEY\)/);
  assert.match(page, /sessionStorage\.setItem\(ORDER_IDEMPOTENCY_STORAGE_KEY,key\)/);
  assert.match(page, /idempotency_key:pendingOrderIdempotencyKey/);
  assert.match(page, /sessionStorage\.removeItem\(ORDER_IDEMPOTENCY_STORAGE_KEY\)/);
  assert.match(page, /Browser tidak dapat menyimpan kunci checkout/);
});
