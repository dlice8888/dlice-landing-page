# Domain 06 Inventory source disposition — 2026-12-28

Rebased onto current Staging; the original 32-workflow omnibus delta is not repeated.

## Source lineage

- Original PR #469 head: `8139f72ca73e89f530f049929e3dd04a7a0604a5`.
- Current Staging rebase target: `58b3dfdfcc5849062b80d5036cdc9350a9cf26dd`.
- The original PR tree contained 32 workflow YAML files. They are superseded by the single 40-job master Staging workflow; the cross-PR workflow coverage ledger is maintained separately in the master workflow delta.
- The original PR contained three unique Inventory implementation files, now carried in this Domain 06 rebase:
  - `src/supabase-inventory-catalog-adapter.mjs`
  - `tests/contracts/inventory-owner-mapping-edge.test.mjs`
  - `tests/contracts/supabase-inventory-catalog-adapter.test.mjs`

## Current Edge contract retained and strengthened

The original PR's Owner mapping action is already present in current Staging, so the older Edge route was not copied over. The current route is stronger:
- action is classified under the Inventory permission category;
- it is explicitly Platform Owner-only;
- it requires explicit `tenant_id`, `branch_id`, `inventory_item_id`, and evidence reference;
- it resolves the branch tenant and rejects any caller-supplied tenant/branch mismatch;
- it invokes only the existing `map_tenant_inventory_item` RPC with the authenticated actor ID.

The new adapter was aligned to that current contract and now requires tenantId as well as branchId, inventoryItemId and evidenceReference. The Edge action still enforces Owner authorization server-side; the browser adapter does not carry service-role credentials.

## Migration provenance

No new migration is introduced. The canonical `map_tenant_inventory_item` function remains in `20261129104916_20261129050000_menu_recipe_workflows.sql`, already part of the applied Staging source/history baseline. The SQL function is SECURITY INVOKER with empty search_path, verifies Platform Owner boolean metadata and tenant/branch scope, and is executable by service_role only.

No migration history, catalog row, inventory balance, stock ledger or business transaction was changed.

## Acceptance

The adapter contract tests verify exact Edge payload, required tenant scope, and fail-closed behavior when the authenticated Edge client or Owner authorization is absent. The Edge contract verifies the current permission classification, Owner guard, tenant/branch equality check, canonical RPC, actor identity and service-role-only SQL ACL.

The 150-branch and backup/restore checks are independent Staging preflight jobs. P01–P15 and authenticated E6 remain separate protected gates; no PASS is inferred from static adapter contracts.
