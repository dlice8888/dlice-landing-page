# Warehouse creation — atomic audit record

## Applied Staging migration

Supabase Staging records this migration as version `20261220151259` (`atomic_warehouse_create_audit`). This PR aligns the repository filename with that applied history row; the SQL body is unchanged and no DDL is reapplied.

## Operational rule

Warehouse creation is a tenant-scoped Owner/Admin action. The selected active branch is the source of the warehouse tenant. Creating a warehouse and recording its audit event must commit or roll back together.

## Implementation

- The Edge Function authenticates the actor, checks the Inventory/Branches permission and branch assignment, then calls `erp_create_warehouse_with_audit`.
- The RPC derives `tenant_id` from the active branch; it does not trust a caller-supplied tenant.
- The RPC rechecks active tenant membership and requires `tenant_owner` or `tenant_admin`.
- The RPC inserts the warehouse and `admin_audit_logs` event in one transaction.
- Direct RPC EXECUTE is denied to `PUBLIC`, `anon`, and `authenticated`; only the trusted `service_role` Edge Function can call it.
- The function uses SECURITY INVOKER and an empty search_path.

## Validation

- pgTAP verifies ACL, invoker mode, successful create, derived tenant, audit event, non-Owner/Admin denial, missing branch denial, and rollback if audit insertion fails.
- Node contract verifies the Edge Function no longer directly inserts into `warehouses`.
- Production remains audit-only. Staging deployment is gated on exact-head disposable migration replay and review.
