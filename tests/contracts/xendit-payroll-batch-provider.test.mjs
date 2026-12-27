import test from "node:test";
import assert from "node:assert/strict";
import { executeApprovedPayrollPaymentBatch } from "../../src/fnb-transactional-workflows.mjs";
import { createXenditPayoutV3Adapter } from "../../src/providers/xendit-payout-v3.mjs";

const scope = {
  tenantId: "tenant-a", branchId: "branch-a", actorId: "finance-actor-a",
  idempotencyKey: "payroll-batch-run-001", paymentBatchId: "batch-a",
};
const batch = {
  id: "batch-a", tenantId: "tenant-a", branchId: "branch-a",
  providerId: "xendit", status: "approved", itemCount: 1,
};
const item = {
  id: "item-a", paymentBatchId: "batch-a", tenantId: "tenant-a",
  branchId: "branch-a", status: "pending", amountIdr: 1500000,
  beneficiaryReference: "vault-beneficiary-a",
};
const payload = {
  reference_id: item.id,
  recipient: {
    type: "INDIVIDUAL", given_name: "Test", surname: "Employee", relationship: "EMPLOYEE",
    account_details: {
      currency: "IDR", account_country: "ID", account_holder_name: "Test Employee",
      account_number: "vault-token-resolved", routing_type_1: "BANK_CODE", routing_value_1: "TEST",
    },
    address: { country: "ID" },
  },
  payout_details: {
    source_currency: "IDR", source_amount: item.amountIdr, destination_currency: "IDR",
  },
  source_of_fund: "BUSINESS_REVENUE", purpose_code: "SALARY",
};

test("approved payroll batch sends one item-scoped Xendit payout with the immutable IDR amount and idempotency key", async () => {
  let request;
  const xendit = createXenditPayoutV3Adapter({
    secretApiKey: "xnd_development_test",
    enableTestNetwork: true,
    fetchImpl: async (url, init) => {
      request = { url, init };
      return {
        ok: true, status: 200,
        json: async () => ({ payout_id: "po-test-item-a", reference_id: item.id, status: "ACCEPTED" }),
      };
    },
  });
  const deps = {
    withTenantTransaction: async (_scope, callback) => callback({}),
    authorize: async () => {},
    appendAudit: async () => {},
    loadApprovedPayrollPaymentBatchForExecution: async () => batch,
    loadPayrollPaymentItemsForExecution: async () => [item],
    loadApprovedPayrollPayoutProviderPayload: async (_tx, args) => {
      assert.equal(args.paymentItemId, item.id);
      assert.equal(args.amountIdr, item.amountIdr);
      assert.equal(args.beneficiaryReference, item.beneficiaryReference);
      return payload;
    },
    executePayrollPaymentProvider: (args) => xendit.executePayrollPaymentProvider(args),
    finalizePayrollPaymentItemSubmission: async (_tx, args) => ({
      paymentItemId: args.paymentItemId, status: "accepted",
    }),
  };
  const result = await executeApprovedPayrollPaymentBatch(scope, deps);
  assert.equal(result.status, "submitted_for_settlement");
  assert.equal(result.submittedCount, 1);
  assert.equal(result.submissions[0].providerReference, "po-test-item-a");
  assert.equal(request.url, "https://api.xendit.co/v3/payouts");
  assert.equal(request.init.headers["api-version"], "2025-09-01");
  assert.equal(request.init.headers["idempotency-key"], "payroll-batch-run-001:item-a");
  const body = JSON.parse(request.init.body);
  assert.equal(body.reference_id, item.id);
  assert.equal(body.payout_details.source_amount, item.amountIdr);
  assert.equal(body.payout_details.source_currency, "IDR");
  assert.equal(body.payout_details.destination_currency, "IDR");
});

test("provider payload mismatch is rejected by the batch before any Xendit network call", async () => {
  let networkCalls = 0;
  const xendit = createXenditPayoutV3Adapter({
    secretApiKey: "xnd_development_test",
    enableTestNetwork: true,
    fetchImpl: async () => { networkCalls += 1; throw new Error("must not call provider"); },
  });
  const deps = {
    withTenantTransaction: async (_scope, callback) => callback({}),
    authorize: async () => {},
    appendAudit: async () => {},
    loadApprovedPayrollPaymentBatchForExecution: async () => batch,
    loadPayrollPaymentItemsForExecution: async () => [item],
    loadApprovedPayrollPayoutProviderPayload: async () => ({
      ...payload, reference_id: "wrong-item",
    }),
    executePayrollPaymentProvider: (args) => xendit.executePayrollPaymentProvider(args),
    finalizePayrollPaymentItemSubmission: async () => ({ paymentItemId: item.id, status: "accepted" }),
  };
  await assert.rejects(executeApprovedPayrollPaymentBatch(scope, deps),
    { code: "PAYROLL_PROVIDER_PAYLOAD_MISMATCH" });
  assert.equal(networkCalls, 0);
});
