# POS Finance journal tenant attribution

## Applied Staging migration

Supabase Staging records this migration as version `20261220145758` (`finance_pos_journal_tenant_attribution`). The repository source filename uses the exact applied version; this PR is source/history alignment only and does not reapply DDL.

## Scope

The POS payment and settlement journal write paths must persist the tenant that owns
the source business record. This is an integrity boundary for tenant-scoped Finance
reporting, reconciliation, and access control.

## Write-time source of truth

- `pos_sale_payment`: resolve the tenant through the source `pos_sales.branch_id`
  and the owning `branches.tenant_id`. The journal branch must match the sale branch.
- `pos_manual_settlement` and `pos_midtrans_settlement`: resolve the tenant from
  `payment_settlements.tenant_id`. If a branch is supplied, it must belong to the
  same tenant.
- A missing source tenant or a caller-supplied conflicting tenant is rejected.
  The database trigger derives `tenant_id` before the journal row is written. Its trigger-only helper is not directly executable by `PUBLIC`, `anon`, `authenticated`, or `service_role`, including the explicit `postgres` default-privilege grant to `service_role`.

## Historical data

This migration does not backfill existing journal entries. Existing rows with
`tenant_id IS NULL` remain unchanged until each source is independently traced,
the correct tenant is verified, and a separately approved remediation is designed.
The historical QA sale records that lack payment journal entries are also preserved;
no journal is fabricated for them.

## Validation and rollout

- Run the disposable local Supabase migration replay and SQL behavior tests on the
  exact PR commit.
- Verify the trigger's behavior for payment, manual settlement, Midtrans settlement,
  missing source, conflicting tenant, and branch/tenant mismatch.
- Apply to shared Staging only through the approved migration window after review.
- Verify new authenticated POS payment and settlement flows with read-only database
  reconciliation. Production remains audit-only until separately authorized.

## Release gate

This migration alone does not certify POS E6, Finance reconciliation, tenant isolation,
or Production readiness. Keep `TENANT_ISOLATION_RELEASED=false` and
`PUBLIC_TENANT_ROUTING_RELEASED=false` until their complete acceptance evidence exists.
