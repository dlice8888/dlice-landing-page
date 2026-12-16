# Domain 03 — Order Management canonical owner port (2026-12-17)

## Ownership and provenance
- Canonical domain: 03 — Order Management.
- Canonical owner issue: #324.
- Canonical owner PR: #350 (fresh Staging-based port).
- Source candidate: PR #344 head `ef227af88667fe7ee7744ee6127ef23411ab7f44`, originally based on `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`.
- Fresh port base: current Staging `1770fd4c5a195c178d5cdd2cb2f3211e8e4d3575`.
- Old #344 branch is stale; do not merge it directly.

## File-level manifest (24 source paths)
All blob SHAs below were fetched at the exact #344 source head. The fresh owner branch reuses these exact blobs, except this audit note is updated for the current Staging base.

| Path | Blob SHA | Bytes |
|---|---|---:|
| `docs/implementation/ORDER_MANAGEMENT_GAP_IMPLEMENTATION_CONTRACT_2026-12-14.md` | `fa7bfadf405ca44ff47fe53368ffa733e064ffcd` | 14,822 |
| `docs/release/2026-12-14-order-management-shared-security-dependency-replay.md` | `2654522aa3f2eefff3de70f7b53b5e7be960551d` | 2,284 |
| `index.html` | `ced463c3e22275b42784900934dd17ef16adb1d7` | 49,424 |
| `src/order-cancellation-history.mjs` | `09ad465db5b2a00cca705ee38a16683ea3a39a76` | 4,411 |
| `src/supabase-order-workflow-adapter.mjs` | `30c787e0c34b17dd0546f6b1349ace37d3936b34` | 5,736 |
| `supabase/functions/dlice-orders/index.ts` | `d36f790e3c8c09ba4333db9c3676d0bd8f5e2273` | 467,195 |
| `supabase/migrations/20261216120000_order_queue_stable_keyset_cursor.sql` | `2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c` | 3,465 |
| `supabase/migrations/20261216123000_order_branch_failover_primary_preference.sql` | `2ac9e8847d19525328245cb982e53b1e1384e414` | 14,681 |
| `supabase/migrations/20261216133000_atomic_online_order_idempotency_forward.sql` | `df18ffdf417425f37d3e8fe3717487b2634f8dc0` | 13,206 |
| `supabase/migrations/20261216140000_order_status_notification_outbox_enqueue.sql` | `62c6391be8097090101af3a641e5ca446082953d` | 6,796 |
| `supabase/tests/online_order_idempotency.test.sql` | `800ab4aa7d194b0d7ee5f7fd3d00d4f96c3982b9` | 8,120 |
| `supabase/tests/order_branch_failover_contract.test.sql` | `250d242cffccfe95e96499b60181bc4402c97d77` | 6,208 |
| `supabase/tests/order_notification_enqueue_contract.test.sql` | `2503bc9d556c4fc379dfca75306642e881ec793d` | 2,459 |
| `tests/contracts/delivery-proof-private-access-contract.test.mjs` | `0da47943514b181d513cddf2c663b185e09b8f1e` | 2,145 |
| `tests/contracts/online-order-idempotency-contract.test.mjs` | `991be676ef8c37b6d666c346c6a19b1e59c94212` | 2,477 |
| `tests/contracts/order-branch-failover-contract.test.mjs` | `14ad7e654655370aea5bc916c59be8e91d35eb6e` | 1,753 |
| `tests/contracts/order-cancellation-history.test.mjs` | `5a53264ef86604b4159e17b91a642ce32463fcd4` | 8,135 |
| `tests/contracts/order-delivery-branch-failover.test.mjs` | `6cf2d259749f3be3208eaf6f0de8b40c93aba87c` | 2,555 |
| `tests/contracts/order-edge-actions.test.mjs` | `962d6beca0bfb81c2f24540802aaaf2f5fea874c` | 2,200 |
| `tests/contracts/order-management-sql-draft.test.mjs` | `e9e58ba29c1c3f5af26f46b88c9f1b1f51b09854` | 7,662 |
| `tests/contracts/order-queue-stable-keyset-cursor.test.mjs` | `217a4a2f98f0dd6178faff342c4f4fd3d49b0d8c` | 1,941 |
| `tests/contracts/supabase-order-workflow-adapter.test.mjs` | `cc5bfdd5f66831cc3ab00dbd20f4d5805ade15fe` | 4,554 |
| `tests/runtime/dlice-orders-auth-action-probes.mjs` | `d19215702d52d98b8384fc47c861619be0b03472` | 5,384 |

The source PR also had an older audit note at `docs/audit/ORDER_MANAGEMENT_PORT_20261216.md`; it is intentionally replaced by this current-base note rather than copied unchanged.

## Duplicate migration and SQL disposition
The four #344 migrations were compared to the four corresponding #284 source migrations under their `2026121412/13/14` timestamp paths. All four are byte-identical; the change is only the forward timestamped path. Keep one canonical executable source for each behavior: the four `2026121612/13/14` files above. The old versions are not in live Staging history. Current Staging does not contain versions `20261216120000`, `20261216123000`, `20261216133000`, or `20261216140000`.

The Edge Function blob adds the Order action implementation: stable keyset queue cursor, branch-primary preference/failover, atomic online-order idempotency, notification outbox enqueue, and cancellation/refund lifecycle actions. The auth-action inventory assertions advance from 281 to 283. The new and updated contracts are retained with the exact source blobs above.

## Verified prerequisites on Staging
Read-only checks confirmed existing functions for order timeline, cancellation/refund and branch reservation. The 8-argument keyset queue overload, failover wrapper and online-order idempotency schema are supplied by this owner migration set. No Order migration was applied to Staging during this port.

## Acceptance gates
- Exact-head CI on this fresh current-Staging branch.
- Disposable PostgreSQL full migration replay and pgTAP.
- Authenticated runtime order tests, including queue pagination, idempotency replay/mismatch, primary-branch preference/failover and cancellation/refund compensation.
- Only after those pass: sequential merge, apply the four migrations to Staging once, then verify Staging migration history and authenticated browser E2E.
- E6 Order-to-Cash remains NOT PROVEN; do not infer it from migration replay.
