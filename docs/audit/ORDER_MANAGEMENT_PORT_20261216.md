# Order Management owner port — source PR #284 (16 Dec 2026)

## Source inventory
- Source PR: #284, branch `4231cd8c7f89c4d4c7b48a7446e5371cd033c104`, originally based on `68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b`.
- Source PR changed 43 files: 12 migration paths, 3 workflow YAMLs, 21 test paths, and 7 implementation/documentation paths.
- Clean owner branch is based on current Staging `d6a7fc90f3750e7013039cdfa28bf2fc3b0cd9be`.
- This port contains 18 changed files: four unique Order migrations, three SQL contract tests, five new Order contract tests, two Order modules, three updated Order contract tests, and this provenance document.
- This is a partial extraction, not a complete Domain 03 acceptance.

## Migration dependency and collision disposition
The following source migrations are unique Order Management deltas and were not present in Staging migration history at the read-only preflight:
1. `20261214120000_order_queue_stable_keyset_cursor.sql` — adds the cursor overload of `list_unified_order_queue`; Staging already has `unified_order_queue_source`, tenant membership and branch-scope ACL dependencies.
2. `20261214123000_order_branch_failover_primary_preference.sql` — updates primary-first, same-tenant branch failover; Staging already has branch service areas, operating hours/exceptions, capacity slots, product availability/capacity, order reservations and routing decisions.
3. `20261214133000_atomic_online_order_idempotency_forward.sql` — adds `online_order_idempotency` and replaces checkout RPC; Staging already has Owner price policy tables and `dlice_resolve_customer_product_price`. The idempotency table is not yet present and is created by this migration.
4. `20261214140000_order_status_notification_outbox_enqueue.sql` — updates atomic timeline event/outbox enqueue; Staging already has `order_notification_outbox`, `order_timeline_events` and `pos_transition_order_state_atomic`.

Staging read-only catalog checks returned TRUE for all prerequisite tables/functions above, and FALSE for `online_order_idempotency` as expected. The 4 migration files are applied only in disposable replay when CI runs; no Staging migration is applied by this port.

### Shared migration exclusions
- #284 includes #216's historical Cash gate version `20261205100000`, byte-identical to already-applied #279 `20261212063333`; excluded.
- #284 includes #279 Procurement versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063335`, and `20261212070155`; all are applied in Staging; excluded.
- #284 includes shared security/default ACL migration `20261212164649` and canonical tenant display names `20261212192430`; they are not Order-only deltas and remain assigned to their canonical security/SaaS owners.
- Do not merge or replay the original mixed-domain #284 branch.

## Code conflict found — Edge Function must be patched, not copied
A source-vs-Staging comparison of `supabase/functions/dlice-orders/index.ts` shows 263 additions and 42 deletions across 5,364 source lines vs 5,390 Staging lines. The changes include Order-specific queue/timeline/cancellation actions, online checkout idempotency and branch failover, but also cross-domain changes:
- Removes procurement invoice create/prepare/post/payment/reconcile actions and changes Finance/Procurement permission boundaries.
- Removes the kitchen-ticket-to-production-batch action and related selected fields.
- Removes Inventory v2 ledger joins and reconciliation fields.
- Changes HQ permission/Finance HQ helper behavior.
Therefore the source Edge Function file is deliberately NOT copied into this Order owner port. The unique Order action additions must be applied as a narrow function-level patch against current Staging while preserving Procurement, Finance, Kitchen and Inventory behavior. This is a blocking implementation delta for Domain 03 E6.
- `index.html` and `scripts/staging-release-contract-tests.mjs` are also not ported yet; their UI/contract deltas require a separate targeted comparison.

## Acceptance
- Required exact-head quality CI and disposable full migration replay.
- Required Order queue pagination, idempotent checkout, branch failover, notification outbox, cancellation/refund contract tests.
- Required authenticated Order E6: public checkout retry/idempotency, same-tenant branch failover, tenant/branch-scoped operational queue/timeline, cancellation SoD and refund compensation, customer notification consent, and DB reconciliation.
- No Staging migration, fixture or business transaction is modified by this PR.
- Keep PR #284 open until every remaining unique Edge Function/UI/workflow path is ported or explicitly superseded.
