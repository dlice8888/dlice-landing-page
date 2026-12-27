# Procurement settlement RPC ACL reconciliation — 2026-12-28

## Exact source/remote inventory

This document records the current Staging source delta after the Domain 07 forward ACL hardening was added.

- Current Staging source before this Domain 07 patch: 184 unique migration versions.
- Current Staging remote applied history: 180 versions.
- Remote-only versions: 0.
- This Domain 07 PR adds one forward migration `20261228120000` (verified evidence object lifecycle and final ACL assertion), bringing source to 185 versions. A duplicate second ACL pin candidate `20261228190000` was preserved outside the executable migration directory because the same assertions now run atomically in `20261228120000`.
- Exact source-only set after this PR: `20261129170000`, `20261223160000`, `20261224120000`, `20261227162100`, `20261228120000`.
- DLC-HQ shared daily SKU capacity `20261222144721` remains an active source migration and is already applied remotely.

## Why the forward ACL migration is required

The isolated CRM and Branch Operations disposable replays first exposed a mismatch between the global callable-RPC ACL test and the focused procurement settlement contract. The focused contract correctly requires the legacy hash-only `procurement_reconcile_supplier_payment(uuid,text,text,uuid)` RPC to be disabled because the replacement `procurement_reconcile_supplier_payment_verified(...)` binds a verified evidence object, MIME type, byte size, provider amount/reference, idempotency and independent Finance assignment.

A read-only query against hosted Staging showed the legacy RPC was still executable by `service_role` (`service_role=true`, `anon=false`, `authenticated=false`). That is a real least-privilege gap, not a test to weaken. The new forward migration revokes EXECUTE from PUBLIC, anon, authenticated and service_role for the legacy hash-only RPC, while leaving the verified-evidence RPC untouched. The global ACL test now explicitly treats this legacy RPC as intentionally disabled, and the focused pgTAP test verifies that it stays disabled.

## Acceptance

- Dedicated pgTAP test asserts the legacy RPC remains present for audit/history but cannot be executed by service_role or client roles; the verified-evidence RPC retains its own separate ACL tests.
- Full disposable replay must pass the global public-function ACL suite plus this focused test.
- The change is not yet applied to hosted Staging; migration application remains a separately approved operation.
- No supplier payment, settlement, Auth identity, tenant membership, release gate or Production data was changed.
