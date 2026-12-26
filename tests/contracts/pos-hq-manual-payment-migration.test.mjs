import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const archiveRoot = "../../docs/migration-source-archive/20261130/";
const activeAllocation = readFileSync(new URL("../../supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql", import.meta.url), "utf8");
const correctedAllocation = readFileSync(new URL(archiveRoot + "20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql", import.meta.url), "utf8");
const activeReceipt = readFileSync(new URL("../../supabase/migrations/20261129180000_pos_atomic_receipt_persistence.sql", import.meta.url), "utf8");
const archivedReceipt = readFileSync(new URL(archiveRoot + "20261129180000_pos_atomic_receipt_persistence.sql", import.meta.url), "utf8");
const activeManualPayment = readFileSync(new URL("../../supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql", import.meta.url), "utf8");
const archivedManualPayment = readFileSync(new URL(archiveRoot + "20261130121101_pos_hq_manual_payment_cross_tenant.sql", import.meta.url), "utf8");
const activeCashFinalize = readFileSync(new URL("../../supabase/migrations/20261130121103_pos_cash_tender_single_atomic_finalize.sql", import.meta.url), "utf8");
const archivedCashFinalize = readFileSync(new URL(archiveRoot + "20261130121103_pos_cash_tender_single_atomic_finalize.sql", import.meta.url), "utf8");
const retiredAlias = readFileSync(new URL(archiveRoot + "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql", import.meta.url), "utf8");
const disposition = readFileSync(new URL(archiveRoot + "POS_MIGRATION_SOURCE_DISPOSITION_20261227.md", import.meta.url), "utf8");
const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const retiredIndex = readFileSync(new URL("../../supabase/functions/pos-midtrans-payment/index.ts", import.meta.url), "utf8");
const retiredHandler = readFileSync(new URL("../../supabase/functions/pos-midtrans-payment/retired.ts", import.meta.url), "utf8");

test("an applied POS migration is never rewritten under its existing version", () => {
  assert.notEqual(activeAllocation, correctedAllocation);
  assert.ok(activeAllocation.toLowerCase().includes("insert into public.pos_sale_tenders"));
  assert.ok(activeAllocation.toLowerCase().includes("grant execute on function public.erp_create_pos_sale_idempotent"));
});

test("active POS forward migrations match their preserved provenance byte-for-byte", () => {
  assert.equal(activeReceipt, archivedReceipt);
  assert.equal(activeManualPayment, archivedManualPayment);
  assert.equal(activeCashFinalize, archivedCashFinalize);
  assert.ok(activeManualPayment.includes("pos_submit_manual_payment_atomic"));
  assert.ok(activeCashFinalize.includes("pos_record_tender_atomic"));
  assert.ok(disposition.includes("active forward migration"));
  assert.ok(disposition.includes("No archived file is applied or executed"));
  assert.ok(retiredAlias.length > 100);
});

test("legacy POS Midtrans creation endpoint is retired and manual-payment Edge actions stay closed", () => {
  assert.ok(retiredIndex.includes("retiredResponse"));
  assert.ok(retiredHandler.includes("410"));
  assert.ok(!edge.includes("erp-submit-pos-manual-payment"));
  assert.ok(!edge.includes("erp-list-pos-manual-payments"));
  assert.ok(!edge.includes("erp-decide-pos-manual-payment"));
});
