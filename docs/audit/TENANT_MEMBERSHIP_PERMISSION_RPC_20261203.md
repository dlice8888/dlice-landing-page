# Audited tenant membership permission RPCs — 2026-12-03

## Status

Source implementation was merged through PR #201 and applied to staging project `higoadrzxnhzbbwhdbmh` as migration version `20261203183856` (`audited_tenant_membership_permissions`). The migration filename is aligned to the applied version. Production remains untouched.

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

1. Exact staging-based PR #201 passed disposable migration replay, CRM disposable replay, Free quality checks, Feature acceptance/Midtrans contracts, and KDS Offline contracts. The canonical replay ran 26 pgTAP files / 1,788 assertions; the new migration-specific suite was included.
2. Applied migration version `20261203183856`; verified the grant/revoke functions are SECURITY INVOKER with empty search_path, while the hardened assignment function remains SECURITY DEFINER with empty search_path.
3. Verified ACLs: `anon` and `authenticated` cannot execute any of the three RPCs; `service_role` can.
4. Read-only fixture reconciliation confirms the existing Cashier and Approver memberships remain active and no permissions were changed by the migration. Cashier has one active branch assignment; Approver has none and still requires the Finance assignment preflight.
5. The authenticated Reseller E6 runner remains manual-only and has not been dispatched. Do not create Auth users. Run one authenticated POS E6 transaction only after protected staging inputs and preflight pass; verify immutable receipt, tender, KDS, stock, cash reconciliation snapshot, and shift-close snapshot.
6. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## Rollback

Do not attempt to restore permissions by editing rows directly. If the migration must be reverted, prepare a separately reviewed forward migration that revokes EXECUTE and removes or replaces the RPC definitions while preserving immutable audit records. Existing membership state is not automatically restored by a schema rollback.
