BEGIN;

SELECT plan(17);

SELECT has_column('public', 'order_items', 'price_policy_id',
  'Retail order items retain the exact customer price policy row');
SELECT has_column('public', 'order_items', 'price_policy_version',
  'Retail order items retain the policy version');
SELECT has_column('public', 'order_items', 'price_customer_type',
  'Retail order items retain the customer type');
SELECT has_column('public', 'order_items', 'price_scope',
  'Retail order items retain central/regional/branch resolution scope');
SELECT has_column('public', 'order_items', 'price_effective_from',
  'Retail order items retain the policy effective time');
SELECT has_column('public', 'order_items', 'price_resolved_at',
  'Retail order items retain the database resolution timestamp');
SELECT has_column('public', 'order_items', 'price_snapshot',
  'Retail order items retain the immutable structured price snapshot');
SELECT has_trigger('public', 'order_items', 'order_items_price_snapshot_immutable',
  'Resolved checkout price snapshots cannot be rewritten');

SELECT ok(
  position('TG_OP = ''DELETE''' IN pg_get_functiondef(
    'public.dlice_reject_order_item_price_snapshot_mutation()'::regprocedure
  )) > 0
  AND EXISTS (
    SELECT 1 FROM pg_trigger trigger_row
    JOIN pg_class table_row ON table_row.oid = trigger_row.tgrelid
    JOIN pg_namespace namespace_row ON namespace_row.oid = table_row.relnamespace
    WHERE namespace_row.nspname = 'public'
      AND table_row.relname = 'order_items'
      AND trigger_row.tgname = 'order_items_price_snapshot_immutable'
      AND NOT trigger_row.tgisinternal
      AND (trigger_row.tgtype & 2) = 2
      AND (trigger_row.tgtype & 8) = 8
      AND (trigger_row.tgtype & 16) = 16
  ),
  'a persisted checkout price snapshot cannot be deleted'
);

SELECT ok(
  position('NEW.quantity IS DISTINCT FROM OLD.quantity' IN pg_get_functiondef(
    'public.dlice_reject_order_item_price_snapshot_mutation()'::regprocedure
  )) > 0
  AND position('NEW.product_id IS DISTINCT FROM OLD.product_id' IN pg_get_functiondef(
    'public.dlice_reject_order_item_price_snapshot_mutation()'::regprocedure
  )) > 0,
  'snapshot identity, product and quantity cannot diverge from the recorded price basis'
);

SELECT ok(
  position('order_item_price_snapshot_backfill_forbidden' IN pg_get_functiondef(
    'public.dlice_reject_order_item_price_snapshot_mutation()'::regprocedure
  )) > 0,
  'Historical rows cannot receive fabricated price snapshots through UPDATE'
);
SELECT ok(
  position('duplicate_product_line' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'Checkout rejects duplicate product lines that could bypass aggregate capacity'
);

SELECT ok(
  position('dlice_resolve_customer_product_price' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'Public checkout calls the authoritative customer price resolver'
);
SELECT ok(
  position('v_product.unit_price_idr' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) = 0,
  'Public checkout never falls back to the legacy product base price'
);
SELECT ok(
  position('v_branch.tenant_id' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'Seller tenant is derived from the locked branch, not browser input'
);
SELECT ok(
  position('''productId'', (v_item->>''product_id'')::uuid' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'Each item snapshot uses that item product id, not the final loop product'
);
SELECT ok(
  position('price_snapshot' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0
  AND position('price_policy_version' IN pg_get_functiondef(
    'public.create_order_with_reservations(jsonb,jsonb,text)'::regprocedure
  )) > 0,
  'Resolved policy identity and version are persisted with each order item'
);

SELECT * FROM finish();
ROLLBACK;
