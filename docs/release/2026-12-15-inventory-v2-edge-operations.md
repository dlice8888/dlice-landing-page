# Inventory v2 authenticated operations API

## Scope

The `inventory-operations` Supabase Edge Function is the authenticated server boundary for the Inventory v2 schema. It is intended to be deployed only after PR #298's database migrations are accepted and applied to Staging.

## Actions

- `create-warehouse-bin`: create a bin only under an active warehouse matching the authenticated tenant and branch.
- `create-stock-count`: create a bin/bucket-scoped stocktake through `inventory_create_stock_count_v2`.
- `record-stock-count`: record physical quantity and source UOM through `inventory_update_stock_count_item_v2`.
- `approve-stock-count`: post a stocktake through `inventory_post_stock_count_v2`; database SoD and stale-snapshot guards remain authoritative.
- `save-replenishment-policy`: persist min/max/reorder/lead-time policy for an active tenant inventory mapping.
- `list-stock-balances`, `list-replenishment-suggestions`, `list-warehouse-bins`: read only within the authenticated tenant and branch.

## Authorization

1. Verify bearer token with Supabase Auth `getUser`.
2. Require active `admin_profiles` record.
3. Require active tenant membership and `inventory` permission (or tenant membership wildcard); platform-owner exception requires active owner profile, Auth `app_metadata.platform_owner=true`, and server allowlist.
4. Require `pos_actor_can_access_branch(actor, tenant, branch)`.
5. Derive actor UUID from verified Auth user. Never accept actor UUID from request payload.
6. Use service-role credentials only inside the Edge Function. Never expose them to browser clients.
7. Keep CORS exact-match against `DLICE_ALLOWED_ORIGINS`; this change does not add an origin.

## Deployment and acceptance gates

- This function depends on PR #298 migrations and is not usable against current Staging until those migrations are accepted/applied.
- The function must be deployed with JWT verification enabled.
- Authenticated positive and negative E2E is required for cross-tenant, cross-branch, inactive membership, missing permission, count-taker/approver same-user, duplicate idempotency key, stale snapshot, and invalid UOM cases.
- UOM conversion approval lifecycle remains a separate open item; this API consumes only conversions already approved and effective in the database.
- Replenishment suggestions are advisory. They do not create procurement documents or bypass Procurement approval.
- No opening balance is inferred or posted by this API.
- No Staging/Production mutation, deployment, P01-P09 execution, or E6 certification is implied by source implementation or CI checks.
