/**
 * Final reseller price calculation. Call only after the H-2 order cutoff,
 * using server-loaded, Owner-approved effective price policies.
 * Prices are per jar; each product line independently selects its highest
 * reached minimum-quantity tier. If a higher tier is not reached, the prior
 * tier remains in force for every unit in that product line.
 */
const fail = (code, message) => {
  throw Object.assign(new Error(message), { code });
};

function requiredString(value, field) {
  if (typeof value !== "string" || !value.trim()) fail("RESELLER_FINAL_PRICE_INPUT_INVALID", field);
  return value.trim();
}

function normalizePolicy(policy, index) {
  if (!policy || typeof policy !== "object") fail("RESELLER_PRICE_POLICY_INVALID", `Policy ${index + 1} is invalid`);
  if (typeof policy.id !== "string" || !policy.id.trim()) fail("RESELLER_PRICE_POLICY_INVALID", "Policy id is required");
  if (typeof policy.productId !== "string" || !policy.productId.trim()) fail("RESELLER_PRICE_POLICY_INVALID", "Policy productId is required");
  if (!Number.isSafeInteger(policy.minQuantity) || policy.minQuantity < 1) fail("RESELLER_PRICE_POLICY_INVALID", "minQuantity must be a positive integer");
  if (!Number.isSafeInteger(policy.unitPriceIdr) || policy.unitPriceIdr < 0) fail("RESELLER_PRICE_POLICY_INVALID", "unitPriceIdr must be a non-negative integer");
  if (!Number.isSafeInteger(policy.version) || policy.version < 1) fail("RESELLER_PRICE_POLICY_INVALID", "version must be a positive integer");
  return Object.freeze({ ...policy, id: policy.id.trim(), productId: policy.productId.trim() });
}

function selectTier(policies, productId, quantity) {
  const candidates = policies
    .filter((policy) => policy.productId === productId && policy.minQuantity <= quantity)
    .sort((a, b) => b.minQuantity - a.minQuantity);
  if (!candidates.length) fail("RESELLER_PRICE_TIER_NOT_REACHED", `No minimum quantity tier reached for product ${productId}`);
  if (candidates.length > 1 && candidates[0].minQuantity === candidates[1].minQuantity) {
    fail("RESELLER_PRICE_TIER_AMBIGUOUS", `Multiple active policies share the selected minimum for product ${productId}`);
  }
  return candidates[0];
}

/**
 * Finalize one reseller order after cutoff.
 * input: { cutoffPassed, orderId, lines:[{productId, productName, quantity}],
 *          policies:[{id, productId, minQuantity, unitPriceIdr, version}],
 *          finalizedAt }
 */
export function calculateFinalResellerOrderPrice(input) {
  if (input?.cutoffPassed !== true) fail("RESELLER_CUTOFF_NOT_REACHED", "Final price cannot be issued before cutoff");
  const orderId = requiredString(input?.orderId, "orderId is required");
  const finalizedAt = requiredString(input?.finalizedAt, "finalizedAt is required");
  if (!Array.isArray(input?.lines) || input.lines.length < 1) fail("RESELLER_ORDER_LINES_REQUIRED", "At least one product line is required");
  if (!Array.isArray(input?.policies) || input.policies.length < 1) fail("RESELLER_PRICE_POLICIES_REQUIRED", "Owner-approved price policies are required");

  const policies = input.policies.map(normalizePolicy);
  const seen = new Set();
  let totalIdr = 0;
  const pricedLines = input.lines.map((line) => {
    const productId = requiredString(line?.productId, "productId is required");
    const productName = requiredString(line?.productName, "productName is required");
    const quantity = line?.quantity;
    if (!Number.isSafeInteger(quantity) || quantity < 1) fail("ORDER_QUANTITY_INVALID", "Final quantity must be a positive integer");
    if (seen.has(productId)) fail("RESELLER_ORDER_DUPLICATE_PRODUCT", "Each product must appear once in finalized lines");
    seen.add(productId);
    const tier = selectTier(policies, productId, quantity);
    const lineTotalIdr = quantity * tier.unitPriceIdr;
    if (!Number.isSafeInteger(lineTotalIdr) || !Number.isSafeInteger(totalIdr + lineTotalIdr)) {
      fail("RESELLER_ORDER_AMOUNT_LIMIT", "Final order amount exceeds the supported integer range");
    }
    totalIdr += lineTotalIdr;
    return Object.freeze({
      productId, productName, quantity,
      unitPriceIdr: tier.unitPriceIdr,
      lineTotalIdr,
      policyId: tier.id,
      policyVersion: tier.version,
      tierMinQuantity: tier.minQuantity,
    });
  });

  return Object.freeze({
    orderId,
    pricingStatus: "finalized_after_cutoff",
    finalizedAt,
    currency: "IDR",
    lines: Object.freeze(pricedLines),
    subtotalIdr: totalIdr,
    totalIdr,
  });
}
