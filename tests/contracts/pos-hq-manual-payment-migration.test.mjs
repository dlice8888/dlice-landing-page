import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const archive = "../../docs/migration-source-archive/20261130/";
const activeAllocation = readFileSync(new URL("../../supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql", import.meta.url), "utf8");
const correctedAllocation = readFileSync(new URL(archive + "20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql", import.meta.url), "utf8");
const receiptCandidate = readFileSync(new URL(archive + "20261129180000_pos_atomic_receipt_persistence.sql", import.meta.url), "utf8");
const manualPayment = readFileSync(new URL(archive + "20261130121101_pos_hq_manual_payment_cross_tenant.sql", import.meta.url), "utf8");
const cashFinalize = readFileSync(new URL(archive + "20261130121103_pos_cash_tender_single_atomic_finalize.sql", import.meta.url), "utf8");
const retiredAlias = readFileSync(new URL(archive + "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql", import.meta.url), "utf8");
const disposition = readFileSync(new URL(archive + "POS_MIGRATION_SOURCE_DISPOSITION_20261227.md", import.meta.url), "utf8");
const policy = readFileSync(new URL("../../src/pos-payment-policy.mjs", import.meta.url), "utf8");
const adapter = readFileSync(new URL("../../src/supabase-pos-workflow-adapter.mjs", import.meta.url), "utf8");
const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("unapproved HQ manual-payment and receipt migrations are preserved but not executable", () => {
  for (const path of [
    "../../supabase/migrations/20261129180000_pos_atomic_receipt_persistence.sql",
    "../../supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql",
    "../../supabase/migrations/20261130121103_pos_cash_tender_single_atomic_finalize.sql",
  ]) assert.equal(existsSync(new URL(path, import.meta.url)), false, path + " must remain archived");
  for (const source of [receiptCandidate, manualPayment, cashFinalize, retiredAlias]) assert.ok(source.length > 100);
  assert.match(disposition, /No archived file is applied or executed/);
  assert.match(disposition, /not part of the active 182-version baseline/);
});

test("current cashier policy remains cash-only for Standard and manual payment remains Reseller-only", () => {
  assert.match(policy, /POS_MANUAL_PAYMENT_RESELLER_ONLY/);
  assert.match(policy, /accountType !== "reseller"/);
  assert.match(adapter, /if\(i\.paymentMethod!=="cash"\)/);
  assert.match(adapter, /POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED/);
  assert.match(edge, /pos_resolve_tenant_account_type/);
});

test("manual payment Edge actions are not exposed before their approval and receipt workflow is certified", () => {
  for (const action of ["erp-submit-pos-manual-payment", "erp-list-pos-manual-payments", "erp-decide-pos-manual-payment"]) {
    assert.doesNotMatch(edge, new RegExp(action));
  }
});

test("the already-applied cash allocation migration is immutable and candidate replacement stays archived", () => {
  assert.match(activeAllocation, /pos_record_tender_atomic/);
  assert.notEqual(activeAllocation, correctedAllocation);
  assert.match(disposition, /restored byte-for-byte from the Staging source baseline/);
});
