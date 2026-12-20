BEGIN;

-- POS is a customer-facing sales channel. It must resolve an approved Owner
-- policy at the database transaction timestamp; products.unit_price_idr is
-- retained only as legacy catalog metadata and is never a transaction fallback.
ALTER TABLE public.pos_sale_items
  ADD COLUMN IF NOT EXISTS price_policy_id uuid,
  ADD COLUMN IF NOT EXISTS price_policy_version integer,
  ADD COLUMN IF NOT EXISTS price_customer_type text,
  ADD COLUMN IF NOT EXISTS price_scope text,
  ADD COLUMN IF NOT EXISTS price_effective_from timestamptz,
  ADD COLUMN IF NOT EXISTS price_resolved_at timestamptz,
  ADD COLUMN IF NOT EXISTS price_snapshot jsonb;

-- The database may already contain these exact objects from a prior
-- timestamp alias. Guard the canonical forward migration so it can reconcile
-- history without failing on an already-correct Staging schema.
DO $migration$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.pos_sale_items'::regclass
      AND conname='pos_sale_items_price_policy_id_fkey'
  ) THEN
    ALTER TABLE public.pos_sale_items
      ADD CONSTRAINT pos_sale_items_price_policy_id_fkey
      FOREIGN KEY (price_policy_id) REFERENCES public.customer_price_policies(id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.pos_sale_items'::regclass
      AND conname='pos_sale_items_price_snapshot_complete'
  ) THEN
    ALTER TABLE public.pos_sale_items
      ADD CONSTRAINT pos_sale_items_price_snapshot_complete
      CHECK (
        (
          price_policy_id IS NULL
          AND price_policy_version IS NULL
          AND price_customer_type IS NULL
          AND price_scope IS NULL
          AND price_effective_from IS NULL
          AND price_resolved_at IS NULL
          AND price_snapshot IS NULL
        )
        OR
        (
          price_policy_id IS NOT NULL
          AND price_policy_version IS NOT NULL
          AND price_customer_type IN ('standard','reseller')
          AND price_scope IN ('central','regional','branch')
          AND price_effective_from IS NOT NULL
          AND price_resolved_at IS NOT NULL
          AND price_snapshot IS NOT NULL
          AND jsonb_typeof(price_snapshot) = 'object'
        )
      );
  END IF;
END;
$migration$;

CREATE OR REPLACE FUNCTION public.reject_pos_sale_price_snapshot_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.price_policy_id IS NOT NULL THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'POS_PRICE_SNAPSHOT_IMMUTABLE';
    END IF;
    RETURN OLD;
  END IF;

  IF ROW(
    OLD.price_policy_id,
    OLD.price_policy_version,
    OLD.price_customer_type,
    OLD.price_scope,
    OLD.price_effective_from,
    OLD.price_resolved_at,
    OLD.price_snapshot
  ) IS DISTINCT FROM ROW(
    NEW.price_policy_id,
    NEW.price_policy_version,
    NEW.price_customer_type,
    NEW.price_scope,
    NEW.price_effective_from,
    NEW.price_resolved_at,
    NEW.price_snapshot
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'POS_PRICE_SNAPSHOT_IMMUTABLE';
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.reject_pos_sale_price_snapshot_mutation() FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS pos_sale_items_price_snapshot_immutable ON public.pos_sale_items;
CREATE TRIGGER pos_sale_items_price_snapshot_immutable
BEFORE UPDATE OR DELETE ON public.pos_sale_items
FOR EACH ROW EXECUTE FUNCTION public.reject_pos_sale_price_snapshot_mutation();

CREATE OR REPLACE FUNCTION public.erp_create_pos_sale(
  p_branch_id uuid,
  p_shift_id uuid,
  p_items jsonb,
  p_payment_method text,
  p_discount_idr bigint,
  p_customer_reference text,
  p_notes text,
  p_actor_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_branch public.branches%ROWTYPE;
  v_shift public.pos_shifts%ROWTYPE;
  v_item jsonb;
  v_priced_item jsonb;
  v_product public.products%ROWTYPE;
  v_price jsonb;
  v_price_snapshot jsonb;
  v_priced_items jsonb := '[]'::jsonb;
  v_sale_id uuid;
  v_code text;
  v_qty integer;
  v_unit_price bigint;
  v_line_total bigint;
  v_subtotal bigint := 0;
  v_discount bigint := coalesce(p_discount_idr, 0);
  v_sale_total bigint;
  v_item_count integer := 0;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_actor_user_id IS NULL OR p_branch_id IS NULL OR p_shift_id IS NULL
     OR p_discount_idr IS NULL OR v_discount < 0
     OR p_payment_method NOT IN ('cash','bank_transfer','qris','midtrans')
     OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) < 1
     OR jsonb_array_length(p_items) > 50 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'POS_SALE_INPUT_INVALID';
  END IF;

  SELECT * INTO v_branch
  FROM public.branches
  WHERE id = p_branch_id AND status = 'active'
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'branch_not_active';
  END IF;

  IF NOT public.pos_actor_can_access_branch(p_actor_user_id, v_branch.tenant_id, p_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'POS_BRANCH_SCOPE_DENIED';
  END IF;

  SELECT * INTO v_shift
  FROM public.pos_shifts
  WHERE id = p_shift_id
    AND branch_id = p_branch_id
    AND opened_by = p_actor_user_id
    AND status = 'open'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'open_shift_required';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_items) AS line(value)
    GROUP BY line.value ->> 'slug'
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'duplicate_product_line';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_item) <> 'object'
       OR coalesce(v_item ->> 'slug', '') !~ '^[a-z0-9-]{1,80}$'
       OR coalesce(v_item ->> 'quantity', '') !~ '^[1-9][0-9]{0,3}$' THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_item';
    END IF;

    v_qty := (v_item ->> 'quantity')::integer;
    IF v_qty < 1 OR v_qty > 1000 THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_quantity';
    END IF;

    SELECT * INTO v_product
    FROM public.products
    WHERE slug = v_item ->> 'slug' AND is_active IS TRUE
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'product_unavailable';
    END IF;

    -- POS retail always uses the Owner-approved standard customer policy for
    -- the branch tenant. The resolver enforces published catalog membership,
    -- scope precedence, effective dates and quantity eligibility.
    v_price := public.dlice_resolve_customer_product_price(
      v_branch.tenant_id,
      'standard',
      p_branch_id,
      v_product.id,
      v_qty,
      v_now
    );

    v_unit_price := (v_price ->> 'unitPriceIdr')::bigint;
    v_line_total := (v_price ->> 'lineTotalIdr')::bigint;
    IF v_unit_price < 0 OR v_unit_price > 2147483647
       OR v_line_total < 0 OR v_line_total > 9000000000000000 THEN
      RAISE EXCEPTION USING ERRCODE = '22003', MESSAGE = 'customer_price_out_of_range';
    END IF;

    v_subtotal := v_subtotal + v_line_total;
    IF v_subtotal > 9000000000000000 THEN
      RAISE EXCEPTION USING ERRCODE = '22003', MESSAGE = 'pos_sale_subtotal_out_of_range';
    END IF;

    v_priced_items := v_priced_items || jsonb_build_array(jsonb_build_object(
      'productId', v_product.id,
      'productName', v_product.name,
      'quantity', v_qty,
      'price', v_price
    ));
    v_item_count := v_item_count + 1;
  END LOOP;

  IF v_item_count = 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_items';
  END IF;
  IF v_discount > v_subtotal THEN
    RAISE EXCEPTION 'discount_exceeds_subtotal';
  END IF;

  v_sale_total := v_subtotal - v_discount;
  v_sale_id := gen_random_uuid();
  v_code := 'POS-' || v_branch.code || '-' ||
    to_char(v_now AT TIME ZONE coalesce(v_branch.timezone, 'Asia/Jakarta'), 'YYYYMMDD') ||
    '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  INSERT INTO public.pos_sales(
    id, transaction_code, branch_id, shift_id, cashier_user_id,
    subtotal_idr, discount_idr, total_idr, payment_method, payment_status,
    customer_reference, notes
  ) VALUES (
    v_sale_id, v_code, p_branch_id, p_shift_id, p_actor_user_id,
    v_subtotal, v_discount, v_sale_total, p_payment_method, 'pending',
    left(coalesce(p_customer_reference, ''), 120), left(coalesce(p_notes, ''), 500)
  );

  FOR v_priced_item IN SELECT value FROM jsonb_array_elements(v_priced_items) LOOP
    v_price := v_priced_item -> 'price';
    v_price_snapshot := jsonb_build_object(
      'sellerTenantId', v_branch.tenant_id,
      'customerType', 'standard',
      'branchId', p_branch_id,
      'productId', (v_priced_item ->> 'productId')::uuid,
      'quantity', (v_priced_item ->> 'quantity')::integer,
      'unitPriceIdr', (v_price ->> 'unitPriceIdr')::bigint,
      'lineTotalIdr', (v_price ->> 'lineTotalIdr')::bigint,
      'policyId', (v_price ->> 'policyId')::uuid,
      'policyVersion', (v_price ->> 'policyVersion')::integer,
      'scope', v_price ->> 'scope',
      'effectiveFrom', (v_price ->> 'effectiveFrom')::timestamptz,
      'resolvedAt', v_now
    );

    INSERT INTO public.pos_sale_items(
      sale_id, product_id, product_name_snapshot, quantity,
      unit_price_idr, line_total_idr,
      price_policy_id, price_policy_version, price_customer_type,
      price_scope, price_effective_from, price_resolved_at, price_snapshot
    ) VALUES (
      v_sale_id,
      (v_priced_item ->> 'productId')::uuid,
      v_priced_item ->> 'productName',
      (v_priced_item ->> 'quantity')::integer,
      (v_price ->> 'unitPriceIdr')::integer,
      (v_price ->> 'lineTotalIdr')::bigint,
      (v_price ->> 'policyId')::uuid,
      (v_price ->> 'policyVersion')::integer,
      'standard',
      v_price ->> 'scope',
      (v_price ->> 'effectiveFrom')::timestamptz,
      v_now,
      v_price_snapshot
    );
  END LOOP;

  IF p_payment_method = 'cash' THEN
    UPDATE public.pos_shifts
    SET expected_cash_idr = expected_cash_idr + v_sale_total
    WHERE id = p_shift_id;
  END IF;

  INSERT INTO public.admin_audit_logs(actor_user_id, action, entity_type, entity_id, metadata)
  VALUES (
    p_actor_user_id, 'pos_sale_created', 'pos_sale', v_sale_id::text,
    jsonb_build_object(
      'tenant_id', v_branch.tenant_id,
      'branch_id', p_branch_id,
      'transaction_code', v_code,
      'total_idr', v_sale_total,
      'payment_method', p_payment_method,
      'price_policy_snapshots', v_item_count
    )
  );

  RETURN jsonb_build_object(
    'ok', true,
    'sale_id', v_sale_id,
    'transaction_code', v_code,
    'subtotal_idr', v_subtotal,
    'discount_idr', v_discount,
    'total_idr', v_sale_total,
    'items_count', v_item_count
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.erp_create_pos_sale(uuid,uuid,jsonb,text,bigint,text,text,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.erp_get_pos_receipt(
  p_branch_id uuid,
  p_sale_id uuid,
  p_actor_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_existing public.pos_sale_receipts%ROWTYPE;
  v_sale public.pos_sales%ROWTYPE;
  v_snapshot jsonb;
  v_receipt public.pos_sale_receipts%ROWTYPE;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'service_role_required';
  END IF;
  SELECT * INTO v_existing FROM public.pos_sale_receipts
  WHERE sale_id = p_sale_id AND branch_id = p_branch_id;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', true, 'receipt_id', v_existing.id, 'receipt_version', v_existing.receipt_version,
      'snapshot', v_existing.snapshot, 'created_at', v_existing.created_at, 'replayed', true
    );
  END IF;
  SELECT * INTO v_sale FROM public.pos_sales
  WHERE id = p_sale_id AND branch_id = p_branch_id AND payment_status = 'paid'
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'paid_pos_sale_required'; END IF;

  SELECT jsonb_build_object(
    'transaction_code', v_sale.transaction_code,
    'branch_id', v_sale.branch_id,
    'sale_id', v_sale.id,
    'created_at', v_sale.created_at,
    'subtotal_idr', v_sale.subtotal_idr,
    'discount_idr', v_sale.discount_idr,
    'total_idr', v_sale.total_idr,
    'payment_method', v_sale.payment_method,
    'payment_status', v_sale.payment_status,
    'customer_reference', v_sale.customer_reference,
    'items', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'product_name', product_name_snapshot,
        'quantity', quantity,
        'unit_price_idr', unit_price_idr,
        'line_total_idr', line_total_idr,
        'price_snapshot', price_snapshot,
        'modifiers', modifier_snapshot,
        'substitutions', substitution_snapshot
      ) ORDER BY id)
      FROM public.pos_sale_items WHERE sale_id = v_sale.id
    ), '[]'::jsonb),
    'tenders', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'payment_method', payment_method, 'amount_idr', amount_idr, 'reference', reference
      ) ORDER BY tender_sequence)
      FROM public.pos_sale_tenders WHERE sale_id = v_sale.id
    ), jsonb_build_array(jsonb_build_object(
      'payment_method', v_sale.payment_method, 'amount_idr', v_sale.total_idr, 'reference', null
    )))
  ) INTO v_snapshot;

  INSERT INTO public.pos_sale_receipts (sale_id, branch_id, snapshot, created_by)
  VALUES (v_sale.id, v_sale.branch_id, v_snapshot, p_actor_user_id)
  ON CONFLICT (sale_id) DO NOTHING
  RETURNING * INTO v_receipt;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', true, 'receipt_id', v_receipt.id, 'receipt_version', v_receipt.receipt_version,
      'snapshot', v_receipt.snapshot, 'created_at', v_receipt.created_at, 'replayed', false
    );
  END IF;
  SELECT * INTO v_receipt FROM public.pos_sale_receipts
  WHERE sale_id = p_sale_id AND branch_id = p_branch_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'pos_receipt_persist_failed'; END IF;
  RETURN jsonb_build_object(
    'ok', true, 'receipt_id', v_receipt.id, 'receipt_version', v_receipt.receipt_version,
    'snapshot', v_receipt.snapshot, 'created_at', v_receipt.created_at, 'replayed', true
  );
END;
$function$;

COMMIT;
