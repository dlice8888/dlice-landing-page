import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(
  new URL("../../supabase/migrations/20261208141428_reseller_sales_order_aggregate.sql", import.meta.url),
  "utf8",
);

test("reseller outbound sales orders are distinct from supplier purchase orders", () => {
  assert.match(migration, /CREATE TABLE IF NOT EXISTS public\.reseller_sales_orders/i);
  assert.match(migration, /CREATE TABLE IF NOT EXISTS public\.reseller_sales_order_items/i);
  assert.doesNotMatch(migration, /ALTER TABLE public\.purchase_orders/i);
});

test("reseller order aggregate stores tenant, branch, lifecycle and immutable price provenance", () => {
  for (const table of [
    "reseller_sales_orders",
    "reseller_sales_order_items",
    "reseller_order_price_snapshots",
    "reseller_order_events",
    "reseller_order_approvals",
    "reseller_order_idempotency",
  ]) assert.match(migration, new RegExp("CREATE TABLE IF NOT EXISTS public\." + table, "i"));
  assert.match(migration, /seller_tenant_id uuid NOT NULL REFERENCES public\.tenants/i);
  assert.match(migration, /reseller_tenant_id uuid NOT NULL REFERENCES public\.tenants/i);
  assert.match(migration, /reseller_branch_id uuid NOT NULL REFERENCES public\.branches/i);
  assert.match(migration, /policy_id uuid NOT NULL REFERENCES public\.customer_price_policies/i);
  assert.match(migration, /policy_version integer NOT NULL/i);
  assert.match(migration, /UNIQUE\(order_item_id\)/i);
});

test("all reseller order tables deny direct anon and authenticated access", () => {
  assert.match(migration, /ENABLE ROW LEVEL SECURITY/i);
  assert.match(migration, /FORCE ROW LEVEL SECURITY/i);
  assert.match(migration, /FOR ALL TO anon, authenticated USING \(false\) WITH CHECK \(false\)/i);
  assert.match(migration, /REVOKE ALL ON TABLE public\.%I FROM PUBLIC, anon, authenticated/i);
});

test("order creation authenticates caller and checks reseller membership and assigned branch", () => {
  assert.match(migration, /p_actor_user_id uuid/i);
  assert.match(migration, /auth\.jwt\(\) ->> 'role'.*service_role/is);
  assert.match(migration, /tenant\.account_type = 'reseller'/i);
  assert.match(migration, /membership\.tenant_id = v_reseller_tenant_id/i);
  assert.match(migration, /assignment\.branch_id = p_reseller_branch_id/i);
  assert.match(migration, /membership\.role IN \('tenant_admin','tenant_owner'\)/i);
  assert.match(migration, /SELECT branch\.tenant_id, branch\.timezone INTO v_reseller_tenant_id, v_timezone/i);
});

test("H-2 cutoff is enforced using database time and branch IANA timezone", () => {
  assert.match(migration, /v_now timestamptz := statement_timestamp\(\)/i);
  assert.match(migration, /v_cutoff_date := p_fulfillment_date - 2/i);
  assert.match(migration, /v_now AT TIME ZONE v_timezone/i);
  assert.match(migration, /RESELLER_H2_CUTOFF_PASSED/i);
  assert.match(migration, /Asia\/Jakarta.*Asia\/Makassar.*Asia\/Jayapura/is);
});

test("order price is resolved on the server from active published catalog and central reseller tier", () => {
  assert.match(migration, /catalog\.mapping_status='approved'/i);
  assert.match(migration, /policy\.customer_type='reseller'/i);
  assert.match(migration, /policy\.scope='central'/i);
  assert.match(migration, /v_quantity >= policy\.min_quantity/i);
  assert.match(migration, /policy\.max_quantity IS NULL OR v_quantity <= policy\.max_quantity/i);
  assert.match(migration, /RESELLER_PRICE_TIER_NOT_FOUND/i);
  assert.doesNotMatch(migration, /p_unit_price_idr|client_unit_price/i);
});

test("reseller pricing is quantity-tier only, with no reseller-level pricing dimension", () => {
  assert.match(migration, /policy\.customer_type='reseller'/i);
  assert.match(migration, /v_quantity >= policy\.min_quantity/i);
  assert.match(migration, /policy\.max_quantity IS NULL OR v_quantity <= policy\.max_quantity/i);
  assert.match(migration, /unit_price_idr bigint NOT NULL/i);
  assert.doesNotMatch(migration, /reseller_level|reseller_tier|customer_level|membership_level/i);
  assert.doesNotMatch(migration, /p_reseller_level|p_customer_level/i);
});

test("each reseller product line resolves its tier using that product line quantity", () => {
  assert.match(migration, /v_quantity := \(v_item->>'quantity'\)::integer/i);
  assert.match(migration, /policy\.product_id=v_product_id/i);
  assert.match(migration, /v_quantity >= policy\.min_quantity/i);
  assert.ok(migration.includes("v_line_total := v_policy.unit_price_idr * v_quantity"));
});

test("creation is atomic, idempotent, and writes timeline and price snapshots", () => {
  assert.match(migration, /pg_advisory_xact_lock/i);
  assert.match(migration, /RESELLER_ORDER_IDEMPOTENCY_MISMATCH/i);
  assert.match(migration, /INSERT INTO public\.reseller_order_price_snapshots/i);
  assert.match(migration, /INSERT INTO public\.reseller_order_events/i);
  assert.match(migration, /INSERT INTO public\.reseller_order_idempotency/i);
  assert.match(migration, /CREATE TRIGGER reseller_order_items_immutable/i);
  assert.match(migration, /CREATE TRIGGER reseller_order_price_snapshots_immutable/i);
  assert.match(migration, /CREATE TRIGGER reseller_order_events_immutable/i);
  assert.match(migration, /RESELLER_ORDER_EVIDENCE_IMMUTABLE/i);
  assert.match(migration, /A retry of a previously accepted order[\s\S]*?RESELLER_H2_CUTOFF_PASSED/i);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.dlice_list_reseller_order_catalog/i);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.dlice_list_reseller_sales_orders/i);
});

test("immutable evidence trigger helper is not a callable API", () => {
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.dlice_reject_reseller_evidence_mutation\(\)[\s\S]*FROM PUBLIC, anon, authenticated, service_role/i);
});
 
test("RPC is executable only by the trusted service-role Edge Function", () => {
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.dlice_create_reseller_sales_order\(uuid,uuid,date,jsonb,text,text\)[\s\S]*FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.dlice_create_reseller_sales_order\(uuid,uuid,date,jsonb,text,text\)[\s\S]*TO service_role/i);
});
