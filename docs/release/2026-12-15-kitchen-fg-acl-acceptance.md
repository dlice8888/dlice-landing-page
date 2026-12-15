# Kitchen / Finished Goods ACL Acceptance

Date: 2026-12-15

## Scope

This change pins the execute ACL for `public.pos_resolve_tenant_account_type(uuid)` and adds pgTAP coverage for the POS Finished Goods boundary.

## Security contract

- Revoke PUBLIC and anon execution of the tenant-account resolver.
- Preserve authenticated execution only for the guarded resolver, which performs its own identity, membership and platform-owner checks.
- Keep callable SECURITY DEFINER functions on an empty search_path and prevent anon access.
- Keep service-role-only RPC boundaries explicit; trigger-returning functions are not treated as direct callable RPCs.

## Kitchen / stock boundary

- POS sales consume Finished Goods through the Finished Goods ledger.
- POS sale execution must not consume raw-material stock or inspect confidential recipe/BOM composition.
- Raw-material consumption remains part of authorized production batch completion.
- Production batch outputs are the source of Finished Goods ledger entries.
- Finished Goods ledger events are immutable.

## Validation and release limits

The PR's disposable migration replay, CRM replay, Feature Acceptance/Midtrans contracts and Kitchen KDS Offline contract are independently checked by GitHub Actions. The pgTAP suite is schema/trigger contract coverage; it does not prove authenticated production execution.

Still required before E6: authenticated Owner/Kitchen/branch E2E, production batch completion, Finished Goods output and POS consumption reconciliation, P01-P09 runtime isolation evidence, and transaction-level database reconciliation.

No Staging or Production migration is applied by this PR. No operational fixture or historical stock balance is created. Release gates remain closed until the separate release process proves all required evidence.
