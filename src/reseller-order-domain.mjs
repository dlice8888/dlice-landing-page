/**
 * Reseller order domain rules for the D'Lice three-workflow product model.
 *
 * This module is a pure domain layer. Production callers must load customer type,
 * retail prices and reseller tiers from trusted server-side data; never accept a
 * client-submitted unit price as authoritative.
 */
const fail = (code, message) => {
  throw Object.assign(new Error(message), { code });
};

const RESELLER_MINIMUM_LEAD_DAYS = 2;
const RESELLER_ORDER_CUTOFF_LOCAL = "00:00";
const DEFAULT_RESELLER_TIME_ZONE = "Asia/Jakarta";

function parseDateOnly(value, fieldName) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    fail("RESELLER_ORDER_DATE_INVALID", `${fieldName} must use YYYY-MM-DD`);
  }
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.toISOString().slice(0, 10) !== value) {
    fail("RESELLER_ORDER_DATE_INVALID", `${fieldName} is not a valid calendar date`);
  }
  return date;
}

function shiftDateOnly(value, days) {
  const date = parseDateOnly(value, "date");
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

function localDateTimeParts(value, timeZone) {
  const date = value instanceof Date ? value : new Date(value);
  if (!Number.isFinite(date.getTime())) {
    fail("RESELLER_ORDER_TIMESTAMP_INVALID", "placedAt must be a valid timestamp");
  }
  let parts;
  try {
    parts = new Intl.DateTimeFormat("en-GB", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(date);
  } catch {
    fail("RESELLER_ORDER_TIME_ZONE_INVALID", "timeZone must be a valid IANA time zone");
  }
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return {
    date: `${values.year}-${values.month}-${values.day}`,
    time: `${values.hour}:${values.minute}`,
  };
}

/**
 * H-2 rule: a PO for fulfillment date D must be submitted before 00:00 local
 * time on D-2. At exactly 00:00 on D-2 the cutoff has passed.
 *
 * The rule uses calendar days and the tenant's IANA timezone (Asia/Jakarta by
 * default). It deliberately does not interpret H-2 as a rolling 48-hour window.
 */
export function evaluateResellerOrderWindow(input) {
  const fulfillmentDate = input?.fulfillmentDate;
  parseDateOnly(fulfillmentDate, "fulfillmentDate");
  const placedAt = input?.placedAt;
  if (placedAt === undefined || placedAt === null || placedAt === "") {
    fail("RESELLER_ORDER_TIMESTAMP_REQUIRED", "placedAt is required");
  }
  const timeZone = typeof input?.timeZone === "string" && input.timeZone.trim()
    ? input.timeZone.trim()
    : DEFAULT_RESELLER_TIME_ZONE;
  const local = localDateTimeParts(placedAt, timeZone);
  const cutoffDate = shiftDateOnly(fulfillmentDate, -RESELLER_MINIMUM_LEAD_DAYS);
  const cutoffPassed = local.date >= cutoffDate;
  return Object.freeze({
    eligible: !cutoffPassed,
    reason: cutoffPassed ? "H2_CUTOFF_PASSED" : "WITHIN_RESELLER_ORDER_WINDOW",
    fulfillmentDate,
    cutoffDate,
    cutoffTime: RESELLER_ORDER_CUTOFF_LOCAL,
    cutoffLocal: `${cutoffDate}T${RESELLER_ORDER_CUTOFF_LOCAL}`,
    placedLocal: `${local.date}T${local.time}`,
    timeZone,
    minimumLeadDays: RESELLER_MINIMUM_LEAD_DAYS,
  });
}

function normalizeTier(tier, index) {
  const minQuantity = tier?.minQuantity;
  const maxQuantity = tier?.maxQuantity ?? null;
  const unitPriceIdr = tier?.unitPriceIdr;
  if (!Number.isSafeInteger(minQuantity) || minQuantity < 1) {
    fail("RESELLER_PRICE_TIER_INVALID", `Tier ${index + 1} minQuantity must be a positive integer`);
  }
  if (maxQuantity !== null && (!Number.isSafeInteger(maxQuantity) || maxQuantity < minQuantity)) {
    fail("RESELLER_PRICE_TIER_INVALID", `Tier ${index + 1} maxQuantity must be null or >= minQuantity`);
  }
  if (!Number.isSafeInteger(unitPriceIdr) || unitPriceIdr < 0) {
    fail("RESELLER_PRICE_TIER_INVALID", `Tier ${index + 1} unitPriceIdr must be a non-negative integer`);
  }
  if (typeof tier?.id !== "string" || !tier.id.trim()) {
    fail("RESELLER_PRICE_TIER_INVALID", `Tier ${index + 1} requires a stable id`);
  }
  return {
    id: tier.id.trim(),
    minQuantity,
    maxQuantity,
    unitPriceIdr,
  };
}

function validateTiers(tiers) {
  if (!Array.isArray(tiers) || tiers.length === 0) {
    fail("RESELLER_PRICE_TIERS_REQUIRED", "At least one approved reseller price tier is required");
  }
  const sorted = tiers.map(normalizeTier).sort((a, b) => a.minQuantity - b.minQuantity);
  for (let index = 1; index < sorted.length; index += 1) {
    const previous = sorted[index - 1];
    const current = sorted[index];
    if (previous.maxQuantity === null || current.minQuantity <= previous.maxQuantity) {
      fail("RESELLER_PRICE_TIER_OVERLAP", "Reseller quantity tiers must not overlap");
    }
  }
  return sorted;
}

/**
 * Resolve a unit price from server-loaded pricing policy data.
 * Standard customers use the retail price; Resellers must match exactly one
 * approved quantity tier. No client-supplied price is accepted by this API.
 */
export function resolveDliceUnitPrice(input) {
  const customerType = input?.customerType;
  const quantity = input?.quantity;
  if (!Number.isSafeInteger(quantity) || quantity < 1) {
    fail("ORDER_QUANTITY_INVALID", "quantity must be a positive integer");
  }
  if (customerType === "standard") {
    const retailPriceIdr = input?.retailPriceIdr;
    if (!Number.isSafeInteger(retailPriceIdr) || retailPriceIdr < 0) {
      fail("RETAIL_PRICE_INVALID", "retailPriceIdr must be a non-negative integer");
    }
    return Object.freeze({
      customerType,
      quantity,
      unitPriceIdr: retailPriceIdr,
      pricingTierId: null,
    });
  }
  if (customerType !== "reseller") {
    fail("CUSTOMER_TYPE_UNSUPPORTED", "customerType must be standard or reseller");
  }
  const tiers = validateTiers(input?.resellerTiers);
  const matches = tiers.filter((tier) =>
    quantity >= tier.minQuantity && (tier.maxQuantity === null || quantity <= tier.maxQuantity)
  );
  if (matches.length !== 1) {
    fail("RESELLER_PRICE_TIER_NOT_FOUND", "No unique approved reseller price tier matches this quantity");
  }
  return Object.freeze({
    customerType,
    quantity,
    unitPriceIdr: matches[0].unitPriceIdr,
    pricingTierId: matches[0].id,
  });
}

export const resellerOrderPolicy = Object.freeze({
  minimumLeadDays: RESELLER_MINIMUM_LEAD_DAYS,
  cutoffTime: RESELLER_ORDER_CUTOFF_LOCAL,
  defaultTimeZone: DEFAULT_RESELLER_TIME_ZONE,
});
