# Owner price policy, POS snapshots, and reseller catalog rollout

## Candidate migrations

- `20261219192000_pos_owner_price_policy_snapshot.sql`
- `20261219193000_reseller_catalog_owner_mapping.sql`

These migrations are part of PR #362 and are **not applied to shared Staging or Production** by this PR. They must pass exact-head disposable replay, contract checks, dependency review, and an approved Staging migration window before deployment.

## Intended behavior

1. POS resolves the `standard` customer price through `dlice_resolve_customer_product_price` at the database transaction timestamp.
2. POS does not fall back to `products.unit_price_idr` when an effective Owner policy is absent.
3. POS sale items retain policy ID/version, customer type, scope, effective time, resolved time, and a JSON price snapshot; receipt snapshots carry the same price evidence.
4. POS sales start as `pending`; cash becomes `paid` only after atomic tender finalization, and Midtrans remains `pending` until verified provider confirmation. Manual transfer/QRIS remains pending until HQ approval and tender finalization.
5. Price snapshot identity and contents are immutable after insertion.
6. Reseller catalog mapping is a separate Owner-authorized action, requires explicit approval evidence, excludes QA-only products, and does not publish public branch capacity.
7. Reseller catalog listing exposes only approved active product mappings with effective central reseller quantity tiers.
8. Reseller price policies remain central-scope quantity tiers in this batch. Regional/branch reseller price resolution is not enabled by these changes.

## Preconditions before Staging apply

- Confirm the latest `staging` HEAD and compare the PR base against it.
- Verify both migrations on a clean disposable PostgreSQL database and run all pgTAP/contract tests.
- Verify the POS tender, receipt, settlement, stock, and Finance paths remain atomic and reconciled. A price snapshot is not evidence that a payment or Finance posting succeeded.
- Owner must activate/approve the product and publish the seller catalog mapping through the Owner UI.
- Owner must create effective Standard and Reseller price policies through the Owner UI. Do not seed fallback prices or use browser-supplied prices.
- Product `A` remains inactive in the current Staging snapshot. Its requested Rp10.000 policy must not become effective until Owner activates/approves the product and creates the policy through the authorized Owner workflow.
- The H-2 cutoff rule is unchanged by these migrations. The business interpretation of the 00.00 cutoff must be confirmed before changing that rule.

## Validation evidence

- Exact-head disposable migration replay: required.
- POS Owner-policy snapshot pgTAP: required.
- Reseller catalog Owner mapping pgTAP: required.
- Full repository contract suite: required.
- Staging runtime proof for Standard checkout, reseller catalog/order, and POS tender/receipt/Finance: required before any workflow is marked E6.

## Rollback and recovery

These are forward-only migrations. Do not delete migration history or edit `schema_migrations`. If a deployment fails, stop the rollout and retain the failure evidence. Correct the source with a forward migration, replay the full repository on a clean disposable database, then request a new Staging apply window. Do not use a destructive down migration against existing POS sale items or receipts.

## Release posture

Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until P01-P09 and public routing acceptance have executed with no skipped/blocked probes. This PR does not authorize Production changes.
