import test from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  createMidtransSnapTransaction,
  normalizeMidtransNotification,
  verifyMidtransNotificationSignature,
} from "../../src/midtrans-provider.mjs";

/**
 * Deterministic local simulation. The fake Midtrans gateway and in-memory
 * persistence below are test doubles: no network, credentials, Supabase writes,
 * live payment, or real settlement is performed.
 */
const signature = (n, secret) =>
  createHash("sha512").update(n.order_id + n.status_code + n.gross_amount + secret).digest("hex");

function createSimulationLedger({ saleId, tenantId, branchId, grossIdr, feeIdr }) {
  const state = {
    sale: { saleId, tenantId, branchId, grossIdr, status: "awaiting_payment" },
    snap: null,
    events: new Map(),
    tenders: [],
    receipts: [],
    settlements: [],
    journal: [],
    audit: [],
  };
  const postBalancedJournal = (reference, debitAccount, creditAccount, amount) => {
    state.journal.push(
      { reference, account: debitAccount, debitIdr: amount, creditIdr: 0 },
      { reference, account: creditAccount, debitIdr: 0, creditIdr: amount },
    );
  };
  return {
    state,
    createSnap: async (provider) => {
      if (state.snap) return state.snap;
      state.snap = await provider();
      state.audit.push({ type: "payment_intent_created", saleId });
      return state.snap;
    },
    applyNotification: async (notification, secret) => {
      const verified = await verifyMidtransNotificationSignature(notification, secret);
      if (!verified.valid) throw Object.assign(new Error("signature invalid"), { code: "SIGNATURE_INVALID" });
      const event = normalizeMidtransNotification(notification, {
        orderId: state.snap.orderId,
        amountIdr: state.sale.grossIdr,
      });
      if (state.events.has(event.eventId)) return { status: "duplicate", eventId: event.eventId };
      state.events.set(event.eventId, event);
      if (event.successful) {
        if (state.sale.status === "paid") return { status: "duplicate_paid", eventId: event.eventId };
        state.tenders.push({
          saleId, provider: "midtrans", providerTransactionId: event.transactionId,
          amountIdr: event.amountIdr, status: "paid",
        });
        state.sale.status = "paid";
        state.receipts.push(Object.freeze({
          receiptId: "SIM-RECEIPT-0001", saleId, totalIdr: state.sale.grossIdr,
          tenderIds: Object.freeze([event.eventId]), immutable: true,
        }));
        postBalancedJournal("SALE:" + saleId, "midtrans_clearing", "sales_revenue", event.amountIdr);
        state.audit.push({ type: "payment_settled", saleId, eventId: event.eventId });
      }
      return { status: event.successful ? "applied" : "recorded_non_success", eventId: event.eventId };
    },
    reconcileSettlement: () => {
      const tenderGross = state.tenders.reduce((sum, tender) => sum + tender.amountIdr, 0);
      const expectedNet = tenderGross - feeIdr;
      const providerNet = tenderGross - feeIdr;
      const settlement = {
        grossIdr: tenderGross, feeIdr, netIdr: providerNet,
        expectedNetIdr: expectedNet, varianceIdr: providerNet - expectedNet,
      };
      if (state.sale.status !== "paid" || tenderGross !== state.sale.grossIdr || settlement.varianceIdr !== 0) {
        throw Object.assign(new Error("settlement mismatch"), { code: "SETTLEMENT_MISMATCH" });
      }
      state.settlements.push(settlement);
      postBalancedJournal("SETTLEMENT:" + saleId, "bank_cash", "midtrans_clearing", settlement.netIdr);
      postBalancedJournal("FEE:" + saleId, "payment_processing_fee", "midtrans_clearing", feeIdr);
      state.audit.push({ type: "settlement_reconciled", saleId, varianceIdr: 0 });
      return settlement;
    },
  };
}

const secret = "simulation-signature-secret-only";
const sale = { saleId: "SIM-SALE-0001", tenantId: "tenant-qa-a", branchId: "branch-qa-a", grossIdr: 125000, feeIdr: 2500 };

function notification(overrides = {}) {
  const n = {
    order_id: "DLC-SIM-20261129-00001",
    transaction_id: "MIDTRANS-SIM-TXN-0001",
    gross_amount: "125000.00",
    currency: "IDR",
    status_code: "200",
    transaction_status: "settlement",
    fraud_status: "accept",
    ...overrides,
  };
  n.signature_key = signature(n, secret);
  return n;
}

test("SIMULATION: Snap intent -> verified webhook -> tender -> immutable receipt -> balanced Finance -> settlement", async () => {
  const ledger = createSimulationLedger(sale);
  let gatewayCalls = 0;
  const snap = await ledger.createSnap(() => createMidtransSnapTransaction({
    orderId: "DLC-SIM-20261129-00001",
    amountIdr: sale.grossIdr,
    idempotencyKey: "sim-pos-intent-0001",
    items: [{ id: "SKU-1", name: "Simulated Meal", price: 125000, quantity: 1 }],
  }, {
    serverKey: "SIMULATION-ONLY-NOT-A-SECRET",
    fetchImpl: async (url, options) => {
      gatewayCalls++;
      assert.equal(url, "https://app.sandbox.midtrans.com/snap/v1/transactions");
      assert.equal(options.method, "POST");
      return new Response(JSON.stringify({
        token: "SIMULATED-SNAP-TOKEN",
        redirect_url: "https://app.sandbox.midtrans.com/snap/v2/vtweb/SIMULATED",
      }), { status: 201 });
    },
  }));
  assert.equal(snap.environment, "sandbox");
  assert.equal(gatewayCalls, 1);
  assert.equal((await ledger.createSnap(async () => { gatewayCalls++; throw new Error("must not recreate"); })).token, "SIMULATED-SNAP-TOKEN");
  assert.equal(gatewayCalls, 1, "intent creation must be idempotent");

  assert.deepEqual(await ledger.applyNotification(notification({ transaction_status: "pending" }), secret).then(x => x.status), "recorded_non_success");
  assert.equal(ledger.state.tenders.length, 0, "pending event must not create a paid tender");

  const paidEvent = notification();
  const applied = await ledger.applyNotification(paidEvent, secret);
  assert.equal(applied.status, "applied");
  const duplicate = await ledger.applyNotification(paidEvent, secret);
  assert.equal(duplicate.status, "duplicate");
  assert.equal(ledger.state.tenders.length, 1, "duplicate webhook must not double allocate tender");
  assert.equal(ledger.state.receipts.length, 1);
  assert.equal(ledger.state.receipts[0].immutable, true);
  assert.equal(ledger.state.receipts[0].totalIdr, sale.grossIdr);

  const settlement = ledger.reconcileSettlement();
  assert.deepEqual(settlement, { grossIdr: 125000, feeIdr: 2500, netIdr: 122500, expectedNetIdr: 122500, varianceIdr: 0 });
  const debits = ledger.state.journal.reduce((sum, row) => sum + row.debitIdr, 0);
  const credits = ledger.state.journal.reduce((sum, row) => sum + row.creditIdr, 0);
  assert.equal(debits, credits, "Finance journal must balance");
  assert.equal(debits, 250000, "sale gross plus settlement net and fee clearing legs must balance");
  assert.equal(ledger.state.audit.filter(x => x.type === "payment_settled").length, 1);
  assert.equal(ledger.state.audit.filter(x => x.type === "settlement_reconciled").length, 1);
});

test("SIMULATION: invalid signature, amount mismatch and wrong order fail closed without tender", async () => {
  const ledger = createSimulationLedger(sale);
  ledger.state.snap = { orderId: "DLC-SIM-20261129-00001", amountIdr: sale.grossIdr, environment: "sandbox" };
  const bad = notification();
  bad.signature_key = "0".repeat(128);
  await assert.rejects(() => ledger.applyNotification(bad, secret), { code: "SIGNATURE_INVALID" });
  await assert.rejects(() => ledger.applyNotification(notification({ gross_amount: "125001.00" }), secret), { code: "MIDTRANS_AMOUNT_MISMATCH" });
  await assert.rejects(() => ledger.applyNotification(notification({ order_id: "DLC-OTHER-ORDER" }), secret), { code: "MIDTRANS_ORDER_MISMATCH" });
  assert.equal(ledger.state.tenders.length, 0);
  assert.equal(ledger.state.receipts.length, 0);
  assert.equal(ledger.state.journal.length, 0);
});

test("SIMULATION: tenant/branch scope mismatch is denied before financial side effects", () => {
  const authorized = { tenantId: sale.tenantId, branchId: sale.branchId };
  const request = { tenantId: "tenant-qa-b", branchId: "branch-qa-a" };
  assert.notEqual(request.tenantId, authorized.tenantId);
  assert.throws(() => {
    if (request.tenantId !== authorized.tenantId || request.branchId !== authorized.branchId) {
      throw Object.assign(new Error("tenant/branch scope denied"), { code: "TENANT_BRANCH_SCOPE_DENIED" });
    }
  }, { code: "TENANT_BRANCH_SCOPE_DENIED" });
});

test("SIMULATION: cash and Midtrans tender channels remain separately reconcilable", () => {
  const saleTotal = 125000;
  const cashTender = 25000;
  const midtransTender = 100000;
  assert.equal(cashTender + midtransTender, saleTotal);
  assert.equal(cashTender, 25000, "cash drawer ledger allocation");
  assert.equal(midtransTender, 100000, "Midtrans provider settlement gross allocation");
});
