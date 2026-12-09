import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const root = new URL("../../", import.meta.url);
const migration = await readFile(new URL("supabase/migrations/20261208150000_delivery_proof_private_bucket.sql", root), "utf8");
const pgTap = await readFile(new URL("supabase/tests/delivery_proof_private_bucket.test.sql", root), "utf8");
const edge = await readFile(new URL("supabase/functions/dlice-orders/index.ts", root), "utf8");

test("delivery proof storage is private, bounded, and MIME-aligned with the handler", () => {
  assert.match(migration, /'delivery-proof'/);
  assert.match(migration, /public\s*=\s*false/);
  assert.match(migration, /values\s*\([\s\S]*'delivery-proof',[\s\S]*false,[\s\S]*5242880/);
  assert.match(migration, /5242880/);
  for (const mime of ["image/jpeg", "image/png", "image/webp"]) {
    assert.ok(migration.includes(mime), "migration must allow " + mime);
    assert.ok(edge.includes('"' + mime + '"'), "handler must validate " + mime);
  }
  assert.match(edge, /storage\.from\("delivery-proof"\)\.upload/);
  assert.match(edge, /bucket_id:"delivery-proof"/);
  assert.match(edge, /branchAccess\(dispatch\.branch_id\)/);
});

test("pgTAP verifies bucket existence, privacy, size, and allowed MIME types", () => {
  assert.match(pgTap, /select plan\(5\)/);
  assert.match(pgTap, /delivery proof bucket is private/);
  assert.match(pgTap, /five MiB upload limit/);
  assert.match(pgTap, /handler-supported image formats/);
  assert.match(pgTap, /Storage object RLS remains enabled/);
});
