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
      if (name === "erp_create_refund_request_atomic") return {
        data: { refund: { id: "refund-1", status: "requested", amount_idr: 25000 },
          remainingRefundableIdr: 100000, idempotentReplay: false }, error: null,
      };
      return { data: { ok: true }, error: null };
    },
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
    ...base, paymentMethod: "midtrans", amountIdr: 125000,
    verifiedProviderEventId: "midtrans-txn-1", reference: "MIDTRANS-1",
  });
  await adapter.applyVerifiedProviderEventAtomically({
    ...base, providerId: "midtrans", eventId: "midtrans-event-1",
    timestamp: "2026-11-29T10:00:00Z", signatureVerified: true,
    payloadHash: "a".repeat(64), amountIdr: 125000,
  });
  await adapter.reconcileSettlementAtomically({
    tenantId: base.tenantId, actorId: base.actorId, settlementId: "settlement-1",
  });
  await adapter.requestRefundAtomically({
    ...base, amountIdr: 25000, reason: "customer request", items: [],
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
    "erp_create_refund_request_atomic",
    "pos_decide_refund_atomic",
    "pos_process_refund_atomic",
    "pos_void_sale_atomic",
  ]);
  assert.equal(client.calls[0].args.p_provider_id, "midtrans");
  assert.equal(client.calls[2].args.p_signature_verified, true);
  assert.equal(client.calls[3].args.p_settlement_id, "settlement-1");
  assert.equal(client.calls[4].args.p_source_type, "pos_sale");
  assert.equal(client.calls[4].args.p_source_id, base.saleId);
  assert.equal(client.calls[4].args.p_amount_idr, 25000);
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
