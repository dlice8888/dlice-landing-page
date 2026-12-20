-- Prevent stale online-order payment attempts from remaining pending after a paid decision.
-- Proof-bearing siblings remain pending for manual double-payment review.
-- No-proof sibling attempts are superseded only when a unique paid payment record exists.

ALTER TABLE public.payment_records
  ADD COLUMN IF NOT EXISTS superseded_by_payment_id uuid
    REFERENCES public.payment_records(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS superseded_at timestamptz;

ALTER TABLE public.payment_records
  DROP CONSTRAINT IF EXISTS payment_records_status_check;

ALTER TABLE public.payment_records
  ADD CONSTRAINT payment_records_status_check
  CHECK (status = ANY (ARRAY[
    'unpaid'::text,
    'pending_verification'::text,
    'paid'::text,
    'rejected'::text,
    'refunded'::text,
    'superseded'::text
  ]));

ALTER TABLE public.payment_records
  DROP CONSTRAINT IF EXISTS payment_records_supersession_state_check;

ALTER TABLE public.payment_records
  ADD CONSTRAINT payment_records_supersession_state_check
  CHECK (
    (status = 'superseded' AND superseded_by_payment_id IS NOT NULL AND superseded_at IS NOT NULL)
    OR
    (status <> 'superseded' AND superseded_by_payment_id IS NULL AND superseded_at IS NULL)
  );

CREATE INDEX IF NOT EXISTS payment_records_superseded_by_payment_idx
  ON public.payment_records(superseded_by_payment_id)
  WHERE superseded_by_payment_id IS NOT NULL;

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.payment_records
    WHERE status = 'paid'
    GROUP BY order_id
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'duplicate_paid_payment_records_require_manual_review';
  END IF;
END;
$guard$;

CREATE UNIQUE INDEX IF NOT EXISTS payment_records_one_paid_per_order_idx
  ON public.payment_records(order_id)
  WHERE status = 'paid';

CREATE OR REPLACE FUNCTION public.admin_apply_payment_verification(
  p_order_id uuid,
  p_payment_id uuid,
  p_actor_user_id uuid,
  p_result text,
  p_note text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_old_status text;
  v_operational_status text;
  v_fulfillment_status text;
  v_proof_path text;
  v_payment_status text;
  v_superseded_ids uuid[] := ARRAY[]::uuid[];
  v_closed_pending_attempts integer := 0;
BEGIN
  IF p_result NOT IN ('paid','rejected') THEN
    RAISE EXCEPTION 'Invalid payment result';
  END IF;

  SELECT payment_status, operational_status, fulfillment_status
    INTO v_old_status, v_operational_status, v_fulfillment_status
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND OR v_old_status IN ('paid','refunded','rejected') THEN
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

  IF p_result = 'paid' AND EXISTS (
    SELECT 1 FROM public.payment_records existing_paid
    WHERE existing_paid.order_id = p_order_id
      AND existing_paid.id <> p_payment_id
      AND existing_paid.status = 'paid'
  ) THEN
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
      admin_note = nullif(left(coalesce(p_note,''),500),''),
      updated_at = now()
  WHERE id = p_payment_id;

  IF p_result = 'paid' THEN
    -- Do not discard proof-bearing sibling attempts: they require manual
    -- double-payment review. Only unpaid/no-proof attempts are superseded.
    WITH superseded AS (
      UPDATE public.payment_records
      SET status = 'superseded',
          superseded_by_payment_id = p_payment_id,
          superseded_at = now(),
          admin_note = left(concat_ws(
            '; ',
            nullif(left(coalesce(admin_note,''),300),''),
            'Superseded by approved payment record ' || p_payment_id::text
          ),500),
          updated_at = now()
      WHERE order_id = p_order_id
        AND id <> p_payment_id
        AND (
          status = 'unpaid'
          OR (status = 'pending_verification' AND (proof_storage_path IS NULL OR length(proof_storage_path)=0))
        )
      RETURNING id
    )
    SELECT coalesce(array_agg(id),ARRAY[]::uuid[])
      INTO v_superseded_ids
    FROM superseded;
  ELSE
    -- Rejection closes only pending attempts without proof; proof-bearing
    -- siblings remain visible for a manual double-payment investigation.
    UPDATE public.payment_records
    SET status = 'rejected',
        verified_by = p_actor_user_id,
        verified_at = now(),
        admin_note = 'Closed automatically: the order was resolved by another payment decision.',
        updated_at = now()
    WHERE order_id = p_order_id
      AND id <> p_payment_id
      AND status = 'pending_verification'
      AND (proof_storage_path IS NULL OR length(proof_storage_path)=0);
    GET DIAGNOSTICS v_closed_pending_attempts = ROW_COUNT;
  END IF;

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
     jsonb_build_object(
       'result',p_result,
       'payment_id',p_payment_id,
       'note',left(coalesce(p_note,''),500),
       'superseded_payment_ids',v_superseded_ids,
       'superseded_payment_count',cardinality(v_superseded_ids),
       'closed_pending_no_proof_attempts',v_closed_pending_attempts
     ));

  IF p_result = 'paid' THEN
    UPDATE public.order_reservations
    SET status = 'consumed', updated_at = now()
    WHERE order_id = p_order_id AND status IN ('held_for_verification','active');
  ELSE
    UPDATE public.order_reservations
    SET status = 'released', released_at = now(), updated_at = now()
    WHERE order_id = p_order_id AND status IN ('held_for_verification','active');
  END IF;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_apply_payment_verification(uuid,uuid,uuid,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_apply_payment_verification(uuid,uuid,uuid,text,text)
  TO service_role;

-- Repair only historical no-proof attempts whose order has exactly one paid
-- payment record. Keep a system audit with actor_user_id NULL rather than
-- attributing this retrospective repair to the original payment approver.
WITH candidates AS (
  SELECT pending.id AS pending_id,
         pending.order_id,
         paid.id AS paid_id,
         paid.verified_by AS paid_verified_by,
         paid.verified_at AS paid_verified_at
  FROM public.payment_records pending
  JOIN public.orders o ON o.id = pending.order_id
  JOIN public.payment_records paid
    ON paid.order_id = pending.order_id AND paid.status = 'paid'
  WHERE o.payment_status = 'paid'
    AND pending.status = 'pending_verification'
    AND (pending.proof_storage_path IS NULL OR length(pending.proof_storage_path)=0)
    AND pending.method = paid.method
    AND pending.amount_idr = paid.amount_idr
    AND paid.verified_by IS NOT NULL
    AND paid.verified_at IS NOT NULL
    AND pending.created_at <= paid.verified_at
    AND (
      SELECT count(*) FROM public.payment_records paid_count
      WHERE paid_count.order_id = pending.order_id AND paid_count.status = 'paid'
    ) = 1
),
repaired AS (
  UPDATE public.payment_records pending
  SET status = 'superseded',
      superseded_by_payment_id = candidates.paid_id,
      superseded_at = now(),
      admin_note = left(concat_ws(
        '; ',
        nullif(left(coalesce(pending.admin_note,''),300),''),
        'Reconciled as stale no-proof attempt; order has a unique verified paid payment.'
      ),500),
      updated_at = now()
  FROM candidates
  WHERE pending.id = candidates.pending_id
  RETURNING pending.id,pending.order_id,pending.superseded_by_payment_id,pending.superseded_at
)
INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
SELECT NULL,
       'payment_attempt_superseded_reconciliation',
       'payment_record',
       repaired.id::text,
       jsonb_build_object(
         'order_id',repaired.order_id,
         'superseded_by_payment_id',repaired.superseded_by_payment_id,
         'reason','paid_order_has_exactly_one_paid_record_and_pending_attempt_has_no_proof',
         'source_paid_verified_by',candidates.paid_verified_by,
         'source_paid_verified_at',candidates.paid_verified_at,
         'reconciliation_type','forward_only_staging_migration'
       )
FROM repaired
JOIN candidates ON candidates.pending_id = repaired.id;
