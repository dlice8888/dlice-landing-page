# Procurement settlement RPC ACL reconciliation — 2026-12-28

## Exact source/remote inventory

This document records the current Staging source delta after the Domain 07 forward ACL hardening was added.

- Current Staging source before this Domain 07 patch: 184 unique migration versions.
- Current Staging remote applied history: 180 versions.
- Remote-only versions: 0.
- This Domain 07 PR adds `20261228190000`, bringing source to 185 versions.
- Exact source-only set after this PR: `20261129170000`, `20261223160000`, `20261224120000`, `20261227162100`, `20261228190000`.
- DLC-HQ shared daily SKU capacity `20261222144721` remains an active source migration and is already applied remotely.

## Why the forward ACL migration is required

The isolated CRM and Branch Operations disposable replays exposed a failing assertion in `default_function_execute_acl.test.sql`: `procurement_reconcile_supplier_payment(uuid,text,text,uuid)` was reported without `service_role EXECUTE`.

A read-only query against hosted Staging confirmed the live function ACL is currently correct:
- owner: `postgres`
- `service_role EXECUTE = true`
- `anon EXECUTE = false`
- `authenticated EXECUTE = false`
- function is SECURITY INVOKER.

The canonical migration `20261212063330_20261211220200_procurement_supplier_payment_settlement.sql` already grants the intended ACL. The new forward migration reasserts that same least-privilege contract after all later migrations and raises an exception if the function is absent or the ACL is not exact. It does not grant any client role and does not change the function body or business data.

## Acceptance

- Dedicated pgTAP test asserts RPC existence, service_role execution and client-role denial.
- Full disposable replay must pass the global public-function ACL suite plus this focused test.
- The change is not yet applied to hosted Staging; migration application remains a separately approved operation.
- No supplier payment, settlement, Auth identity, tenant membership, release gate or Production data was changed.
