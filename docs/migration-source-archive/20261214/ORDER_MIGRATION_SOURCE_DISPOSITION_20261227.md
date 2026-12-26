# Order migration source disposition — 2026-12-27

This Domain 03 archive preserves only Order Management source variants. The POS historical-cash alias was moved to Finance PR #474.

- `20261129104922_order_management_workflows_modified_candidate.sql`: modified variant of an already-applied migration version. The active `supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql` remains byte-identical to Staging; any required changes must use a new forward migration.
- `20261214120000_order_queue_stable_keyset_cursor_alias.sql`: exact-content alias of canonical applied `20261216194403_order_queue_stable_keyset_cursor.sql`.
- `20261214123000_order_branch_failover_primary_preference_alias.sql`: exact-content alias of canonical applied `20261216194408_order_branch_failover_primary_preference.sql`.
- `20261214133000_atomic_online_order_idempotency_forward_alias.sql`: exact-content alias of canonical applied `20261216194411_atomic_online_order_idempotency_forward.sql`.
- `20261214140000_order_status_notification_outbox_enqueue_alias.sql`: exact-content alias of canonical applied `20261216194413_order_status_notification_outbox_enqueue.sql`.

These archived SQL files are provenance only and are not active migrations. No applied migration is rewritten and no hosted migration is executed.
