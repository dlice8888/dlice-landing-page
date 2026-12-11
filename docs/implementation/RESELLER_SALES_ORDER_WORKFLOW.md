# Reseller outbound sales order workflow

## Domain boundary

`reseller_sales_orders` is the reseller's outbound order to D'Lice as seller. It is not `purchase_orders`, which remains D'Lice's supplier procurement aggregate.

The order has independent `order_status`, `payment_status`, and `fulfillment_status` fields. The first release creates the submitted/unpaid/unassigned state only. Payment, production, stock reservation, dispatch and Finance posting are follow-on workflows and must not be inferred from order submission.

## Authorization

- The caller must be an authenticated Supabase user.
- The selected branch must be active and belong to a tenant whose `account_type='reseller'`.
- The caller must have an active membership in that exact reseller tenant.
- `tenant_admin` and `tenant_owner` memberships can operate branches within their own tenant.
- Other members require an active, date-valid `branch_assignments` row for the selected branch.
- The browser calls only authenticated `dlice-orders` Edge actions. The Edge Function validates the bearer session, active membership and branch scope before invoking the database functions with the verified actor UUID.
- The three reseller order database functions are executable only by `service_role`; they independently repeat tenant membership and branch-assignment checks against the supplied actor UUID. They reject calls whose JWT role is not `service_role`.
- The immutable evidence trigger helper is not directly executable by API roles. Direct table access for anon/authenticated is denied by RLS and table ACL.

## Pricing

- Seller tenant is resolved server-side by the stable `dlice-default` tenant slug.
- The product must be active and published in the seller tenant catalog.
- Reseller pricing is **quantity-tier only**. There is no reseller-level, membership-level or customer-class price multiplier/override.
- Only effective-dated `customer_type='reseller'`, `scope='central'` policies are resolved in this initial aggregate.
- Tier matching is per product line: the quantity of each SKU in the order is matched against that product's minimum/maximum quantity range. Quantities of different products are not combined.
- Exactly one quantity range must match; client-supplied price is never accepted.
- Each order item records a product-name/quantity/price snapshot and links to the exact policy ID/version.
- Historical snapshots are immutable.

Regional and branch pricing require a separate seller-side pricing-context decision. A reseller's receiving branch is not a valid foreign key to a seller's branch or region. Do not silently map one tenant's branch scope onto another tenant's policy scope.

## H-2 cutoff

For fulfillment date D, the order must be accepted before 00:00 local time on D-2. At 00:00:00 on D-2 the window is closed. The RPC uses `statement_timestamp()` and the selected reseller branch's IANA timezone (Asia/Jakarta, Asia/Makassar, or Asia/Jayapura).

An idempotent retry of an already-created order returns the existing order even after the cutoff. A new order after cutoff is rejected.

## Persistence and evidence

Creation is one database transaction:
1. Validate caller, membership, branch and tenant.
2. Validate cutoff.
3. Resolve every product and price policy on the server.
4. Insert order, items and immutable price snapshots.
5. Append the initial timeline event.
6. Persist the idempotency record.

The read RPCs return only the caller's authorized branch catalog and order history.

## Current release boundary

This work does **not** mark the workflow E6. No payment intent/tender, proof approval, Midtrans webhook, inventory reservation, recipe/production requirement, KDS ticket, packing/dispatch, settlement or Finance journal is created by this migration. Staging has not been migrated and production is untouched. Do not open tenant-isolation or public-routing release gates based on this feature alone.

## Acceptance still required

- Disposable database full migration replay including the pricing-policy dependency.
- SQL runtime tests for H-2 boundary, quantity tiers, membership/branch isolation, idempotency replay and immutable snapshots.
- Owner publication of seller catalog mapping and effective-dated reseller tiers.
- Authenticated staging create/read workflow with a dedicated Reseller tenant and assigned branch.
- Subsequent payment → operations → fulfillment → Finance integration and reconciliation before E6.
