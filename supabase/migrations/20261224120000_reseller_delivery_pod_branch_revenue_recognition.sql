BEGIN;

-- Dedicated reseller delivery evidence. Existing delivery_dispatches requires a
-- public.orders row, so reseller orders must not be represented by synthetic
-- buyer orders. This bounded model keeps seller and reseller tenants distinct.
ALTER TABLE public.reseller_sales_orders
  ADD CONSTRAINT reseller_sales_orders_seller_tenant_id_id_key
  UNIQUE (seller_tenant_id, id);

CREATE TABLE public.reseller_order_delivery_dispatches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL,
  seller_branch_id uuid NOT NULL,
  reseller_order_id uuid NOT NULL,
  status text NOT NULL DEFAULT 'created'
    CHECK (status IN ('created','picked_up','in_transit','delivered','failed','cancelled')),
  provider text NOT NULL CHECK (length(btrim(provider)) BETWEEN 2 AND 40),
  tracking_reference text,
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  delivered_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_delivery_dispatch_order_fk
    FOREIGN KEY (seller_tenant_id,reseller_order_id)
    REFERENCES public.reseller_sales_orders(seller_tenant_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_dispatch_branch_fk
    FOREIGN KEY (seller_tenant_id,seller_branch_id)
    REFERENCES public.branches(tenant_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_dispatch_tenant_id_id_key UNIQUE (seller_tenant_id,id),
  CONSTRAINT reseller_delivery_dispatch_idempotency_key UNIQUE (seller_tenant_id,idempotency_key),
  CONSTRAINT reseller_delivery_dispatch_delivered_at_check
    CHECK ((status='delivered') = (delivered_at IS NOT NULL))
);

ALTER TABLE public.reseller_sales_order_items
  ADD CONSTRAINT reseller_sales_order_items_order_id_id_key UNIQUE (order_id,id);

CREATE TABLE public.reseller_order_delivery_dispatch_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL,
  dispatch_id uuid NOT NULL,
  reseller_order_id uuid NOT NULL,
  order_item_id uuid NOT NULL REFERENCES public.reseller_sales_order_items(id) ON DELETE RESTRICT,
  quantity_delivered integer NOT NULL CHECK (quantity_delivered > 0),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_delivery_item_dispatch_fk
    FOREIGN KEY (seller_tenant_id,dispatch_id)
    REFERENCES public.reseller_order_delivery_dispatches(seller_tenant_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_item_order_fk
    FOREIGN KEY (seller_tenant_id,reseller_order_id)
    REFERENCES public.reseller_sales_orders(seller_tenant_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_item_order_line_fk
    FOREIGN KEY (reseller_order_id,order_item_id)
    REFERENCES public.reseller_sales_order_items(order_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_item_dispatch_order_unique UNIQUE (dispatch_id,order_item_id)
);

CREATE TABLE public.reseller_order_delivery_proofs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL,
  dispatch_id uuid NOT NULL,
  proof_type text NOT NULL CHECK (proof_type IN ('photo','signature','recipient_name','otp_verified')),
  storage_object_path text,
  recipient_name text,
  verification_reference text,
  captured_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  captured_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  verified_at timestamptz,
  verified_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_proof_dispatch_fk
    FOREIGN KEY (seller_tenant_id,dispatch_id)
    REFERENCES public.reseller_order_delivery_dispatches(seller_tenant_id,id) ON DELETE RESTRICT,
  CONSTRAINT reseller_delivery_proof_evidence_check CHECK (
    (proof_type='photo' AND storage_object_path IS NOT NULL) OR
    (proof_type='signature' AND storage_object_path IS NOT NULL) OR
    (proof_type='recipient_name' AND length(btrim(coalesce(recipient_name,'')))>=2) OR
    (proof_type='otp_verified' AND length(btrim(coalesce(verification_reference,'')))>=8)
  )
);

CREATE INDEX reseller_delivery_dispatch_order_idx
  ON public.reseller_order_delivery_dispatches(seller_tenant_id,reseller_order_id,status);
CREATE INDEX reseller_delivery_items_order_idx
  ON public.reseller_order_delivery_dispatch_items(seller_tenant_id,reseller_order_id);
CREATE INDEX reseller_delivery_proofs_verified_idx
  ON public.reseller_order_delivery_proofs(seller_tenant_id,dispatch_id,verified_at);

ALTER TABLE public.reseller_order_delivery_dispatches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_delivery_dispatches FORCE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_delivery_dispatch_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_delivery_dispatch_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_delivery_proofs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_delivery_proofs FORCE ROW LEVEL SECURITY;

REVOKE ALL ON public.reseller_order_delivery_dispatches,
  public.reseller_order_delivery_dispatch_items,
  public.reseller_order_delivery_proofs FROM PUBLIC,anon,authenticated;
CREATE POLICY reseller_delivery_dispatch_deny_clients
  ON public.reseller_order_delivery_dispatches FOR ALL TO anon,authenticated
  USING (false) WITH CHECK (false);
CREATE POLICY reseller_delivery_items_deny_clients
  ON public.reseller_order_delivery_dispatch_items FOR ALL TO anon,authenticated
  USING (false) WITH CHECK (false);
CREATE POLICY reseller_delivery_proofs_deny_clients
  ON public.reseller_order_delivery_proofs FOR ALL TO anon,authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT,INSERT,UPDATE ON public.reseller_order_delivery_dispatches TO service_role;
GRANT SELECT,INSERT ON public.reseller_order_delivery_dispatch_items,
  public.reseller_order_delivery_proofs TO service_role;

-- Delivery evidence is append-only. Dispatch status transitions are performed
-- by the trusted delivery adapter; evidence rows cannot be edited or deleted.
CREATE OR REPLACE FUNCTION public.dlice_reject_reseller_delivery_evidence_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$
BEGIN
  RAISE EXCEPTION 'RESELLER_DELIVERY_EVIDENCE_IMMUTABLE' USING ERRCODE='55000';
END;
$$;
CREATE TRIGGER reseller_delivery_items_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_delivery_dispatch_items
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_delivery_evidence_mutation();
CREATE TRIGGER reseller_delivery_proofs_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_delivery_proofs
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_delivery_evidence_mutation();
REVOKE ALL ON FUNCTION public.dlice_reject_reseller_delivery_evidence_mutation() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_reject_reseller_delivery_evidence_mutation() TO service_role;

-- Amount is derived from immutable order-item price snapshots and dispatch
-- quantities. No amount or arbitrary reference is accepted from the caller.
CREATE OR REPLACE FUNCTION public.reseller_recognize_order_fulfillment_from_pod_atomic(
  p_seller_tenant_id uuid,
  p_actor_user_id uuid,
  p_dispatch_id uuid,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
  v_dispatch public.reseller_order_delivery_dispatches%rowtype;
  v_order public.reseller_sales_orders%rowtype;
  v_existing public.reseller_order_fulfillment_recognitions%rowtype;
  v_advance public.finance_chart_of_accounts%rowtype;
  v_revenue public.finance_chart_of_accounts%rowtype;
  v_period_id uuid;
  v_branch_id uuid;
  v_amount bigint;
  v_prior bigint;
  v_now timestamptz := statement_timestamp();
  v_date date;
  v_recognition_id uuid;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_seller_tenant_id IS NULL OR p_actor_user_id IS NULL OR p_dispatch_id IS NULL
     OR length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160 THEN
    RAISE EXCEPTION USING errcode='22023',message='RESELLER_FULFILLMENT_INPUT_INVALID';
  END IF;

  SELECT * INTO v_dispatch
  FROM public.reseller_order_delivery_dispatches
  WHERE seller_tenant_id=p_seller_tenant_id AND id=p_dispatch_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002',message='RESELLER_DELIVERY_DISPATCH_NOT_FOUND';
  END IF;
  IF v_dispatch.status <> 'delivered' OR v_dispatch.delivered_at IS NULL THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_DELIVERY_NOT_CONFIRMED';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.reseller_order_delivery_proofs p
    WHERE p.seller_tenant_id=p_seller_tenant_id AND p.dispatch_id=p_dispatch_id
      AND p.verified_at IS NOT NULL AND p.verified_by IS NOT NULL
      AND p.proof_type IN ('photo','signature','recipient_name','otp_verified')
  ) THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_VERIFIED_POD_REQUIRED';
  END IF;

  SELECT * INTO v_order
  FROM public.reseller_sales_orders
  WHERE id=v_dispatch.reseller_order_id AND seller_tenant_id=p_seller_tenant_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002',message='RESELLER_ORDER_NOT_FOUND';
  END IF;
  IF v_order.payment_status <> 'paid'
     OR v_order.approval_status NOT IN ('approved','not_required')
     OR v_order.pricing_state <> 'finalized' THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_ORDER_NOT_READY_FOR_RECOGNITION';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.branch_assignments ba
    JOIN public.branches b ON b.id=ba.branch_id
    WHERE ba.user_id=p_actor_user_id
      AND ba.branch_id=v_dispatch.seller_branch_id
      AND ba.employment_status='active'
      AND ba.starts_on <= (v_now AT TIME ZONE b.timezone)::date
      AND (ba.ends_on IS NULL OR ba.ends_on >= (v_now AT TIME ZONE b.timezone)::date)
      AND b.tenant_id=p_seller_tenant_id AND b.status='active'
  ) AND NOT EXISTS (
    SELECT 1 FROM auth.users au
    JOIN public.admin_profiles ap ON ap.user_id=au.id
    WHERE au.id=p_actor_user_id AND ap.is_active IS TRUE AND ap.role='owner'
      AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FULFILLMENT_BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  SELECT coalesce(sum(i.quantity_delivered::bigint * oi.unit_price_idr),0)
  INTO v_amount
  FROM public.reseller_order_delivery_dispatch_items i
  JOIN public.reseller_sales_order_items oi
    ON oi.id=i.order_item_id AND oi.order_id=i.reseller_order_id
  WHERE i.seller_tenant_id=p_seller_tenant_id
    AND i.dispatch_id=p_dispatch_id
    AND i.reseller_order_id=v_order.id;
  IF v_amount <= 0 THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_DELIVERED_ITEMS_REQUIRED';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.reseller_order_delivery_dispatch_items current_item
    JOIN public.reseller_sales_order_items oi
      ON oi.id=current_item.order_item_id AND oi.order_id=current_item.reseller_order_id
    WHERE current_item.dispatch_id=p_dispatch_id
    GROUP BY oi.id,oi.quantity
    HAVING (SELECT coalesce(sum(prior_item.quantity_delivered),0)
            FROM public.reseller_order_delivery_dispatch_items prior_item
            JOIN public.reseller_order_delivery_dispatches prior_dispatch
              ON prior_dispatch.id=prior_item.dispatch_id
             AND prior_dispatch.seller_tenant_id=prior_item.seller_tenant_id
            WHERE prior_item.order_item_id=oi.id
              AND prior_dispatch.status='delivered') > oi.quantity
  ) THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_DELIVERED_QUANTITY_EXCEEDS_ORDER';
  END IF;

  SELECT * INTO v_existing
  FROM public.reseller_order_fulfillment_recognitions
  WHERE seller_tenant_id=p_seller_tenant_id AND idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF v_existing.reseller_order_id=v_order.id AND v_existing.amount_idr=v_amount
       AND v_existing.fulfillment_reference=p_dispatch_id::text THEN
      RETURN jsonb_build_object('ok',true,'recognition_id',v_existing.id,'amount_idr',v_existing.amount_idr,'replayed',true);
    END IF;
    RAISE EXCEPTION USING errcode='23505',message='RESELLER_FULFILLMENT_IDEMPOTENCY_CONFLICT';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.reseller_order_fulfillment_recognitions
    WHERE seller_tenant_id=p_seller_tenant_id AND fulfillment_reference=p_dispatch_id::text
  ) THEN
    RAISE EXCEPTION USING errcode='23505',message='RESELLER_DISPATCH_ALREADY_RECOGNIZED';
  END IF;

  SELECT coalesce(sum(amount_idr),0) INTO v_prior
  FROM public.reseller_order_fulfillment_recognitions
  WHERE seller_tenant_id=p_seller_tenant_id AND reseller_order_id=v_order.id;
  IF v_prior+v_amount > v_order.total_idr THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_FULFILLMENT_EXCEEDS_ORDER_TOTAL';
  END IF;

  v_date := (v_dispatch.delivered_at AT TIME ZONE v_order.timezone)::date;
  SELECT id INTO v_period_id FROM public.fiscal_periods
  WHERE starts_on<=v_date AND ends_on>=v_date AND status IN ('open','reopened')
  ORDER BY starts_on DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_FULFILLMENT_FISCAL_PERIOD_NOT_OPEN';
  END IF;

  SELECT a.* INTO v_advance
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_seller_tenant_id AND m.purpose='reseller_customer_advance'
    AND m.is_active AND a.is_active AND a.is_postable AND a.account_nature='liability';
  IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514',message='RESELLER_CUSTOMER_ADVANCE_COA_MAPPING_REQUIRED'; END IF;

  SELECT a.* INTO v_revenue
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_seller_tenant_id AND m.purpose='reseller_sales_revenue'
    AND m.is_active AND a.is_active AND a.is_postable AND a.account_nature='revenue';
  IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514',message='RESELLER_SALES_REVENUE_COA_MAPPING_REQUIRED'; END IF;

  v_branch_id := v_dispatch.seller_branch_id;
  INSERT INTO public.reseller_order_fulfillment_recognitions(
    seller_tenant_id,reseller_order_id,idempotency_key,fulfillment_reference,
    amount_idr,actor_user_id,fulfilled_at
  ) VALUES (
    p_seller_tenant_id,v_order.id,btrim(p_idempotency_key),p_dispatch_id::text,
    v_amount,p_actor_user_id,v_dispatch.delivered_at
  ) RETURNING id INTO v_recognition_id;

  INSERT INTO public.finance_journal_entries(
    entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,
    debit_account,credit_account,amount_idr,description,status,created_by,
    tenant_id,debit_account_id,credit_account_id
  ) VALUES (
    left('RSL-FUL-'||v_order.order_number::text||'-'||replace(v_recognition_id::text,'-',''),60),
    v_period_id,v_branch_id,'reseller_order_fulfillment',v_recognition_id,v_date,
    v_advance.account_name,v_revenue.account_name,v_amount,
    'Reseller verified POD revenue recognition order '||v_order.order_number::text,
    'posted',p_actor_user_id,p_seller_tenant_id,v_advance.id,v_revenue.id
  );

  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(v_order.id,'fulfillment.revenue_recognized',v_order.fulfillment_status,
    CASE WHEN v_prior+v_amount=v_order.total_idr THEN 'delivered' ELSE 'dispatched' END,
    p_actor_user_id,jsonb_build_object('dispatch_id',p_dispatch_id,'recognition_id',v_recognition_id,
      'amount_idr',v_amount,'cumulative_recognized_idr',v_prior+v_amount,'seller_branch_id',v_branch_id));
  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES(p_actor_user_id,'reseller_fulfillment_revenue_recognized','reseller_sales_order',v_order.id::text,
    jsonb_build_object('tenant_id',p_seller_tenant_id,'dispatch_id',p_dispatch_id,
      'recognition_id',v_recognition_id,'amount_idr',v_amount,'seller_branch_id',v_branch_id));

  UPDATE public.reseller_sales_orders
  SET fulfillment_status=CASE WHEN v_prior+v_amount=v_order.total_idr THEN 'delivered' ELSE 'dispatched' END,
      order_status=CASE WHEN v_prior+v_amount=v_order.total_idr THEN 'completed' ELSE order_status END,
      state_version=state_version+1,updated_at=v_now
  WHERE id=v_order.id AND seller_tenant_id=p_seller_tenant_id;

  RETURN jsonb_build_object('ok',true,'recognition_id',v_recognition_id,
    'dispatch_id',p_dispatch_id,'order_id',v_order.id,'amount_idr',v_amount,
    'cumulative_recognized_idr',v_prior+v_amount,'seller_branch_id',v_branch_id,'replayed',false);
END;
$$;
REVOKE ALL ON FUNCTION public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)
  FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reseller_recognize_order_fulfillment_from_pod_atomic(uuid,uuid,uuid,text)
  TO service_role;

COMMIT;
