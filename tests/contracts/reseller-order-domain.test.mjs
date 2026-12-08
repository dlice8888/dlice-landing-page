import test from "node:test";
import assert from "node:assert/strict";
import {
  evaluateResellerOrderWindow,
  resolveDliceUnitPrice,
  resellerOrderPolicy,
} from "../../src/reseller-order-domain.mjs";

const tiers = [
  { id: "tier-1", minQuantity: 1, maxQuantity: 9, unitPriceIdr: 25000 },
  { id: "tier-2", minQuantity: 10, maxQuantity: 49, unitPriceIdr: 22000 },
  { id: "tier-3", minQuantity: 50, maxQuantity: null, unitPriceIdr: 19500 },
];

test("reseller H-2 order is accepted before the local midnight cutoff", () => {
  const result = evaluateResellerOrderWindow({
    placedAt: "2026-12-05T23:59:59+07:00",
    fulfillmentDate: "2026-12-08",
  });
  assert.equal(result.eligible, true);
  assert.equal(result.cutoffLocal, "2026-12-06T00:00");
  assert.equal(result.timeZone, "Asia/Jakarta");
});

test("reseller H-2 order is rejected at the exact 00:00:00 cutoff and throughout H-2", () => {
  for (const placedAt of [
    "2026-12-06T00:00:00+07:00",
    "2026-12-06T00:00:01+07:00",
    "2026-12-06T12:00:00+07:00",
    "2026-12-07T08:00:00+07:00",
  ]) {
    const result = evaluateResellerOrderWindow({ placedAt, fulfillmentDate: "2026-12-08" });
    assert.equal(result.eligible, false);
    assert.equal(result.reason, "H2_CUTOFF_PASSED");
  }
});

test("the final second before H-2 is accepted, but the first second of H-2 is rejected", () => {
  const lastSecond = evaluateResellerOrderWindow({ placedAt: "2026-12-05T23:59:59+07:00", fulfillmentDate: "2026-12-08" });
  const firstSecond = evaluateResellerOrderWindow({ placedAt: "2026-12-06T00:00:00+07:00", fulfillmentDate: "2026-12-08" });
  assert.equal(lastSecond.eligible, true);
  assert.equal(firstSecond.eligible, false);
});

test("H-2 cutoff uses the supplied IANA timezone rather than the runtime timezone", () => {
  const result = evaluateResellerOrderWindow({
    placedAt: "2026-12-05T17:01:00Z",
    fulfillmentDate: "2026-12-08",
    timeZone: "Asia/Jakarta",
  });
  assert.equal(result.placedLocal, "2026-12-06T00:01");
  assert.equal(result.eligible, false);
});

test("H-2 date arithmetic handles month and year boundaries", () => {
  const result = evaluateResellerOrderWindow({
    placedAt: "2026-12-30T23:59:00+07:00",
    fulfillmentDate: "2027-01-02",
  });
  assert.equal(result.cutoffDate, "2026-12-31");
  assert.equal(result.eligible, true);
});

test("H-2 policy is explicit and not a rolling 48-hour calculation", () => {
  assert.deepEqual(resellerOrderPolicy, {
    minimumLeadDays: 2,
    cutoffTime: "00:00",
    defaultTimeZone: "Asia/Jakarta",
  });
});

test("standard buyers always resolve to the retail price", () => {
  const result = resolveDliceUnitPrice({
    customerType: "standard",
    quantity: 100,
    retailPriceIdr: 30000,
  });
  assert.equal(result.unitPriceIdr, 30000);
  assert.equal(result.pricingTierId, null);
});

test("reseller price resolves by inclusive quantity tier boundaries", () => {
  assert.equal(resolveDliceUnitPrice({ customerType: "reseller", quantity: 1, resellerTiers: tiers }).unitPriceIdr, 25000);
  assert.equal(resolveDliceUnitPrice({ customerType: "reseller", quantity: 9, resellerTiers: tiers }).unitPriceIdr, 25000);
  assert.equal(resolveDliceUnitPrice({ customerType: "reseller", quantity: 10, resellerTiers: tiers }).unitPriceIdr, 22000);
  assert.equal(resolveDliceUnitPrice({ customerType: "reseller", quantity: 49, resellerTiers: tiers }).unitPriceIdr, 22000);
  assert.equal(resolveDliceUnitPrice({ customerType: "reseller", quantity: 50, resellerTiers: tiers }).unitPriceIdr, 19500);
});

test("reseller price returns the matched tier identifier for immutable order snapshots", () => {
  const result = resolveDliceUnitPrice({ customerType: "reseller", quantity: 12, resellerTiers: tiers });
  assert.equal(result.pricingTierId, "tier-2");
});

test("reseller pricing fails closed when a quantity has no approved tier", () => {
  assert.throws(
    () => resolveDliceUnitPrice({
      customerType: "reseller",
      quantity: 10,
      resellerTiers: [{ id: "tier-1", minQuantity: 1, maxQuantity: 5, unitPriceIdr: 25000 }],
    }),
    { code: "RESELLER_PRICE_TIER_NOT_FOUND" },
  );
});

test("reseller pricing rejects overlapping or malformed tiers", () => {
  assert.throws(
    () => resolveDliceUnitPrice({
      customerType: "reseller",
      quantity: 12,
      resellerTiers: [
        { id: "a", minQuantity: 1, maxQuantity: 20, unitPriceIdr: 25000 },
        { id: "b", minQuantity: 10, maxQuantity: null, unitPriceIdr: 22000 },
      ],
    }),
    { code: "RESELLER_PRICE_TIER_OVERLAP" },
  );
  assert.throws(
    () => resolveDliceUnitPrice({
      customerType: "reseller",
      quantity: 1,
      resellerTiers: [{ id: "bad", minQuantity: 0, maxQuantity: null, unitPriceIdr: 25000 }],
    }),
    { code: "RESELLER_PRICE_TIER_INVALID" },
  );
});

test("order-window validation rejects invalid dates, timestamps and timezones", () => {
  assert.throws(
    () => evaluateResellerOrderWindow({ placedAt: "not-a-date", fulfillmentDate: "2026-12-08" }),
    { code: "RESELLER_ORDER_TIMESTAMP_INVALID" },
  );
  assert.throws(
    () => evaluateResellerOrderWindow({ placedAt: "2026-12-05T10:00:00Z", fulfillmentDate: "2026-02-30" }),
    { code: "RESELLER_ORDER_DATE_INVALID" },
  );
  assert.throws(
    () => evaluateResellerOrderWindow({
      placedAt: "2026-12-05T10:00:00Z",
      fulfillmentDate: "2026-12-08",
      timeZone: "Mars/Olympus",
    }),
    { code: "RESELLER_ORDER_TIME_ZONE_INVALID" },
  );
});

test("customer type, quantity and retail price fail closed", () => {
  assert.throws(() => resolveDliceUnitPrice({ customerType: "unknown", quantity: 1 }), { code: "CUSTOMER_TYPE_UNSUPPORTED" });
  assert.throws(() => resolveDliceUnitPrice({ customerType: "standard", quantity: 0, retailPriceIdr: 30000 }), { code: "ORDER_QUANTITY_INVALID" });
  assert.throws(() => resolveDliceUnitPrice({ customerType: "standard", quantity: 1, retailPriceIdr: -1 }), { code: "RETAIL_PRICE_INVALID" });
});
