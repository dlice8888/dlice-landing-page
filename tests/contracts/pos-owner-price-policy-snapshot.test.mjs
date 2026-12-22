import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../../supabase/migrations/20261219190557_pos_owner_price_policy_snapshot.sql", import.meta.url), "utf8");

test("POS sale pricing is resolved server-side and never falls back to legacy product price", () => {
  assert.match(migration, /dlice_resolve_customer_product_price/);
  assert.match(migration, /v_branch\.tenant_id/);
  assert.match(migration, /'standard'/);
  assert.doesNotMatch(migration, /v_product\.unit_price_idr/);
  assert.doesNotMatch(migration, /p\.unit_price_idr/);
  assert.match(migration, /p_payment_method, 'pending'/, "POS sales must remain pending until the verified tender/payment path finalizes them");
});

test("POS item stores immutable policy identity, scope, effective time and price snapshot", () => {
  for (const token of [
    "price_policy_id uuid",
    "price_policy_version integer",
    "price_customer_type text",
    "price_scope text",
    "price_effective_from timestamptz",
    "price_resolved_at timestamptz",
    "price_snapshot jsonb",
    "POS_PRICE_SNAPSHOT_IMMUTABLE",
  ]) assert.ok(migration.includes(token), "missing POS price snapshot token: " + token);
  assert.match(migration, /ON DELETE RESTRICT/);
  assert.match(migration, /pos_sale_items_price_snapshot_complete/);
});

test("POS receipt embeds the same price snapshot used by the sale", () => {
  assert.match(migration, /'price_snapshot', price_snapshot/);
  assert.match(migration, /public\.erp_get_pos_receipt/);
});

test("POS price resolution is service-role-only and fails closed without a policy", () => {
  assert.match(migration, /POS_SERVICE_ROLE_REQUIRED/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.erp_create_pos_sale/);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.erp_create_pos_sale[\s\S]*TO service_role/);
});
