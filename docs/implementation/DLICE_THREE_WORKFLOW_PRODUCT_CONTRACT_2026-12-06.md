# D’Lice product contract — three primary workflows

**Date:** 2026-12-06  
**Implementation base:** `staging` at `158ab9904a76479fc76f5d9aa30dd50623766014`  
**Scope:** staging-only implementation contract; no production change.

## 1. Product entry points

D’Lice has three primary business workflows:

1. **Retail buyer:** public Landing Page, public catalog, retail price, online order, payment and order tracking.
2. **Reseller:** the existing Login Operasional entry point, reseller workspace, D’Lice-owned catalog, reseller price tiers, outbound Reseller PO (sales order), payment, production/fulfillment tracking and order history.
3. **Owner and workforce:** one operational workspace with navigation, actions and data scope derived from assigned job position, tenant membership, branch/region scope and explicit action permissions.

The three workflows are entry experiences over shared product, order, payment, production, inventory and finance services. They must not create independent product or payment ledgers. The reseller sales-order aggregate must remain distinct from inbound supplier procurement.

## 2. Pricing authority

- Owner is the business authority for retail and reseller pricing.
- Retail price is resolved for Standard buyers.
- Reseller price is resolved from an approved quantity tier for the product and effective period.
- Each tier has a stable identifier, minimum quantity, optional maximum quantity and integer IDR unit price.
- Tier ranges for one product and reseller price list must not overlap.
- An order must fail closed if no unique active tier matches the requested quantity.
- Price is calculated from trusted server/database policy; browser-submitted prices are never authoritative.
- The order item stores immutable snapshots of unit price, customer type, price policy version, tier identifier and effective time.
- Price policy changes require Owner authorization, effective dating, approval/audit evidence and idempotent writes.
- Existing central/regional/branch price scope may remain as a separate dimension; it must not be confused with customer type or quantity tier.

## 3. Reseller PO lead-time and cutoff

**Confirmed business rule:** reseller orders must be submitted before 00:00 local time on H-2. The implementation slice defines:

- Minimum lead time: two calendar days.
- Timezone: `Asia/Jakarta` by default; production policy must use the configured tenant/business timezone.
- Cutoff: strictly before 00:00 local time on the date two calendar days before fulfillment.
- At exactly 00:00 on H-2, the order window is closed.
- This is a calendar-date rule, not a rolling 48-hour duration.
- The authoritative order-creation RPC must evaluate the rule using database time and the tenant/business IANA timezone; re-evaluate before any state transition that changes fulfillment date or quantity/capacity.
- Cutoff rejection must not create a PO, reserve stock/capacity, create payment intent or enqueue production work.

This H-2 interpretation must be confirmed against D’Lice's operational SOP before production release if the intended policy instead means end-of-day H-2.

## 4. Reseller PO versus supplier PO

- A Reseller PO is an outbound B2B sales order: D’Lice sells its own products to a reseller.
- A supplier PO is an inbound procurement order: D’Lice buys ingredients or goods from a supplier.
- Do not store reseller sales orders in `purchase_orders`; that table belongs to procure-to-pay.
- The reseller workflow needs a tenant-scoped outbound sales-order aggregate (or a rigorously tenant-scoped canonical order aggregate) with immutable price/tier snapshots. It must emit the same canonical order/payment/fulfillment events used by the shared operating model.
- The existing public `orders` table currently lacks `tenant_id` and `channel`; do not reuse it for reseller traffic until tenant ownership, channel semantics, RLS and migration/backfill are explicitly designed and tested.

## 5. Order lifecycle

Retail and reseller order channels share a canonical order lifecycle, but preserve channel and commercial terms:

- `channel`: retail_web | reseller_portal | pos | other approved channel
- `customer_type`: standard | reseller
- `order_status`: draft | submitted | confirmed | cancelled
- `payment_status`: unpaid | pending_verification | partially_paid | paid | failed | partially_refunded | refunded
- `fulfillment_status`: unassigned | queued | accepted | preparing | ready | dispatched | fulfilled | failed | cancelled

A payment success event does not itself mark fulfillment complete. A submitted PO is not automatically paid. Provider events must be verified and idempotent.

## 6. Workspace and access

- Retail buyers do not need an operational dashboard.
- Reseller users enter through Login Operasional and see only reseller ordering, price/quantity, PO, payment, fulfillment and history capabilities granted to their reseller tenant/membership.
- Owner manages catalog, retail/reseller pricing, quantity tiers, cutoff policy, product availability, users, job positions and permissions.
- Employees see job-specific workspaces; role labels alone do not grant company-wide or branch-wide scope.
- The existing 18 FnB OS domains remain the operational capability map for Owner and workforce. Navigation is permission-filtered; server and database enforce the same rules.
- `account_type` on a tenant is not a replacement for an individual user's membership role or branch assignment.

## 7. Required acceptance

Before enabling the reseller workflow:

1. Database migration adds tenant-scoped customer price lists and non-overlapping quantity tiers, with effective dates and immutable approvals.
2. Owner-only pricing write/approval RPCs enforce tenant scope, idempotency, audit and separation of duties.
3. Retail and reseller server quote/checkout actions resolve price from database policy and persist immutable order snapshots.
4. Reseller PO creation enforces H-2/00:00 cutoff, capacity, product availability and tenant scope atomically.
5. Authenticated positive and negative tests prove Standard cannot access reseller pricing/workspace, reseller cannot change prices, and one reseller cannot read another tenant's catalog/orders.
6. Browser E2E proves Landing Page retail order and Login Operasional reseller PO.
7. POS/production/stock/payment/Finance reconciliation proves the downstream workflow without duplicate stock consumption or unverified revenue.

## 8. Current blockers observed at baseline

- `pricing_policies` and `pricing_change_requests` are empty in staging.
- Existing price policy schema has central/regional/branch scope but no customer type or quantity range.
- Existing price request RPC accepts `tenant_owner`, `tenant_admin` and `head_ops`; this is broader than the Owner-only pricing authority decision.
- No pricing approval RPC was found in the current public function inventory.
- Current public catalog handler reads `products.unit_price_idr`; the tiered customer pricing path is not integrated into the public order handler.
- `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`; public catalog/order routing must remain fail-closed until the route-by-route acceptance gates pass.
- Staging has no live procurement purchase orders, receipts or supplier invoices; do not claim reseller PO-to-fulfillment E6. No dedicated reseller sales-order table was found. The supplier `purchase_orders` table is empty and must not be reused for reseller sales.
- The public `orders` table has 7 rows but no `tenant_id` or `channel`; a tenant-safe reseller sales-order aggregate or carefully migrated canonical order model is required.
- D’Lice Standard has 154 branch records: 4 active and 150 planned. The two QA tenants each have one active branch. The target branch records exist, but 150-branch operational readiness is not proven.
- Staging has 17 job-position definitions, 39 branch assignments and 73 tenant memberships, but 0 HR employee records. Job-description templates therefore are not yet tied to a complete employee/workforce lifecycle.
- Supabase migration history has 122 rows while the staging branch has 118 migration files. Three applied migration sources are absent from staging: `20261204171235_pos_historical_cash_backfill_missing_period_fail_closed.sql`, `20261204173137_finance_prior_period_adjustment_approval_and_posting.sql`, and `20261204194610_enforce_historical_cash_materiality_at_posting.sql`; exact source copies are present in open Draft PR #215.
- Three migration-history duplicate pairs require source/hash reconciliation: `pos_cash_tender_receipt_finance_finalization` at versions `20261129171431` and `20261129172425`; `kds_ticket_item_tenant_scope` at `20261129171529` and `20261129172429`; and `admin_profile_audited_security_definer_owner_guard` at `20261129172109` and `20261129172431`. Each pair maps to one timestamp-prefixed source file in staging; do not assume the applied SQL bodies were identical without provenance evidence.
- Two source migrations are not recorded as applied: `20261129133000_pos_single_cash_tender_allocation.sql` and `20261205150000_audited_branch_manager_sales_admin_activation.sql`. Their release disposition must be determined separately.
- Do not manually edit `supabase_migrations.schema_migrations` or replay staging migrations until missing sources, duplicate pairs, and unapplied source files have an explicit reviewed disposition.
- The current PRD evidence ledger records 189 requirements: 139 PARTIAL, 49 GAP, 1 BLOCKED and 0 DONE. The evidence ledger is on an unmerged audit branch and describes the live staging checkpoint, not a merged release.

## 9. Release boundary

This contract and the pure domain-rule module do not authorize a staging migration, Edge Function deployment, public tenant routing, tenant-isolation release, production change, historical payment repair or financial posting. These require separate exact-head code review, disposable migration replay, security tests and authenticated staging acceptance.

## 10. Feature-branch implementation delta — not yet deployed

The isolated feature branch now contains the first Owner pricing control slice:

- `customer_price_policies` stores seller-tenant scoped, effective-dated prices for Standard fixed retail and Reseller quantity tiers.
- `dlice_set_customer_price_tier` is service-role-only and checks both an active Owner profile and the JSON boolean `app_metadata.platform_owner=true`.
- `dlice_list_customer_price_policies` is Owner-only and defaults to the `dlice-default` seller tenant.
- `dlice_resolve_customer_product_price` resolves branch, then regional, then central policy and fails closed when no published policy matches.
- The existing ERP source now includes an Owner-only Harga Produk view with Standard/Reseller selection, quantity boundaries, effective dates, reason and policy history.
- Existing Catalog staff can maintain product metadata and capacity but cannot change `products.unit_price_idr`; only the Platform Owner may change that legacy base price.

This feature-branch code is not live in staging: the migration has not been replayed, the Edge Function has not been deployed, and no authenticated Owner browser test has been run. The first UI slice supports central pricing only; regional/branch policy support exists in the schema/RPC but still needs UI and tests.

The existing `reseller-e6-staging.yml` workflow is a POS Cashier/Finance payment E6 workflow, not proof of a D’Lice product reseller placing an outbound sales order. A separate reseller sales-order aggregate and E2E workflow remain required.
