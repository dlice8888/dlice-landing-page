-- Public retail checkout must use the Owner-managed customer price policy.
-- The price resolution and immutable order-item snapshot are committed atomically with the order.
-- Forward-only feature migration. Do not apply to staging until migration provenance/replay gates pass.

BEGIN;

ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS price_policy_id uuid
    REFERENCES public.customer_price_policies(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS price_policy_version integer,
  ADD COLUMN IF NOT EXISTS price_customer_type text,
  ADD COLUMN IF NOT EXISTS price_scope text,
  ADD COLUMN IF NOT EXISTS price_effective_from timestamptz,
  ADD COLUMN IF NOT EXISTS price_resolved_at timestamptz,
  ADD COLUMN IF NOT EXISTS price_snapshot jsonb;

ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS order_items_price_customer_type_check,
  ADD CONSTRAINT order_items_price_customer_type_check
    CHECK (price_customer_type IS NULL OR price_customer_type = 'standard'),
  DROP CONSTRAINT IF EXISTS order_items_price_scope_check,
  ADD CONSTRAINT order_items_price_scope_check
    CHECK (price_scope IS NULL OR price_scope IN ('central', 'regional', 'branch')),
  DROP CONSTRAINT IF EXISTS order_items_price_snapshot_check,
  ADD CONSTRAINT order_items_price_snapshot_check
    CHECK (price_snapshot IS NULL OR jsonb_typeof(price_snapshot) = 'object');

COMMENT ON COLUMN public.order_items.price_snapshot IS
  'Immutable checkout-time snapshot of the Owner-managed customer price policy and resolved unit/line price.';
COMMENT ON COLUMN public.order_items.price_policy_id IS
  'Customer price policy row used by the authoritative database checkout transaction.';

-- Once a checkout snapshot exists, even privileged operational code cannot rewrite its price basis.
CREATE OR REPLACE FUNCTION public.dlice_reject_order_item_price_snapshot_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  -- Snapshots are created only by the atomic checkout INSERT. An UPDATE must never
  -- backfill a snapshot onto a historical row or manufacture its evidence.
  IF TG_OP = 'DELETE' THEN
    IF OLD.price_snapshot IS NOT NULL THEN
      RAISE EXCEPTION 'order_item_price_snapshot_immutable' USING ERRCODE = '55000';
    END IF;
    RETURN OLD;
  END IF;

  IF OLD.price_snapshot IS NULL AND NEW.price_snapshot IS NOT NULL THEN
    RAISE EXCEPTION 'order_item_price_snapshot_backfill_forbidden' USING ERRCODE = '55000';
  END IF;

  IF OLD.price_snapshot IS NOT NULL AND (
    NEW.order_id IS DISTINCT FROM OLD.order_id
    OR NEW.product_id IS DISTINCT FROM OLD.product_id
    OR NEW.product_name_snapshot IS DISTINCT FROM OLD.product_name_snapshot
    OR NEW.quantity IS DISTINCT FROM OLD.quantity
    OR NEW.unit_price_idr IS DISTINCT FROM OLD.unit_price_idr
    OR NEW.price_policy_id IS DISTINCT FROM OLD.price_policy_id
    OR NEW.price_policy_version IS DISTINCT FROM OLD.price_policy_version
    OR NEW.price_customer_type IS DISTINCT FROM OLD.price_customer_type
    OR NEW.price_scope IS DISTINCT FROM OLD.price_scope
    OR NEW.price_effective_from IS DISTINCT FROM OLD.price_effective_from
    OR NEW.price_resolved_at IS DISTINCT FROM OLD.price_resolved_at
    OR NEW.price_snapshot IS DISTINCT FROM OLD.price_snapshot
  ) THEN
    RAISE EXCEPTION 'order_item_price_snapshot_immutable' USING ERRCODE = '55000';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_reject_order_item_price_snapshot_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS order_items_price_snapshot_immutable ON public.order_items;
CREATE TRIGGER order_items_price_snapshot_immutable
  BEFORE UPDATE OR DELETE ON public.order_items
  FOR EACH ROW
  EXECUTE FUNCTION public.dlice_reject_order_item_price_snapshot_mutation();

CREATE OR REPLACE FUNCTION public.create_order_with_reservations(
  p_order jsonb,
  p_items jsonb,
  p_tracking_token_hash text
) RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_order_id uuid;
  v_item jsonb;
  v_priced_item jsonb;
  v_price jsonb;
  v_priced_items jsonb := '[]'::jsonb;
  v_product public.products%ROWTYPE;
  v_capacity public.product_capacity%ROWTYPE;
  v_branch public.branches%ROWTYPE;
  v_branch_capacity public.branch_product_capacity%ROWTYPE;
  v_qty integer;
  v_unit_price bigint;
  v_line_total bigint;
  v_subtotal bigint := 0;
  v_now timestamptz := statement_timestamp();
  v_now_local timestamp;
  v_requested_date date;
  v_reserved bigint;
  v_timezone text;
BEGIN
  IF jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) < 1
     OR jsonb_array_length(p_items) > 20 THEN
    RAISE EXCEPTION 'invalid_items' USING ERRCODE = '22023';
  END IF;

  -- Capacity is reserved per product. Reject duplicate lines to prevent over-reservation.
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_items) AS line(value)
     GROUP BY line.value->>'product_id'
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'duplicate_product_line' USING ERRCODE = '22023';
  END IF;

  IF nullif(trim(p_order->>'customer_name'), '') IS NULL
     OR nullif(trim(p_order->>'customer_whatsapp'), '') IS NULL
     OR nullif(trim(p_order->>'requested_date'), '') IS NULL
     OR nullif(trim(p_order->>'requested_time'), '') IS NULL
     OR p_order->>'receiving_method' NOT IN ('pickup', 'delivery') THEN
    RAISE EXCEPTION 'invalid_order' USING ERRCODE = '22023';
  END IF;

  IF p_order->>'receiving_method' = 'delivery'
     AND nullif(trim(p_order->>'delivery_address'), '') IS NULL THEN
    RAISE EXCEPTION 'delivery_address_required' USING ERRCODE = '22023';
  END IF;

  IF p_order->>'receiving_method' = 'pickup'
     AND nullif(trim(p_order->>'delivery_address'), '') IS NOT NULL THEN
    RAISE EXCEPTION 'unexpected_delivery_address' USING ERRCODE = '22023';
  END IF;

  IF p_tracking_token_hash IS NULL OR length(p_tracking_token_hash) <> 64 THEN
    RAISE EXCEPTION 'invalid_tracking_token' USING ERRCODE = '22023';
  END IF;

  IF nullif(p_order->>'branch_id', '') IS NULL THEN
    RAISE EXCEPTION 'branch_required' USING ERRCODE = '22023';
  END IF;

  -- Lock branch and derive the seller tenant from the trusted branch row, never from browser input.
  SELECT *
    INTO v_branch
    FROM public.branches
   WHERE id = (p_order->>'branch_id')::uuid
     AND status = 'active'
     AND accepts_online_orders = true
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'branch_not_online' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(nullif(v_branch.timezone, ''), 'Asia/Jakarta')
    INTO v_timezone;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = v_timezone
  ) THEN
    v_timezone := 'Asia/Jakarta';
  END IF;

  v_requested_date := (p_order->>'requested_date')::date;
  v_now_local := v_now AT TIME ZONE v_timezone;

  IF v_requested_date < v_now_local::date THEN
    RAISE EXCEPTION 'date_in_past' USING ERRCODE = '22023';
  END IF;

  IF v_requested_date = v_now_local::date
     AND v_now_local::time >= coalesce(v_branch.business_day_cutoff, time '18:00') THEN
    RAISE EXCEPTION 'same_day_cutoff_passed' USING ERRCODE = '22023';
  END IF;

  IF p_order->>'receiving_method' = 'pickup' AND NOT v_branch.pickup_enabled THEN
    RAISE EXCEPTION 'branch_method_unavailable' USING ERRCODE = '22023';
  END IF;

  IF p_order->>'receiving_method' = 'delivery' AND NOT v_branch.delivery_enabled THEN
    RAISE EXCEPTION 'branch_method_unavailable' USING ERRCODE = '22023';
  END IF;

  IF v_branch.daily_order_capacity IS NOT NULL
     AND (
       SELECT count(*)
         FROM public.orders o
        WHERE o.branch_id = v_branch.id
          AND o.requested_date = v_requested_date
          AND o.fulfillment_status NOT IN ('cancelled', 'failed')
     ) >= v_branch.daily_order_capacity THEN
    RAISE EXCEPTION 'branch_daily_capacity_exceeded' USING ERRCODE = '22023';
  END IF;

  -- Resolve each line exactly once at a single DB timestamp. Cache the result so inserts
  -- cannot accidentally resolve a different tier if a policy is changed concurrently.
  -- Product order is deterministic to retain the existing capacity-lock ordering.
  FOR v_item IN
    SELECT value
      FROM jsonb_array_elements(p_items)
     ORDER BY value->>'product_id'
  LOOP
    v_qty := coalesce((v_item->>'quantity')::integer, 0);

    IF v_qty < 1 OR v_qty > 100 THEN
      RAISE EXCEPTION 'invalid_quantity' USING ERRCODE = '22023';
    END IF;

    SELECT *
      INTO v_product
      FROM public.products
     WHERE id = (v_item->>'product_id')::uuid
       AND is_active = true;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'product_unavailable_or_price_missing' USING ERRCODE = '22023';
    END IF;

    -- Standard public checkout price comes only from the approved, effective Owner policy.
    -- No legacy products.unit_price_idr fallback is permitted.
    v_price := public.dlice_resolve_customer_product_price(
      v_branch.tenant_id,
      'standard',
      v_branch.id,
      v_product.id,
      v_qty,
      v_now
    );

    v_unit_price := (v_price->>'unitPriceIdr')::bigint;
    v_line_total := (v_price->>'lineTotalIdr')::bigint;

    IF v_unit_price < 0 OR v_unit_price > 2147483647
       OR v_line_total < 0 OR v_line_total > 2147483647 THEN
      RAISE EXCEPTION 'customer_price_out_of_range' USING ERRCODE = '22003';
    END IF;

    SELECT *
      INTO v_capacity
      FROM public.product_capacity
     WHERE product_id = v_product.id
       AND service_date = v_requested_date
     FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'capacity_not_configured' USING ERRCODE = '22023';
    END IF;

    IF v_capacity.capacity - coalesce((
      SELECT sum(r.quantity)
        FROM public.order_reservations r
       WHERE r.product_id = v_product.id
         AND r.service_date = v_requested_date
         AND (
           r.status = 'held_for_verification'
           OR (r.status = 'active' AND r.expires_at > v_now)
         )
    ), 0) < v_qty THEN
      RAISE EXCEPTION 'capacity_exceeded' USING ERRCODE = '22023';
    END IF;

    SELECT *
      INTO v_branch_capacity
      FROM public.branch_product_capacity
     WHERE branch_id = v_branch.id
       AND product_id = v_product.id
       AND service_date = v_requested_date
     FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'branch_capacity_not_configured' USING ERRCODE = '22023';
    END IF;

    SELECT coalesce(sum(r.quantity), 0)
      INTO v_reserved
      FROM public.order_reservations r
     WHERE r.branch_id = v_branch.id
       AND r.product_id = v_product.id
       AND r.service_date = v_requested_date
       AND (
         r.status = 'held_for_verification'
         OR (r.status = 'active' AND r.expires_at > v_now)
       );

    IF v_branch_capacity.capacity - v_reserved < v_qty THEN
      RAISE EXCEPTION 'branch_capacity_exceeded' USING ERRCODE = '22023';
    END IF;

    v_subtotal := v_subtotal + v_line_total;

    v_priced_items := v_priced_items || jsonb_build_array(
      jsonb_build_object('item', v_item, 'price', v_price, 'productName', v_product.name)
    );
  END LOOP;

  IF v_subtotal > 2147483647 THEN
    RAISE EXCEPTION 'order_subtotal_out_of_range' USING ERRCODE = '22003';
  END IF;

  INSERT INTO public.orders (
    branch_id,
    branch_selection_source,
    fulfillment_status,
    tracking_token_hash,
    customer_name,
    customer_whatsapp,
    requested_date,
    requested_time,
    timezone,
    receiving_method,
    delivery_address,
    customer_notes,
    product_subtotal_idr
  ) VALUES (
    v_branch.id,
    coalesce(nullif(p_order->>'branch_selection_source', ''), 'customer_choice'),
    'queued',
    p_tracking_token_hash,
    trim(p_order->>'customer_name'),
    trim(p_order->>'customer_whatsapp'),
    v_requested_date,
    trim(p_order->>'requested_time'),
    v_timezone,
    p_order->>'receiving_method',
    nullif(trim(p_order->>'delivery_address'), ''),
    nullif(trim(p_order->>'customer_notes'), ''),
    v_subtotal::integer
  )
  RETURNING id INTO v_order_id;

  FOR v_priced_item IN
    SELECT value FROM jsonb_array_elements(v_priced_items)
  LOOP
    v_item := v_priced_item->'item';
    v_price := v_priced_item->'price';
    v_qty := (v_item->>'quantity')::integer;

    INSERT INTO public.order_items (
      order_id,
      product_id,
      product_name_snapshot,
      quantity,
      unit_price_idr,
      price_policy_id,
      price_policy_version,
      price_customer_type,
      price_scope,
      price_effective_from,
      price_resolved_at,
      price_snapshot
    ) VALUES (
      v_order_id,
      (v_item->>'product_id')::uuid,
      v_priced_item->>'productName',
      v_qty,
      (v_price->>'unitPriceIdr')::integer,
      (v_price->>'policyId')::uuid,
      (v_price->>'policyVersion')::integer,
      'standard',
      v_price->>'scope',
      (v_price->>'effectiveFrom')::timestamptz,
      v_now,
      jsonb_build_object(
        'sellerTenantId', v_branch.tenant_id,
        'customerType', 'standard',
        'branchId', v_branch.id,
        'productId', (v_item->>'product_id')::uuid,
        'quantity', v_qty,
        'unitPriceIdr', (v_price->>'unitPriceIdr')::bigint,
        'lineTotalIdr', (v_price->>'lineTotalIdr')::bigint,
        'policyId', (v_price->>'policyId')::uuid,
        'policyVersion', (v_price->>'policyVersion')::integer,
        'scope', v_price->>'scope',
        'effectiveFrom', (v_price->>'effectiveFrom')::timestamptz,
        'resolvedAt', v_now
      )
    );

    INSERT INTO public.order_reservations (
      order_id, product_id, service_date, quantity, status, expires_at, branch_id
    ) VALUES (
      v_order_id, (v_item->>'product_id')::uuid, v_requested_date, v_qty, 'active', v_now + interval '15 minutes', v_branch.id
    );
  END LOOP;

  INSERT INTO public.order_status_history (
    order_id, status_type, new_status, note
  ) VALUES (
    v_order_id,
    'operational',
    'received',
    'Order created through public checkout; branch assigned; Owner price policy snapshotted'
  );

  RETURN jsonb_build_object(
    'order_id', v_order_id,
    'branch_id', v_branch.id,
    'subtotal_idr', v_subtotal,
    'reservation_expires_at', v_now + interval '15 minutes'
  );
END;
$function$;

COMMIT;
