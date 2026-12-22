-- Expire abandoned online-order reservations without releasing proof under review.
-- Lock order first, matching proof submission and cancellation transaction ordering.
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;

CREATE OR REPLACE FUNCTION public.admin_apply_payment_verification(
  p_order_id uuid,
  p_payment_id uuid,
  p_actor_user_id uuid,
  p_result text,
  p_note text
)
RETURNS boolean
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_old_status text;
  v_operational_status text;
  v_fulfillment_status text;
  v_proof_path text;
  v_payment_status text;
BEGIN
  IF p_result NOT IN ('paid','rejected') THEN
    RAISE EXCEPTION 'Invalid payment result';
  END IF;

  SELECT payment_status, operational_status, fulfillment_status
    INTO v_old_status, v_operational_status, v_fulfillment_status
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND OR v_old_status IN ('paid','refunded') THEN
    RETURN false;
  END IF;

  SELECT status, proof_storage_path
    INTO v_payment_status, v_proof_path
  FROM public.payment_records
  WHERE id = p_payment_id AND order_id = p_order_id
  FOR UPDATE;

  IF NOT FOUND OR v_payment_status <> 'pending_verification' THEN
    RETURN false;
  END IF;

  IF p_result = 'paid' AND (
    v_proof_path IS NULL
    OR length(v_proof_path) = 0
    OR v_operational_status IN ('cancelled','completed')
    OR v_fulfillment_status IN ('failed','cancelled','fulfilled')
    OR (
      EXISTS (SELECT 1 FROM public.order_reservations WHERE order_id = p_order_id)
      AND NOT EXISTS (
        SELECT 1 FROM public.order_reservations
        WHERE order_id = p_order_id AND status = 'held_for_verification'
      )
    )
  ) THEN
    RETURN false;
  END IF;

  UPDATE public.payment_records
  SET status = p_result,
      verified_by = p_actor_user_id,
      verified_at = now(),
      admin_note = nullif(left(coalesce(p_note,''),500),'')
  WHERE id = p_payment_id;

  UPDATE public.orders
  SET payment_status = p_result,
      state_version = state_version + 1,
      updated_at = now()
  WHERE id = p_order_id;

  INSERT INTO public.order_status_history
    (order_id, status_type, old_status, new_status, changed_by, note)
  VALUES
    (p_order_id, 'payment', v_old_status, p_result, p_actor_user_id,
     nullif(left(coalesce(p_note,''),500),''));

  INSERT INTO public.admin_audit_logs
    (actor_user_id, action, entity_type, entity_id, metadata)
  VALUES
    (p_actor_user_id, 'verify_payment', 'order', p_order_id::text,
     jsonb_build_object('result',p_result,'payment_id',p_payment_id,'note',left(coalesce(p_note,''),500)));

  IF p_result = 'paid' THEN
    UPDATE public.order_reservations
    SET status = 'consumed'
    WHERE order_id = p_order_id AND status IN ('held_for_verification','active');
  ELSE
    UPDATE public.order_reservations
    SET status = 'released', released_at = now()
    WHERE order_id = p_order_id AND status IN ('held_for_verification','active');
  END IF;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.expire_stale_order_reservations(p_batch_size integer DEFAULT 250)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_order_id uuid;
  v_routing public.order_branch_routing_decisions%ROWTYPE;
  v_reservation public.order_reservations%ROWTYPE;
  v_expired_count integer;
  v_total integer := 0;
  v_has_routing boolean;
BEGIN
  IF p_batch_size IS NULL OR p_batch_size < 1 OR p_batch_size > 1000 THEN
    RAISE EXCEPTION 'p_batch_size must be between 1 and 1000'
      USING ERRCODE = '22023';
  END IF;

  FOR v_order_id IN
    SELECT o.id
    FROM public.orders o
    WHERE o.payment_status = 'unpaid'
      AND o.operational_status NOT IN ('cancelled','completed')
      AND o.fulfillment_status NOT IN ('failed','cancelled','fulfilled')
      AND EXISTS (
        SELECT 1 FROM public.order_reservations r
        WHERE r.order_id = o.id
          AND r.status = 'active'
          AND r.expires_at <= v_now
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.payment_records p
        WHERE p.order_id = o.id
          AND p.status = 'pending_verification'
          AND p.proof_storage_path IS NOT NULL
      )
    ORDER BY (
      SELECT min(r.expires_at)
      FROM public.order_reservations r
      WHERE r.order_id = o.id AND r.status = 'active' AND r.expires_at <= v_now
    ), o.id
    LIMIT p_batch_size
    FOR UPDATE OF o SKIP LOCKED
  LOOP
    -- The route decision and order are serialized before reservation/capacity rows.
    SELECT * INTO v_routing
    FROM public.order_branch_routing_decisions
    WHERE order_id = v_order_id AND capacity_released_at IS NULL
    FOR UPDATE;
    v_has_routing := FOUND;

    FOR v_reservation IN
      SELECT *
      FROM public.order_reservations
      WHERE order_id = v_order_id
        AND status = 'active'
        AND expires_at <= v_now
      ORDER BY branch_id, product_id, service_date, id
      FOR UPDATE
    LOOP
      IF v_has_routing AND v_reservation.branch_id IS NOT NULL THEN
        UPDATE public.branch_product_capacity
        SET reserved_quantity = greatest(0, reserved_quantity - v_reservation.quantity),
            updated_at = v_now
        WHERE branch_id = v_reservation.branch_id
          AND product_id = v_reservation.product_id
          AND service_date = v_reservation.service_date;
      END IF;
    END LOOP;

    UPDATE public.order_reservations
    SET status = 'expired',
        released_at = v_now,
        updated_at = v_now
    WHERE order_id = v_order_id
      AND status = 'active'
      AND expires_at <= v_now;
    GET DIAGNOSTICS v_expired_count = ROW_COUNT;

    IF v_expired_count > 0 THEN
      INSERT INTO public.order_status_history
        (order_id, status_type, old_status, new_status, changed_by, note)
      VALUES
        (v_order_id, 'reservation', 'active', 'expired', NULL,
         'Online order reservation expired automatically; no payment proof was awaiting verification.');

      IF v_has_routing AND NOT EXISTS (
        SELECT 1 FROM public.order_reservations
        WHERE order_id = v_order_id AND status IN ('active','held_for_verification')
      ) THEN
        IF v_routing.capacity_slot_id IS NOT NULL THEN
          UPDATE public.branch_capacity_slots
          SET reserved_count = greatest(0, reserved_count - 1),
              updated_at = v_now
          WHERE id = v_routing.capacity_slot_id;
        END IF;

        UPDATE public.order_branch_routing_decisions
        SET capacity_released_at = v_now
        WHERE id = v_routing.id AND capacity_released_at IS NULL;
      END IF;

      INSERT INTO public.admin_audit_logs
        (actor_user_id, action, entity_type, entity_id, metadata)
      VALUES
        (NULL, 'online_order_reservation_expired', 'order', v_order_id::text,
         jsonb_build_object('reservation_count',v_expired_count,'expired_at',v_now));
      v_total := v_total + v_expired_count;
    END IF;
  END LOOP;

  RETURN v_total;
END;
$function$;

REVOKE ALL ON FUNCTION public.expire_stale_order_reservations(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_stale_order_reservations(integer)
  TO postgres, service_role;

DO $schedule$
DECLARE
  v_job_id bigint;
BEGIN
  SELECT jobid INTO v_job_id
  FROM cron.job
  WHERE jobname = 'dlice-expire-online-order-reservations';
  IF v_job_id IS NOT NULL THEN
    PERFORM cron.unschedule(v_job_id);
  END IF;
  PERFORM cron.schedule(
    'dlice-expire-online-order-reservations',
    '* * * * *',
    'SELECT public.expire_stale_order_reservations(250);'
  );
END;
$schedule$;
