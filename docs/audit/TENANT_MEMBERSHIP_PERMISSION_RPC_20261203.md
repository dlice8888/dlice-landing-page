# Audited tenant membership permission RPCs — 2026-12-03

## Status

Source implementation is proposed in PR #199 and is not deployed to staging or production. The migration must pass disposable Supabase replay and the pgTAP suite, then receive review before any staging migration application.

## Permission grant

Function: `public.dlice_set_tenant_member_permissions_audited(uuid, uuid, uuid, jsonb)`

- Callable only by `service_role`; `search_path` is empty.
- Requires an active `admin_profiles.role='owner'` actor whose Auth `raw_app_meta_data.platform_owner` is JSON boolean `true`.
- Requires an active/trial tenant, an active target membership in that tenant, and an active target profile.
- Accepts only the existing permission vocabulary: `orders`, `catalog`, `finance`, `reports`, `settings`, `staff`, `branches`, `inventory`, `procurement`, `pos`, `audit`, `hr`, `production`. Wildcards and unknown values are rejected.
- Deduplicates and sorts permissions. Replays do not write duplicate audit events.
- Writes the previous and next tenant-scoped permission arrays to `admin_audit_logs` in the same transaction.

The Reseller E6 Approver receives only `["finance"]`; the Cashier continues to use the dedicated Cashier/POS-only audited workflow.

## Membership revocation

Function: `public.dlice_revoke_tenant_membership_audited(uuid, uuid, uuid, text)`

- Callable only by `service_role`; `search_path` is empty; the same strict active Owner identity check applies.
- Requires a non-empty, bounded reason and a membership belonging to the specified tenant.
- Prevents removal of the last active `tenant_owner` / `tenant_admin`.
- Serializes administrator revocations per tenant to prevent two concurrent requests from removing each other's final-admin protection.
- Sets only the selected membership to `revoked`, clears its permissions, and retires active/on-leave assignments only for branches belonging to that tenant.
- Writes one audit event in the same transaction. A replay against an already revoked membership returns `changed=false`.

Do not delete Auth users as part of tenant membership cleanup. The separate Reseller E6 fixture pair must remain the only approved cashier/approver pair.

## Owner assignment hardening

The migration also hardens `dlice_save_branch_assignment_audited`: the actor must have an active Owner profile and the Auth app-metadata claim must compare as JSON boolean `true`, not text `"true"`. Execution remains service-role only.

## Validation and rollout

1. Run the disposable local Supabase migration replay and `supabase test db` against the exact PR head.
2. Review the function definitions, ACLs, test output, and migration provenance.
3. Only after review and approval, apply the migration to staging using the repository's approved migration process.
4. Verify the two existing fixture identities and their exact tenant-scoped permissions. Do not create Auth users.
5. Run one authenticated POS E6 transaction only after the Approver preflight and cashier preflight pass; verify immutable receipt, tender, KDS, stock, cash reconciliation snapshot, and shift-close snapshot.
6. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`; do not merge or release as part of this PR.

## Rollback

Do not attempt to restore permissions by editing rows directly. If the migration must be reverted, prepare a separately reviewed forward migration that revokes EXECUTE and removes or replaces the RPC definitions while preserving immutable audit records. Existing membership state is not automatically restored by a schema rollback.
