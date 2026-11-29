/**
 * D02-F06: tenant account payment policy.
 * Account type is resolved by a trusted server-side adapter; never accept it from request input.
 */
const fail = (code, message) => { throw Object.assign(new Error(message), { code }); };

export const POS_ACCOUNT_TYPES = Object.freeze(["standard", "reseller"]);
export const POS_PAYMENT_METHODS = Object.freeze(["cash", "midtrans", "card", "bank_transfer", "qris"]);

export function assertPosPaymentMethodAllowed(accountType, paymentMethod) {
  if (!POS_ACCOUNT_TYPES.includes(accountType)) {
    fail("POS_ACCOUNT_TYPE_UNRESOLVED", "Tenant account type is missing or unsupported; payment is denied.");
  }
  if (!POS_PAYMENT_METHODS.includes(paymentMethod)) {
    fail("POS_PAYMENT_METHOD_INVALID", "Payment method is unsupported.");
  }
  if (["bank_transfer", "qris"].includes(paymentMethod) && accountType !== "reseller") {
    fail("POS_MANUAL_PAYMENT_RESELLER_ONLY", "Manual bank transfer and static QRIS are available only to Reseller accounts.");
  }
  return true;
}

export async function resolvePosPaymentPolicy(tenantId, paymentMethod, deps) {
  if (typeof tenantId !== "string" || !tenantId.trim()) {
    fail("POS_PAYMENT_INPUT_REQUIRED", "tenantId");
  }
  if (typeof deps?.resolveTenantAccountType !== "function") {
    fail("POS_ACCOUNT_TYPE_RESOLVER_REQUIRED", "Trusted tenant account type resolver is not configured.");
  }
  const accountType = await deps.resolveTenantAccountType(tenantId);
  assertPosPaymentMethodAllowed(accountType, paymentMethod);
  return Object.freeze({ tenantId, accountType, paymentMethod });
}
