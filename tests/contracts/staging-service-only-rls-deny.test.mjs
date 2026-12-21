import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  new URL("../../supabase/migrations/20261221190000_explicit_deny_client_rls_for_service_only_tables.sql", import.meta.url),
  "utf8",
);

const expected = [
  ["products", "products_deny_client_roles"],
  ["online_order_idempotency", "online_order_idempotency_deny_client_roles"],
  ["procurement_purchase_order_approval_policies", "procurement_purchase_order_approval_policies_deny_client_roles"],
  ["procurement_purchase_order_transitions", "procurement_purchase_order_transitions_deny_client_roles"],
];

test("service-only RLS tables have explicit restrictive deny policies for browser roles", () => {
  for (const [table, policy] of expected) {
    assert.match(migration, new RegExp("CREATE POLICY " + policy + "\\s+ON public\\." + table));
    assert.match(migration, /AS RESTRICTIVE/);
    assert.match(migration, /FOR ALL\s+TO anon, authenticated/);
    assert.match(migration, /USING \(false\)\s+WITH CHECK \(false\)/);
  }
});

test("migration does not grant browser or service-role privileges", () => {
  assert.doesNotMatch(migration, /^\\s*GRANT\\s/im);
  assert.doesNotMatch(migration, /^\\s*ALTER\\s+TABLE\\s/im);
  assert.match(migration, /service_role and postgres are deliberately excluded/);
});
