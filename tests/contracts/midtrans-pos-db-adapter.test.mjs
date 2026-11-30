import test from "node:test";
import assert from "node:assert/strict";
import { createSupabasePosWorkflowAdapter } from "../../src/supabase-pos-workflow-adapter.mjs";

const base = {
  tenantId: "tenant-qa-a",
  branchId: "branch-qa-a",
  actorId: "actor-qa-a",
  saleId: "sale-qa-a",
  idempotencyKey: "midtrans-idem-0001",
};

function mockClient({ error = null } = {}) {
  const calls = [];
  return {
    calls,
    rpc: async (name, args) => {
      calls.push({ name, args });
      if (error) return { data: null, error };
      if (name === "pos_request_refund_atomic") return {
        data: { refundId: "refund-1", approvalId: "approval-1", approvalVersion: 1,
          tenantId: args.p_tenant_id, branchId: args.p_branch_id, status: "requested", idempotentReplay: false }, error: null,
      };
      if (name === "pos_decide_refund_atomic") return {
        data: { refundId: args.p_refund_id, approvalId: "approval-1", tenantId: args.p_tenant_id,
          branchId: args.p_branch_id, status: "approved" }, error: null,
      };
      return { data: { ok: true }, error: null };
    },
    from: (table) => ({ select() { return this; }, eq() { return this; },
      maybeSingle: async () => table === "executive_approval_requests"
        ? ({ data: { version: 2 }, error: null }) : ({ data: null, error: null }) }),

  };
}

test("Midtrans payment/refund/settlement adapter maps all eight atomic RPC contracts", async () => {
  const client = mockClient();
  const adapter = createSupabasePosWorkflowAdapter(client, {
    verifyProviderSignature: async () => ({ valid: true }),
  });

  await adapter.createPaymentIntentAtomically({
    ...base, paymentMethod: "midtrans", providerId: "midtrans",
  });
  await adapter.recordTenderAtomically({
    ...base, paymentMethod: "cash", amountIdr: 125000, reference: "CASH-1",
  });
  await adapter.applyVerifiedProviderEventAtomically({
    ...base, providerId: "midtrans", eventId: "midtrans-txn-1:settlement",
    timestamp: "2026-11-29T10:00:00Z", signatureVerified: true,
    payloadHash: "a".repeat(64), amountIdr: 125000,
    providerOrderId: "DLC-ORDER-1", providerTransactionId: "midtrans-txn-1",
    transactionStatus: "settlement", statusCode: "200", fraudStatus: "accept",
  });
  await adapter.reconcileSettlementAtomically({
    tenantId: base.tenantId, actorId: base.actorId, settlementId: "settlement-1",
    items: [{ pos_sale_id: base.saleId, amount_idr: 125000 }],
  });
  await adapter.requestRefundAtomically({
    ...base, amountIdr: 25000, reason: "customer request",
    items: [{ sale_item_id: "11111111-1111-4111-8111-111111111111", quantity: 1, amount_idr: 25000 }],
  });
  await adapter.decideRefundAtomically({
    tenantId: base.tenantId, branchId: base.branchId, actorId: base.actorId,
    refundId: "refund-1", decision: "approved", reason: "verified",
    expectedVersion: 1,
  });
  await adapter.processRefundAndCompensationsAtomically({
    tenantId: base.tenantId, branchId: base.branchId, actorId: base.actorId,
    refundId: "refund-1", idempotencyKey: "refund-idem-0001",
    providerReference: "MIDTRANS-REFUND-1",
  });
  await adapter.voidUnpaidSaleAtomically({
    ...base, reason: "payment expired",
  });

  assert.deepEqual(client.calls.map((call) => call.name), [
    "pos_create_payment_intent_atomic",
    "pos_record_tender_atomic",
    "pos_apply_provider_event_atomic",
    "pos_reconcile_settlement_atomic",
    "pos_request_refund_atomic",
    "pos_decide_refund_atomic",
    "pos_process_refund_atomic",
    "pos_void_sale_atomic",
  ]);
  assert.equal(client.calls[0].args.p_provider_id, "midtrans");
  assert.equal(client.calls[1].args.p_provider_event_id, null);
  assert.equal(client.calls[2].args.p_signature_verified, true);
  assert.equal(client.calls[2].args.p_provider_order_id, "DLC-ORDER-1");
  assert.equal(client.calls[2].args.p_provider_transaction_id, "midtrans-txn-1");
  assert.equal(client.calls[2].args.p_timestamp, "2026-11-29T10:00:00Z");
  assert.deepEqual(client.calls[3].args.p_items, [{ pos_sale_id: base.saleId, amount_idr: 125000 }]);
  assert.equal(client.calls[4].args.p_sale_id, base.saleId);
  assert.deepEqual(client.calls[4].args.p_items, [{ sale_item_id: "11111111-1111-4111-8111-111111111111", quantity: 1, amount_idr: 25000 }]);
});

test("database RPC errors are propagated and never reported as successful payment work", async () => {
  const client = mockClient({ error: { code: "42883", message: "function does not exist" } });
  const adapter = createSupabasePosWorkflowAdapter(client);
  await assert.rejects(
    () => adapter.createPaymentIntentAtomically({
      ...base, paymentMethod: "midtrans", providerId: "midtrans",
    }),
    (error) => error.code === "42883" && /does not exist/.test(error.message),
  );
});

test("provider signature verification fails closed when no verifier is configured", async () => {
  const adapter = createSupabasePosWorkflowAdapter(mockClient());
  await assert.rejects(
    () => adapter.verifyProviderSignature({ notification: {} }),
    { code: "POS_PROVIDER_VERIFIER_REQUIRED" },
  );
});
