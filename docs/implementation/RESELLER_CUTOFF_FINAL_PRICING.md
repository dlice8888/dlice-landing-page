# Reseller cutoff-based final pricing

## Owner-approved commercial rule

- All tier prices are **IDR per jar**, never a total price for the tier quantity.
- Retail / "Harga Ecer" is the same unit price as the normal buyer price.
- Quantity is evaluated independently for each product. Do not combine quantities of different products.
- Before cutoff, reseller quantities are provisional. The system may show an estimate, but must not issue an amount due or request payment.
- At cutoff, the system locks each product's final quantity, selects the highest tier minimum reached for that product, and applies that one unit price to every jar in that product line.
- If the next tier minimum is not reached, the previous reached tier remains applicable. If no minimum tier is reached for a product, finalization fails closed and requires Owner pricing configuration; it must not invent a price.
- After finalization, the system persists immutable price-policy ID/version, final quantity, unit price, line total, total order amount, and finalization timestamp. Only then may it create a payment request.

## Example: Bola Salju

| Final quantity | Unit price | Line total |
|---:|---:|---:|
| 1–2 | Rp100.000 | quantity × Rp100.000 |
| 3–9 | Rp85.000 | quantity × Rp85.000 |
| 10–24 | Rp80.000 | quantity × Rp80.000 |
| 25–49 | Rp75.000 | quantity × Rp75.000 |
| 50–99 | Rp70.000 | quantity × Rp70.000 |
| 100–499 | Rp65.000 | quantity × Rp65.000 |
| 500+ | Rp60.000 | quantity × Rp60.000 |

Examples: 7 jars = 7 × Rp85.000 = Rp595.000; 9 jars = Rp765.000; 10 jars = Rp800.000.

## Required workflow and database changes

The current reseller aggregate creates immutable item prices and snapshots when the order is submitted. That is **not compatible** with the Owner-approved cutoff rule. Before enabling this flow, a follow-up database/API change must:
1. Keep pre-cutoff item quantities editable and clearly provisional.
2. Prevent payment creation and final total display while the order is still open.
3. Atomically lock the order at cutoff and aggregate final quantities per product.
4. Resolve effective Owner policies server-side using the highest reached `min_quantity` (not an exact min/max range match).
5. Write final immutable item and policy snapshots exactly once, guarded by an idempotent finalization key/unique constraint.
6. Publish the final amount due and only then permit payment initiation.
7. Preserve tenant membership, branch assignment, RLS, service-role-only RPC, and independent order/payment/fulfillment statuses.

Do not apply a database migration or activate E6 until the full migration replay, pgTAP, authenticated staging workflow, and payment/Finance reconciliation pass. Production remains untouched.
