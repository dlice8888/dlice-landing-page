-- Shared daily SKU quota for DLC-HQ: standard online checkout and POS consume
-- one branch/product/service-date budget. Reseller PO tables are intentionally excluded.
BEGIN;

CREATE TABLE IF NOT EXISTS public.branch_product_daily_capacity_policy (
  branch_id uuid PRIMARY KEY REFERENCES public.branches(id) ON DELETE RESTRICT,
  units_per_sku integer NOT NULL CHECK (units_per_sku > 0),
  service_timezone text NOT NULL DEFAULT 'Asia/Jakarta',
  effective_from date NOT NULL DEFAULT current_date,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.branch_product_daily_capacity_policy ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.branch_product_daily_capacity_policy FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.branch_product_daily_capacity_policy TO service_role;

-- Explicit business rule supplied for DLC-HQ. This is a quota policy, not the
-- branch-wide daily_order_capacity and does not enable online ordering.
INSERT INTO public.branch_product_daily_capacity_policy(branch_id, units_per_sku, service_timezone)
SELECT id, 100, 'Asia/Makassar'
  FROM public.branches
 WHERE id = 'a536c3f4-668d-4877-91a9-e5df2bb7f2ac'
ON CONFLICT (branch_id) DO UPDATE
SET units_per_sku = EXCLUDED.units_per_sku,
    service_timezone = EXCLUDED.service_timezone,
    updated_at = now();

UPDATE public.branches
   SET timezone = 'Asia/Makassar'
 WHERE id = 'a536c3f4-668d-4877-91a9-e5df2bb7f2ac'
   AND timezone IS DISTINCT FROM 'Asia/Makassar';

CREATE OR REPLACE FUNCTION public.dlice_enforce_pos_daily_sku_capacity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_policy integer;
  v_service_date date;
  v_timezone text;
  v_capacity public.branch_product_capacity%ROWTYPE;
  v_used bigint;
BEGIN
  SELECT policy.units_per_sku, policy.service_timezone
    INTO v_policy, v_timezone
    FROM public.branch_product_daily_capacity_policy policy
   WHERE policy.branch_id = (
     SELECT sale.branch_id FROM public.pos_sales sale WHERE sale.id = NEW.sale_id
   );
  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  SELECT coalesce(sale.business_date, (sale.created_at AT TIME ZONE v_timezone)::date)
    INTO v_service_date
    FROM public.pos_sales sale
   WHERE sale.id = NEW.sale_id;

  INSERT INTO public.branch_product_capacity(
    branch_id, product_id, service_date, capacity, reserved_quantity
  )
  SELECT sale.branch_id, NEW.product_id, v_service_date, v_policy, 0
    FROM public.pos_sales sale
   WHERE sale.id = NEW.sale_id
  ON CONFLICT (branch_id, product_id, service_date) DO NOTHING;

  SELECT capacity_row.* INTO v_capacity
    FROM public.branch_product_capacity capacity_row
    JOIN public.pos_sales sale ON sale.branch_id = capacity_row.branch_id
   WHERE sale.id = NEW.sale_id
     AND capacity_row.product_id = NEW.product_id
     AND capacity_row.service_date = v_service_date
   FOR UPDATE OF capacity_row;

  IF NOT FOUND OR v_capacity.capacity <> v_policy THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'branch_capacity_policy_mismatch';
  END IF;

  SELECT coalesce(sum(
    greatest(0, sale_item.quantity - coalesce(refund_totals.refunded_quantity, 0))
  ), 0)
    INTO v_used
    FROM public.pos_sales sale
    JOIN public.pos_sale_items sale_item ON sale_item.sale_id = sale.id
    LEFT JOIN LATERAL (
      SELECT sum(refund_item.quantity)::integer AS refunded_quantity
        FROM public.pos_refund_items refund_item
        JOIN public.refund_records refund ON refund.id = refund_item.refund_id
       WHERE refund_item.sale_item_id = sale_item.id
         AND refund.status = 'processed'
    ) refund_totals ON true
   WHERE sale.branch_id = v_capacity.branch_id
     AND coalesce(sale.business_date, (sale.created_at AT TIME ZONE v_timezone)::date) = v_service_date
     AND sale.payment_status <> 'voided'
     AND sale_item.product_id = NEW.product_id
     AND sale_item.id <> NEW.id;

  v_used := v_used + coalesce((
    SELECT sum(reservation.quantity)
      FROM public.order_reservations reservation
     WHERE reservation.branch_id = v_capacity.branch_id
       AND reservation.product_id = NEW.product_id
       AND reservation.service_date = v_service_date
       AND (
         reservation.status = 'consumed'
         OR reservation.status = 'held_for_verification'
         OR (reservation.status = 'active' AND reservation.expires_at > statement_timestamp())
       )
  ), 0);

  IF v_used + NEW.quantity > v_capacity.capacity THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'branch_daily_sku_capacity_exceeded';
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_enforce_pos_daily_sku_capacity() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER pos_sale_items_daily_sku_capacity
BEFORE INSERT ON public.pos_sale_items
FOR EACH ROW EXECUTE FUNCTION public.dlice_enforce_pos_daily_sku_capacity();

-- A pending POS tender is initially reserved on its creation date. Payment
-- recognition can assign the authoritative business_date later (branch cutoff
-- policy); revalidate the same quota before that date transition is committed.
CREATE OR REPLACE FUNCTION public.dlice_validate_pos_sale_business_date_capacity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_policy integer;
  v_timezone text;
  v_service_date date;
  v_item record;
  v_capacity public.branch_product_capacity%ROWTYPE;
  v_other_pos bigint;
  v_online bigint;
  v_current_sale bigint;
BEGIN
  IF NEW.payment_status NOT IN ('paid','partially_refunded','refunded') THEN
    RETURN NEW;
  END IF;

  SELECT policy.units_per_sku, policy.service_timezone
    INTO v_policy, v_timezone
    FROM public.branch_product_daily_capacity_policy policy
   WHERE policy.branch_id = NEW.branch_id;
  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  v_service_date := coalesce(NEW.business_date, (NEW.created_at AT TIME ZONE v_timezone)::date);

  FOR v_item IN
    SELECT sale_item.product_id, sum(sale_item.quantity)::bigint AS quantity
      FROM public.pos_sale_items sale_item
     WHERE sale_item.sale_id = NEW.id
       AND sale_item.product_id IS NOT NULL
     GROUP BY sale_item.product_id
     ORDER BY sale_item.product_id
  LOOP
    INSERT INTO public.branch_product_capacity(
      branch_id, product_id, service_date, capacity, reserved_quantity
    ) VALUES (NEW.branch_id, v_item.product_id, v_service_date, v_policy, 0)
    ON CONFLICT (branch_id, product_id, service_date) DO NOTHING;

    SELECT * INTO v_capacity
      FROM public.branch_product_capacity
     WHERE branch_id = NEW.branch_id
       AND product_id = v_item.product_id
       AND service_date = v_service_date
     FOR UPDATE;

    IF NOT FOUND OR v_capacity.capacity <> v_policy THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'branch_capacity_policy_mismatch';
    END IF;

    SELECT coalesce(sum(greatest(0, sale_item.quantity - coalesce(refunds.refunded_quantity,0))),0)
      INTO v_other_pos
      FROM public.pos_sales sale
      JOIN public.pos_sale_items sale_item ON sale_item.sale_id = sale.id
      LEFT JOIN LATERAL (
        SELECT sum(refund_item.quantity)::integer AS refunded_quantity
          FROM public.pos_refund_items refund_item
          JOIN public.refund_records refund ON refund.id = refund_item.refund_id
         WHERE refund_item.sale_item_id = sale_item.id
           AND refund.status = 'processed'
      ) refunds ON true
     WHERE sale.branch_id = NEW.branch_id
       AND sale.id <> NEW.id
       AND coalesce(sale.business_date, (sale.created_at AT TIME ZONE v_timezone)::date) = v_service_date
       AND sale.payment_status <> 'voided'
       AND sale_item.product_id = v_item.product_id;

    SELECT coalesce(sum(greatest(0, sale_item.quantity - coalesce(refunds.refunded_quantity,0))),0)
      INTO v_current_sale
      FROM public.pos_sale_items sale_item
      LEFT JOIN LATERAL (
        SELECT sum(refund_item.quantity)::integer AS refunded_quantity
          FROM public.pos_refund_items refund_item
          JOIN public.refund_records refund ON refund.id = refund_item.refund_id
         WHERE refund_item.sale_item_id = sale_item.id
           AND refund.status = 'processed'
      ) refunds ON true
     WHERE sale_item.sale_id = NEW.id
       AND sale_item.product_id = v_item.product_id;

    SELECT coalesce(sum(reservation.quantity),0)
      INTO v_online
      FROM public.order_reservations reservation
     WHERE reservation.branch_id = NEW.branch_id
       AND reservation.product_id = v_item.product_id
       AND reservation.service_date = v_service_date
       AND (
         reservation.status = 'consumed'
         OR reservation.status = 'held_for_verification'
         OR (reservation.status = 'active' AND reservation.expires_at > statement_timestamp())
       );

    IF v_other_pos + v_current_sale + v_online > v_capacity.capacity THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'branch_daily_sku_capacity_exceeded';
    END IF;
  END LOOP;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_validate_pos_sale_business_date_capacity() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER z_pos_sales_daily_sku_capacity
BEFORE UPDATE OF payment_status ON public.pos_sales
FOR EACH ROW EXECUTE FUNCTION public.dlice_validate_pos_sale_business_date_capacity();

-- Forward-only exactly-once checkout built from the current staging function definition.
-- Preserves Owner pricing resolver, immutable price snapshots, duplicate-line rejection,
-- branch-local cutoff, timezone, and locked product/branch capacity checks.
-- Raw 256-bit checkout key is never persisted; only its SHA-256 hash is stored.
CREATE TABLE IF NOT EXISTS public.online_order_idempotency (
  idempotency_key_hash text PRIMARY KEY CHECK (idempotency_key_hash ~ '^[0-9a-f]{64}$'),
  request_fingerprint text NOT NULL CHECK (request_fingerprint ~ '^[0-9a-f]{64}$'),
  order_id uuid NOT NULL UNIQUE REFERENCES public.orders(id) ON DELETE CASCADE,
  response jsonb NOT NULL CHECK (jsonb_typeof(response) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.online_order_idempotency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.online_order_idempotency FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.online_order_idempotency TO service_role;

CREATE OR REPLACE FUNCTION public.create_order_with_reservations(p_order jsonb, p_items jsonb, p_tracking_token_hash text)
 RETURNS jsonb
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
  v_idempotency_key_hash text;
  v_request_fingerprint text;
  v_existing public.online_order_idempotency%ROWTYPE;
  v_response jsonb;
BEGIN
  IF p_order IS NULL OR jsonb_typeof(p_order) <> 'object' THEN
    RAISE EXCEPTION 'invalid_order' USING ERRCODE = '22023';
  END IF;
  v_idempotency_key_hash := lower(nullif(trim(p_order->>'idempotency_key_hash'), ''));
  v_request_fingerprint := lower(nullif(trim(p_order->>'idempotency_request_fingerprint'), ''));
  IF v_idempotency_key_hash IS NULL
     OR v_idempotency_key_hash !~ '^[0-9a-f]{64}$'
     OR v_request_fingerprint IS NULL
     OR v_request_fingerprint !~ '^[0-9a-f]{64}$'
     OR p_tracking_token_hash IS DISTINCT FROM v_idempotency_key_hash THEN
    RAISE EXCEPTION 'invalid_idempotency_key' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_idempotency_key_hash, 0));
  SELECT * INTO v_existing FROM public.online_order_idempotency
   WHERE idempotency_key_hash = v_idempotency_key_hash FOR UPDATE;
  IF FOUND THEN
    IF v_existing.request_fingerprint <> v_request_fingerprint THEN
      RAISE EXCEPTION 'idempotency_key_payload_mismatch' USING ERRCODE = '23505';
    END IF;
    RETURN v_existing.response || jsonb_build_object('idempotent_replay', true);
  END IF;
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

  SELECT coalesce(
    (SELECT policy.service_timezone FROM public.branch_product_daily_capacity_policy policy WHERE policy.branch_id = v_branch.id),
    nullif(v_branch.timezone, ''), 'Asia/Jakarta'
  ) INTO v_timezone;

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

    -- The DLC-HQ branch policy is the authoritative per-branch quota.
    -- Retain the legacy global product cap for branches without that policy;
    -- do not let a cross-branch aggregate cap silently lower DLC-HQ's 100-unit cap.
    IF NOT EXISTS (
      SELECT 1 FROM public.branch_product_daily_capacity_policy policy
       WHERE policy.branch_id = v_branch.id
    ) THEN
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
  
    END IF;

    -- DLC-HQ has an Owner-approved per-SKU daily cap. Materialize its row
    -- lazily so future service dates and newly activated SKUs share the same lock.
    IF EXISTS (
        SELECT 1 FROM public.branch_product_daily_capacity_policy policy
         WHERE policy.branch_id = v_branch.id
      ) THEN
        INSERT INTO public.branch_product_capacity (
          branch_id, product_id, service_date, capacity, reserved_quantity
        )
        SELECT v_branch.id, v_product.id, v_requested_date, policy.units_per_sku, 0
          FROM public.branch_product_daily_capacity_policy policy
         WHERE policy.branch_id = v_branch.id
        ON CONFLICT (branch_id, product_id, service_date) DO NOTHING;
      END IF;
  
  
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

    IF EXISTS (
      SELECT 1 FROM public.branch_product_daily_capacity_policy policy
       WHERE policy.branch_id = v_branch.id
         AND policy.units_per_sku <> v_branch_capacity.capacity
    ) THEN
      RAISE EXCEPTION 'branch_capacity_policy_mismatch' USING ERRCODE = '23514';
    END IF;

    SELECT
      coalesce((
        SELECT sum(r.quantity)
          FROM public.order_reservations r
         WHERE r.branch_id = v_branch.id
           AND r.product_id = v_product.id
           AND r.service_date = v_requested_date
           AND (
             r.status = 'consumed'
             OR r.status = 'held_for_verification'
             OR (r.status = 'active' AND r.expires_at > v_now)
           )
      ), 0)
      + coalesce((
        SELECT sum(greatest(0, si.quantity - coalesce(refunds.refunded_quantity, 0)))
          FROM public.pos_sales s
          JOIN public.pos_sale_items si ON si.sale_id = s.id
          LEFT JOIN LATERAL (
            SELECT sum(ri.quantity)::integer AS refunded_quantity
              FROM public.pos_refund_items ri
              JOIN public.refund_records rr ON rr.id = ri.refund_id
             WHERE ri.sale_item_id = si.id
               AND rr.status = 'processed'
          ) refunds ON true
         WHERE s.branch_id = v_branch.id
           AND coalesce(s.business_date, (s.created_at AT TIME ZONE v_timezone)::date) = v_requested_date
           AND s.payment_status <> 'voided'
           AND si.product_id = v_product.id
      ), 0)
      INTO v_reserved;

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

  v_response := jsonb_build_object(
    'order_id', v_order_id,
    'branch_id', v_branch.id,
    'subtotal_idr', v_subtotal,
    'reservation_expires_at', v_now + interval '15 minutes'
  );
  INSERT INTO public.online_order_idempotency (
    idempotency_key_hash, request_fingerprint, order_id, response
  ) VALUES (
    v_idempotency_key_hash, v_request_fingerprint, v_order_id, v_response
  );
  RETURN v_response || jsonb_build_object('idempotent_replay', false);
END;
$function$;

REVOKE ALL ON FUNCTION public.create_order_with_reservations(jsonb,jsonb,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_order_with_reservations(jsonb,jsonb,text) TO service_role;

COMMIT;
