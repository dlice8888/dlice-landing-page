import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createSupabasePosWorkflowAdapter } from "../../src/supabase-pos-workflow-adapter.mjs";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
function fakeDb() {
  const calls = [];
  return {
    calls,
    from(table) {
      return {
        select() { return this; },
        eq() { return this; },
        maybeSingle: async () => table === "branches" ? { data: { id: "b1" }, error: null } : { data: null, error: null },
      };
    },
    async rpc(name, args) { calls.push({ name, args }); return { data: { ok: true }, error: null }; },
  };
}
const base = { tenantId: "t1", branchId: "b1", actorId: "cashier-1", shiftId: "shift-1",
  idempotencyKey: "cashier-manual-1", items: [{ slug: "es-buah", quantity: "1", modifiers: [], substitutions: [] }],
  paymentMethod: "bank_transfer", discountIdr: 0 };

test("POS manual bank/QRIS checkout remains blocked until the approved HQ workflow is integrated", async () => {
  for (const method of ["bank_transfer", "qris", "midtrans"]) {
    const db = fakeDb();
    const adapter = createSupabasePosWorkflowAdapter(db);
    await assert.rejects(
      () => adapter.checkoutPosCartAtomically({ ...base, paymentMethod: method }),
      { code: "POS_PAYMENT_PROVIDER_VERIFICATION_REQUIRED" },
    );
    assert.equal(db.calls.length, 0, "no sale or tender RPC may be called for an unverified method");
  }
});

test("manual tender recording requires approved HQ metadata", () => {
  const adapter = createSupabasePosWorkflowAdapter(fakeDb());
  assert.throws(
    () => adapter.recordTenderAtomically({ ...base, saleId: "sale-1", amountIdr: 125000 }),
    { code: "POS_MANUAL_PAYMENT_APPROVAL_REQUIRED" },
  );
});

test("manual payment decision rejects unsupported states", () => {
  const adapter = createSupabasePosWorkflowAdapter(fakeDb());
  assert.throws(
    () => adapter.decideManualPaymentAtomically({ tenantId: "t1", branchId: "b1", actorId: "hq-1",
      submissionId: "submission-1", decision: "paid", reason: "invalid decision" }),
    { code: "POS_MANUAL_PAYMENT_DECISION_INVALID" },
  );
});

test("Edge does not expose manual POS payment actions while candidate migrations remain archived", () => {
  assert.doesNotMatch(edge, /erp-submit-pos-manual-payment/);
  assert.doesNotMatch(edge, /erp-list-pos-manual-payments/);
  assert.doesNotMatch(edge, /erp-decide-pos-manual-payment/);
});
