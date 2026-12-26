import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../../supabase/migrations/20261223160000_reseller_payment_lifecycle_settlement_finance.sql", import.meta.url), "utf8");

test("reseller payment lifecycle has a dedicated ledger and does not depend on synthetic standard orders", () => {
  assert.match(migration, /CREATE TABLE public\.reseller_order_payment_records/);
  assert.match(migration, /FOREIGN KEY \(reseller_order_id, seller_tenant_id, reseller_tenant_id, reseller_branch_id\)/);
  assert.match(migration, /FOREIGN KEY \(reseller_branch_id, reseller_tenant_id\)/);
  assert.match(migration, /proof_storage_path text NOT NULL/);
  assert.match(migration, /idempotency_key text NOT NULL/);
  assert.doesNotMatch(migration, /INSERT INTO public\.orders|INSERT INTO public\.payment_records/);
});

test("settlement item supports exactly one of standard payment, POS sale, or reseller payment", () => {
  assert.match(migration, /ADD COLUMN reseller_order_payment_id uuid/);
  assert.match(migration, /num_nonnulls\(payment_record_id, pos_sale_id, reseller_order_payment_id\) = 1/);
  assert.match(migration, /payment_settlement_items_reseller_payment_once_unique/);
  assert.match(migration, /FOREIGN KEY \(reseller_order_payment_id, reseller_payment_seller_tenant_id\)/);
  assert.match(migration, /FOREIGN KEY \(settlement_id, reseller_payment_seller_tenant_id\)/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.reseller_reconcile_settlement_atomic/);
  assert.match(migration, /RESELLER_PAYMENT_NOT_VERIFIED_OR_AMOUNT_MISMATCH/);
  assert.match(migration, /RESELLER_SETTLEMENT_GROSS_OR_ORDER_TOTAL_MISMATCH/);
});

test("reseller Finance mapping is tenant-scoped and explicitly approved; no account defaults are invented", () => {
  assert.match(migration, /CREATE TABLE public\.reseller_finance_account_mappings/);
  assert.match(migration, /FOREIGN KEY \(tenant_id, account_id\)/);
  assert.match(migration, /approved_by uuid NOT NULL/);
  assert.ok(migration.includes("'tenant_owner','tenant_admin','finance'"));
  assert.doesNotMatch(migration, /INSERT INTO public\.finance_chart_of_accounts/);
});

test("receipt snapshots are versioned, hashed, and immutable", () => {
  assert.match(migration, /CREATE TABLE public\.reseller_order_receipts/);
  assert.match(migration, /snapshot_sha256 text NOT NULL/);
  assert.match(migration, /UNIQUE \(reseller_order_id, receipt_version\)/);
  assert.match(migration, /FOREIGN KEY \(reseller_order_id, seller_tenant_id\)/);
  assert.match(migration, /FOREIGN KEY \(settlement_id, seller_tenant_id\)/);
  assert.match(migration, /RESELLER_RECEIPT_SNAPSHOT_IMMUTABLE/);
});

test("new reseller lifecycle tables deny direct anon and authenticated access", () => {
  assert.match(migration, /ENABLE ROW LEVEL SECURITY/);
  assert.match(migration, /FORCE ROW LEVEL SECURITY/);
  assert.match(migration, /USING \(false\) WITH CHECK \(false\)/);
});
test("reseller payment decision is atomic, SoD-controlled, tenant-scoped and separate from settlement", () => {
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.reseller_decide_order_payment_atomic/);
  assert.match(migration, /RESELLER_PAYMENT_SELF_APPROVAL_DENIED/);
  assert.match(migration, /raw_app_meta_data->'platform_owner'='true'::jsonb/);
  assert.match(migration, /v_order\.order_status NOT IN \('submitted','accepted'\)/);
  assert.match(migration, /v_order\.approval_status NOT IN \('approved','not_required'\)/);
  assert.match(migration, /RESELLER_ORDER_NOT_PAYABLE_OR_AMOUNT_MISMATCH/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.reseller_decide_order_payment_atomic/);
});

test("reseller Finance journals require an open fiscal period and client grants are revoked", () => {
  assert.match(migration, /RESELLER_FISCAL_PERIOD_NOT_OPEN/);
  assert.match(migration, /fiscal_period_id,branch_id,source_type,source_id/);
  assert.match(migration, /REVOKE ALL ON TABLE public\.reseller_order_payment_records FROM anon, authenticated/);
  assert.match(migration, /REVOKE ALL ON TABLE public\.reseller_finance_account_mappings FROM anon, authenticated/);
  assert.match(migration, /REVOKE ALL ON TABLE public\.reseller_order_receipts FROM anon, authenticated/);
});

test("reseller settlement net receipt must be positive before Finance journal posting", () => {
  assert.match(migration, /v_settlement\.net_amount_idr <= 0/);
  assert.match(migration, /RESELLER_FISCAL_PERIOD_NOT_OPEN/);
});


test("reseller revenue recognition fails closed until trusted branch-scoped POD is implemented", () => {
  assert.match(migration, /RESELLER_FULFILLMENT_RECOGNITION_BLOCKED_UNTRUSTED_EVIDENCE/);
  assert.ok(migration.includes("REVOKE ALL ON FUNCTION public.reseller_recognize_order_fulfillment_atomic"));
  assert.ok(!migration.includes("GRANT EXECUTE ON FUNCTION public.reseller_recognize_order_fulfillment_atomic"));
  assert.match(migration, /RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED/);
});
