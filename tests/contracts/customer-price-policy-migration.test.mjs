import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../../supabase/migrations/20261208141147_customer_price_policy_quantity_tiers.sql", import.meta.url), "utf8");

test("customer price policy migration keeps retail and reseller tiers tenant scoped", () => {
  assert.match(migration, /seller_tenant_id uuid NOT NULL REFERENCES public\.tenants/);
  assert.match(migration, /customer_type text NOT NULL CHECK \(customer_type IN \('standard', 'reseller'\)\)/);
  assert.match(migration, /min_quantity integer NOT NULL/);
  assert.match(migration, /max_quantity integer NULL/);
  assert.match(migration, /unit_price_idr bigint NOT NULL/);
  assert.match(migration, /effective_from timestamptz NOT NULL/);
  assert.match(migration, /effective_to timestamptz NULL/);
  assert.match(migration, /UNIQUE \(seller_tenant_id, idempotency_key\)/);
});

test("only active platform Owner may mutate customer pricing", () => {
  assert.match(migration, /profile\.role\s*=\s*'owner'/);
  assert.match(migration, /profile\.is_active IS TRUE/);
  assert.match(migration, /raw_app_meta_data -> 'platform_owner' = 'true'::jsonb/);
  assert.match(migration, /CUSTOMER_PRICE_SERVICE_ROLE_REQUIRED/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.dlice_set_customer_price_tier/);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.dlice_set_customer_price_tier[\s\S]*TO service_role/);
});

test("price tiers enforce quantity boundaries, effective dates and idempotent replay", () => {
  assert.match(migration, /CUSTOMER_PRICE_TIER_OR_EFFECTIVE_RANGE_OVERLAP/);
  assert.match(migration, /CUSTOMER_PRICE_IDEMPOTENCY_MISMATCH/);
  assert.match(migration, /CUSTOMER_PRICE_PRODUCT_NOT_PUBLISHED/);
  assert.match(migration, /customer_price_policies_deny_client/);
  assert.match(migration, /ENABLE ROW LEVEL SECURITY/);
  assert.match(migration, /FORCE ROW LEVEL SECURITY/);
});

test("server-side resolver applies branch then regional then central precedence", () => {
  assert.match(migration, /dlice_resolve_customer_product_price/);
  assert.match(migration, /CASE policy\.scope WHEN 'branch' THEN 1 WHEN 'regional' THEN 2 ELSE 3 END/);
  assert.match(migration, /CUSTOMER_PRICE_POLICY_NOT_FOUND/);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.dlice_resolve_customer_product_price[\s\S]*TO service_role/);
});

test("pricing migration does not enable public tenant routing or alter production controls", () => {
  assert.doesNotMatch(migration, /TENANT_ISOLATION_RELEASED\s*=\s*true/i);
  assert.doesNotMatch(migration, /PUBLIC_TENANT_ROUTING_RELEASED\s*=\s*true/i);
  assert.doesNotMatch(migration, /ALTER ROLE|UPDATE auth\.users|DROP TABLE|TRUNCATE|DELETE FROM auth\\.users/i);
});
