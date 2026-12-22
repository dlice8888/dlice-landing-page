import test from "node:test";
import assert from "node:assert/strict";
import { calculateFinalResellerOrderPrice } from "../../src/reseller-cutoff-pricing.mjs";

const policies = [
  { id: "bola-1", productId: "bola", minQuantity: 1, unitPriceIdr: 100000, version: 1 },
  { id: "bola-3", productId: "bola", minQuantity: 3, unitPriceIdr: 85000, version: 1 },
  { id: "bola-10", productId: "bola", minQuantity: 10, unitPriceIdr: 80000, version: 1 },
  { id: "bola-25", productId: "bola", minQuantity: 25, unitPriceIdr: 75000, version: 1 },
  { id: "bola-50", productId: "bola", minQuantity: 50, unitPriceIdr: 70000, version: 1 },
  { id: "bola-100", productId: "bola", minQuantity: 100, unitPriceIdr: 65000, version: 1 },
  { id: "bola-500", productId: "bola", minQuantity: 500, unitPriceIdr: 60000, version: 1 },
  { id: "nastar-1", productId: "nastar", minQuantity: 1, unitPriceIdr: 120000, version: 2 },
  { id: "nastar-3", productId: "nastar", minQuantity: 3, unitPriceIdr: 105000, version: 2 },
];

const base = {
  cutoffPassed: true,
  orderId: "order-1",
  finalizedAt: "2026-12-21T00:00:00+07:00",
  policies,
};

test("uses the highest reached tier for all units in each product line", () => {
  const result = calculateFinalResellerOrderPrice({
    ...base,
    lines: [{ productId: "bola", productName: "Bola Salju", quantity: 7 }],
  });
  assert.equal(result.lines[0].unitPriceIdr, 85000);
  assert.equal(result.lines[0].lineTotalIdr, 595000);
  assert.equal(result.totalIdr, 595000);
  assert.equal(result.lines[0].policyId, "bola-3");
});

test("keeps the previous tier price when the next minimum is not reached", () => {
  const result = calculateFinalResellerOrderPrice({
    ...base,
    lines: [{ productId: "bola", productName: "Bola Salju", quantity: 9 }],
  });
  assert.equal(result.lines[0].unitPriceIdr, 85000);
  assert.equal(result.lines[0].lineTotalIdr, 765000);
});

test("switches price exactly at each minimum quantity boundary", () => {
  const expected = [[1,100000],[2,100000],[3,85000],[9,85000],[10,80000],[24,80000],[25,75000],[49,75000],[50,70000],[99,70000],[100,65000],[499,65000],[500,60000],[501,60000]];
  for (const [quantity, price] of expected) {
    const result = calculateFinalResellerOrderPrice({
      ...base,
      lines: [{ productId: "bola", productName: "Bola Salju", quantity }],
    });
    assert.equal(result.lines[0].unitPriceIdr, price, `quantity ${quantity}`);
  }
});

test("calculates each product independently and sums per-line totals", () => {
  const result = calculateFinalResellerOrderPrice({
    ...base,
    lines: [
      { productId: "bola", productName: "Bola Salju", quantity: 7 },
      { productId: "nastar", productName: "Nastar", quantity: 2 },
    ],
  });
  assert.equal(result.lines[0].lineTotalIdr, 595000);
  assert.equal(result.lines[1].unitPriceIdr, 120000);
  assert.equal(result.lines[1].lineTotalIdr, 240000);
  assert.equal(result.totalIdr, 835000);
});

test("does not combine quantities across different products", () => {
  const result = calculateFinalResellerOrderPrice({
    ...base,
    lines: [
      { productId: "bola", productName: "Bola Salju", quantity: 2 },
      { productId: "nastar", productName: "Nastar", quantity: 2 },
    ],
  });
  assert.equal(result.lines[0].unitPriceIdr, 100000);
  assert.equal(result.lines[0].policyId, "bola-1");
  assert.equal(result.lines[1].unitPriceIdr, 120000);
  assert.equal(result.lines[1].policyId, "nastar-1");
});

test("does not issue final billing before cutoff", () => {
  assert.throws(() => calculateFinalResellerOrderPrice({
    ...base,
    cutoffPassed: false,
    lines: [{ productId: "bola", productName: "Bola Salju", quantity: 10 }],
  }), { code: "RESELLER_CUTOFF_NOT_REACHED" });
});

test("fails closed on duplicate products, missing policies and invalid quantities", () => {
  assert.throws(() => calculateFinalResellerOrderPrice({
    ...base,
    lines: [
      { productId: "bola", productName: "Bola Salju", quantity: 2 },
      { productId: "bola", productName: "Bola Salju", quantity: 1 },
    ],
  }), { code: "RESELLER_ORDER_DUPLICATE_PRODUCT" });
  assert.throws(() => calculateFinalResellerOrderPrice({
    ...base,
    lines: [{ productId: "unknown", productName: "Unknown", quantity: 1 }],
  }), { code: "RESELLER_PRICE_TIER_NOT_REACHED" });
  assert.throws(() => calculateFinalResellerOrderPrice({
    ...base,
    lines: [{ productId: "bola", productName: "Bola Salju", quantity: 0 }],
  }), { code: "ORDER_QUANTITY_INVALID" });
});
