import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const activeAllocation = readFileSync(new URL("../../supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql", import.meta.url), "utf8");
const archiveRoot = "../../docs/migration-source-archive/20261130/";
const correctedAllocation = readFileSync(new URL(archiveRoot + "20261129133000_pos_single_cash_tender_allocation_corrected_candidate.sql", import.meta.url), "utf8");
const manualPayment = readFileSync(new URL(archiveRoot + "20261130121101_pos_hq_manual_payment_cross_tenant.sql", import.meta.url), "utf8");
const ownerAssignment = readFileSync(new URL(archiveRoot + "20261130121102_harden_owner_branch_assignment_json_boolean.sql", import.meta.url), "utf8");
const cashFinalize = readFileSync(new URL(archiveRoot + "20261130121103_pos_cash_tender_single_atomic_finalize.sql", import.meta.url), "utf8");
const receiptCandidate = readFileSync(new URL(archiveRoot + "20261129180000_pos_atomic_receipt_persistence.sql", import.meta.url), "utf8");
const retiredAlias = readFileSync(new URL(archiveRoot + "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql", import.meta.url), "utf8");
const disposition = readFileSync(new URL(archiveRoot + "POS_MIGRATION_SOURCE_DISPOSITION_20261228.md", import.meta.url), "utf8");
const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const retirement = readFileSync(new URL("../../supabase/functions/pos-midtrans-payment/retired.ts", import.meta.url), "utf8");

test("an applied POS migration is never rewritten under its existing version", () => {
  assert.notEqual(activeAllocation, correctedAllocation);
  assert.match(activeAllocation, /insert into public\.pos_sale_tenders/i);\n  assert.doesNotMatch(activeAllocation, /pos_record_tender_atomic/);
  assert.doesNotMatch(correctedAllocation, /insert into public\.pos_sale_tenders/i);\n  assert.match(correctedAllocation, /pos_record_tender_atomic/);
  assert.match(disposition, /Never rewrite an applied migration under the same version/);
});

test("unapproved HQ manual-payment and receipt candidates are preserved outside active migrations", () => {
  for (const source of [manualPayment, ownerAssignment, cashFinalize, receiptCandidate, retiredAlias]) {
    assert.ok(source.length > 100, "archived migration source must not be empty");
  }
  assert.match(manualPayment, /pos_submit_manual_payment_atomic/);
  assert.match(ownerAssignment, /platform_owner/);
  assert.match(cashFinalize, /pos_record_tender_atomic/);
  assert.match(disposition, /historical, unapproved candidates/);
  assert.match(disposition, /must not be moved back into/);
});

test("manual payment Edge actions remain blocked until the shared handler is hunk-merged", () => {
  assert.doesNotMatch(edge, /erp-submit-pos-manual-payment/);
  assert.doesNotMatch(edge, /erp-list-pos-manual-payments/);
  assert.doesNotMatch(edge, /erp-decide-pos-manual-payment/);
  assert.match(retirement, /410|410 Gone|POS_PAYMENT_METHOD_DISABLED|retired/i);
  assert.match(disposition, /No hosted migration apply/);
});
