-- Reseller provisional pricing lifecycle. Forward-only: existing finalized orders remain immutable.
-- Policy effective windows are resolved at persisted cutoff_at; tier 1 must equal standard retail.
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
CREATE SCHEMA IF NOT EXISTS internal;
REVOKE ALL ON SCHEMA internal FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.reseller_sales_orders
  ADD COLUMN IF NOT EXISTS pricing_state text NOT NULL DEFAULT 'finalized',
  ADD COLUMN IF NOT EXISTS cutoff_at timestamptz,
  ADD COLUMN IF NOT EXISTS finalized_at timestamptz,
  ADD COLUMN IF NOT EXISTS finalization_key text,
  ADD COLUMN IF NOT EXISTS approval_status text NOT NULL DEFAULT 'not_required';

ALTER TABLE public.reseller_sales_orders
  ADD CONSTRAINT reseller_sales_orders_pricing_state_check
  CHECK (pricing_state IN ('provisional','finalized')) NOT VALID;

UPDATE public.reseller_sales_orders o
SET cutoff_at = ((o.fulfillment_date - 2)::timestamp AT TIME ZONE o.timezone),
    pricing_state = CASE WHEN EXISTS (
      SELECT 1 FROM public.reseller_order_price_snapshots s WHERE s.order_id=o.id
    ) THEN 'finalized' ELSE 'provisional' END,
    finalized_at = CASE WHEN EXISTS (
      SELECT 1 FROM public.reseller_order_price_snapshots s WHERE s.order_id=o.id
    ) THEN (SELECT max(s.resolved_at) FROM public.reseller_order_price_snapshots s WHERE s.order_id=o.id) ELSE NULL END
WHERE o.cutoff_at IS NULL;

ALTER TABLE public.reseller_sales_orders
  VALIDATE CONSTRAINT reseller_sales_orders_pricing_state_check;

ALTER TABLE public.reseller_sales_orders
  ADD CONSTRAINT reseller_sales_orders_approval_status_check
  CHECK (approval_status IN ('not_required','pending','approved','rejected')) NOT VALID;
ALTER TABLE public.reseller_sales_orders
  VALIDATE CONSTRAINT reseller_sales_orders_approval_status_check;

CREATE UNIQUE INDEX IF NOT EXISTS reseller_order_approvals_order_type_unique
  ON public.reseller_order_approvals(order_id,approval_type);
ALTER TABLE public.reseller_order_approvals
  ADD CONSTRAINT reseller_order_approvals_decision_reason_check
  CHECK (decision='pending' OR length(btrim(coalesce(decision_reason,'')))>=8) NOT VALID;
ALTER TABLE public.reseller_order_approvals
  VALIDATE CONSTRAINT reseller_order_approvals_decision_reason_check;

CREATE OR REPLACE FUNCTION public.dlice_guard_reseller_order_approval_transition()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $approval_guard$
BEGIN
  IF TG_OP='DELETE' THEN
    RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_IMMUTABLE' USING ERRCODE='55000';
  END IF;
  IF OLD.decision<>'pending' THEN
    RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_IMMUTABLE' USING ERRCODE='55000';
  END IF;
  IF NEW.id IS DISTINCT FROM OLD.id OR NEW.order_id IS DISTINCT FROM OLD.order_id
     OR NEW.approval_type IS DISTINCT FROM OLD.approval_type
     OR NEW.requested_by IS DISTINCT FROM OLD.requested_by
     OR NEW.requested_at IS DISTINCT FROM OLD.requested_at
     OR NEW.decision NOT IN ('approved','rejected')
     OR NEW.decided_by IS NULL OR NEW.decided_at IS NULL THEN
    RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_TRANSITION_INVALID' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END;
$approval_guard$;
DROP TRIGGER IF EXISTS reseller_order_approval_immutable ON public.reseller_order_approvals;
CREATE TRIGGER reseller_order_approval_immutable
BEFORE UPDATE OR DELETE ON public.reseller_order_approvals
FOR EACH ROW EXECUTE FUNCTION public.dlice_guard_reseller_order_approval_transition();
REVOKE ALL ON FUNCTION public.dlice_guard_reseller_order_approval_transition() FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE IF NOT EXISTS public.reseller_sales_order_provisional_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  product_name_snapshot text NOT NULL,
  quantity integer NOT NULL CHECK (quantity > 0),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE(order_id, product_id)
);
ALTER TABLE public.reseller_sales_order_provisional_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_sales_order_provisional_items FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.reseller_sales_order_provisional_items FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reseller_sales_order_provisional_items TO service_role;

CREATE INDEX IF NOT EXISTS reseller_sales_orders_due_pricing_idx
  ON public.reseller_sales_orders(cutoff_at, id)
  WHERE pricing_state='provisional';
CREATE UNIQUE INDEX IF NOT EXISTS reseller_sales_orders_finalization_key_unique
  ON public.reseller_sales_orders(finalization_key)
  WHERE finalization_key IS NOT NULL;

CREATE OR REPLACE FUNCTION public.dlice_guard_reseller_payment_before_finalization()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
  IF NEW.payment_status IS DISTINCT FROM OLD.payment_status THEN
    IF OLD.pricing_state <> 'finalized' THEN
      RAISE EXCEPTION 'RESELLER_PRICE_FINALIZATION_REQUIRED' USING ERRCODE='55000';
    END IF;
    IF OLD.approval_status IN ('pending','rejected') THEN
      RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_REQUIRED' USING ERRCODE='55000';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS reseller_payment_requires_finalized_price ON public.reseller_sales_orders;
CREATE TRIGGER reseller_payment_requires_finalized_price
BEFORE UPDATE OF payment_status ON public.reseller_sales_orders
FOR EACH ROW EXECUTE FUNCTION public.dlice_guard_reseller_payment_before_finalization();
REVOKE ALL ON FUNCTION public.dlice_guard_reseller_payment_before_finalization() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_guard_reseller_payment_before_finalization() TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_create_reseller_sales_order_provisional(
  p_actor_user_id uuid, p_reseller_branch_id uuid, p_fulfillment_date date,
  p_items jsonb, p_idempotency_key text, p_customer_reference text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
  v_reseller_tenant_id uuid; v_seller_tenant_id uuid; v_timezone text;
  v_now timestamptz := statement_timestamp(); v_cutoff timestamptz;
  v_order_id uuid; v_order_number bigint; v_payload_hash text;
  v_existing public.reseller_order_idempotency%ROWTYPE;
  v_item jsonb; v_product_id uuid; v_quantity integer; v_product_name text;
  v_count integer := 0;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' OR p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_reseller_branch_id IS NULL OR p_fulfillment_date IS NULL OR jsonb_typeof(p_items)<>'array'
     OR jsonb_array_length(p_items)<1 OR jsonb_array_length(p_items)>50
     OR length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160
     OR (p_customer_reference IS NOT NULL AND length(p_customer_reference)>160) THEN
    RAISE EXCEPTION 'RESELLER_ORDER_INPUT_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT b.tenant_id,b.timezone INTO v_reseller_tenant_id,v_timezone
  FROM public.branches b JOIN public.tenants t ON t.id=b.tenant_id
  WHERE b.id=p_reseller_branch_id AND b.status='active'
    AND t.account_type='reseller' AND t.status IN ('active','trial');
  IF v_reseller_tenant_id IS NULL THEN RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m
    WHERE m.user_id=p_actor_user_id AND m.tenant_id=v_reseller_tenant_id AND m.status='active') THEN
    RAISE EXCEPTION 'ACTIVE_RESELLER_MEMBERSHIP_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m
      WHERE m.user_id=p_actor_user_id AND m.tenant_id=v_reseller_tenant_id
        AND m.status='active' AND m.role IN ('tenant_admin','tenant_owner'))
    AND NOT EXISTS (SELECT 1 FROM public.branch_assignments a
      WHERE a.user_id=p_actor_user_id AND a.branch_id=p_reseller_branch_id
        AND a.employment_status='active'
        AND a.starts_on <= (v_now AT TIME ZONE v_timezone)::date
        AND (a.ends_on IS NULL OR a.ends_on >= (v_now AT TIME ZONE v_timezone)::date)) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501';
  END IF;
  SELECT t.id INTO v_seller_tenant_id FROM public.tenants t
  WHERE t.slug='dlice-default' AND t.account_type='standard' AND t.status IN ('active','trial');
  IF v_seller_tenant_id IS NULL THEN RAISE EXCEPTION 'DLICE_SELLER_TENANT_NOT_CONFIGURED' USING ERRCODE='55000'; END IF;
  IF v_timezone IS NULL OR v_timezone NOT IN ('Asia/Jakarta','Asia/Makassar','Asia/Jayapura') THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_TIMEZONE_INVALID' USING ERRCODE='22023';
  END IF;
  v_cutoff := ((p_fulfillment_date - 2)::timestamp AT TIME ZONE v_timezone);
  v_payload_hash := encode(extensions.digest(jsonb_build_object(
    'branch',p_reseller_branch_id,'fulfillment_date',p_fulfillment_date,
    'items',p_items,'customer_reference',p_customer_reference)::text,'sha256'),'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended(concat_ws(':',v_reseller_tenant_id,p_actor_user_id,p_idempotency_key),0));
  SELECT * INTO v_existing FROM public.reseller_order_idempotency i
  WHERE i.reseller_tenant_id=v_reseller_tenant_id AND i.actor_user_id=p_actor_user_id
    AND i.idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_existing.payload_sha256<>v_payload_hash THEN
      RAISE EXCEPTION 'RESELLER_ORDER_IDEMPOTENCY_MISMATCH' USING ERRCODE='23505';
    END IF;
    SELECT order_number INTO v_order_number FROM public.reseller_sales_orders WHERE id=v_existing.order_id;
    RETURN jsonb_build_object('orderId',v_existing.order_id,'orderNumber',v_order_number,
      'pricingState',(SELECT pricing_state FROM public.reseller_sales_orders WHERE id=v_existing.order_id),'replayed',true);
  END IF;
  IF v_now >= v_cutoff THEN RAISE EXCEPTION 'RESELLER_H2_CUTOFF_PASSED' USING ERRCODE='P0001'; END IF;
  INSERT INTO public.reseller_sales_orders(
    seller_tenant_id,reseller_tenant_id,reseller_branch_id,fulfillment_date,timezone,
    subtotal_idr,total_idr,submitted_by,customer_reference,pricing_state,cutoff_at,approval_status
  ) VALUES(v_seller_tenant_id,v_reseller_tenant_id,p_reseller_branch_id,p_fulfillment_date,v_timezone,
    0,0,p_actor_user_id,nullif(btrim(p_customer_reference),''),'provisional',v_cutoff,'pending')
  RETURNING id,order_number INTO v_order_id,v_order_number;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_item)<>'object'
      OR coalesce(v_item->>'product_id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR coalesce(v_item->>'quantity','') !~ '^[1-9][0-9]{0,5}$' THEN
      RAISE EXCEPTION 'RESELLER_ORDER_ITEM_INVALID' USING ERRCODE='22023';
    END IF;
    v_product_id := (v_item->>'product_id')::uuid; v_quantity := (v_item->>'quantity')::integer;
    IF EXISTS (SELECT 1 FROM public.reseller_sales_order_provisional_items i
      WHERE i.order_id=v_order_id AND i.product_id=v_product_id) THEN
      RAISE EXCEPTION 'RESELLER_ORDER_DUPLICATE_PRODUCT' USING ERRCODE='22023';
    END IF;
    SELECT p.name INTO v_product_name FROM public.products p
    JOIN public.tenant_product_catalog c ON c.product_id=p.id AND c.tenant_id=v_seller_tenant_id
    WHERE p.id=v_product_id AND p.is_active IS TRUE AND c.is_active IS TRUE AND c.mapping_status='approved';
    IF v_product_name IS NULL THEN RAISE EXCEPTION 'RESELLER_PRODUCT_NOT_AVAILABLE' USING ERRCODE='P0002'; END IF;
    INSERT INTO public.reseller_sales_order_provisional_items(order_id,product_id,product_name_snapshot,quantity)
    VALUES(v_order_id,v_product_id,v_product_name,v_quantity);
    v_count:=v_count+1;
  END LOOP;
  INSERT INTO public.reseller_order_events(order_id,event_type,to_status,actor_user_id,metadata)
  VALUES(v_order_id,'order.provisional','submitted',p_actor_user_id,
    jsonb_build_object('item_count',v_count,'pricing_state','provisional','cutoff_at',v_cutoff,'timezone',v_timezone));
  INSERT INTO public.reseller_order_approvals(order_id,approval_type,decision,requested_by,requested_at)
  VALUES(v_order_id,'order','pending',p_actor_user_id,v_now);
  INSERT INTO public.reseller_order_idempotency(reseller_tenant_id,actor_user_id,idempotency_key,payload_sha256,order_id)
  VALUES(v_reseller_tenant_id,p_actor_user_id,p_idempotency_key,v_payload_hash,v_order_id);
  RETURN jsonb_build_object('orderId',v_order_id,'orderNumber',v_order_number,
    'orderStatus','submitted','paymentStatus','unpaid','fulfillmentStatus','unassigned',
    'pricingState','provisional','approvalStatus','pending','cutoffAt',v_cutoff,'totalIdr',null,'replayed',false);
END;
$$;

CREATE TABLE IF NOT EXISTS public.reseller_sales_order_edit_idempotency (
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  idempotency_key text NOT NULL CHECK (length(idempotency_key) BETWEEN 8 AND 160),
  payload_sha256 text NOT NULL,
  state_version integer NOT NULL CHECK (state_version >= 1),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY(order_id,actor_user_id,idempotency_key)
);
ALTER TABLE public.reseller_sales_order_edit_idempotency ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_sales_order_edit_idempotency FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.reseller_sales_order_edit_idempotency FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON public.reseller_sales_order_edit_idempotency TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_edit_reseller_sales_order_provisional(
  p_actor_user_id uuid,p_reseller_branch_id uuid,p_order_id uuid,p_expected_version integer,p_items jsonb,p_idempotency_key text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_order public.reseller_sales_orders%ROWTYPE; v_item jsonb; v_product_id uuid;
  v_quantity integer; v_product_name text; v_count integer:=0; v_payload_hash text;
  v_existing public.reseller_sales_order_edit_idempotency%ROWTYPE;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' OR p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_order FROM public.reseller_sales_orders
  WHERE id=p_order_id AND reseller_branch_id=p_reseller_branch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_ORDER_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160 THEN
    RAISE EXCEPTION 'RESELLER_ORDER_EDIT_IDEMPOTENCY_KEY_INVALID' USING ERRCODE='22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=p_actor_user_id
    AND m.tenant_id=v_order.reseller_tenant_id AND m.status='active') THEN
    RAISE EXCEPTION 'ACTIVE_RESELLER_MEMBERSHIP_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=p_actor_user_id
      AND m.tenant_id=v_order.reseller_tenant_id AND m.status='active' AND m.role IN ('tenant_admin','tenant_owner'))
    AND NOT EXISTS (SELECT 1 FROM public.branch_assignments a WHERE a.user_id=p_actor_user_id
      AND a.branch_id=p_reseller_branch_id AND a.employment_status='active'
      AND a.starts_on <= (statement_timestamp() AT TIME ZONE v_order.timezone)::date
      AND (a.ends_on IS NULL OR a.ends_on >= (statement_timestamp() AT TIME ZONE v_order.timezone)::date)) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501';
  END IF;
  v_payload_hash:=encode(extensions.digest(jsonb_build_object('items',p_items,'expected_version',p_expected_version)::text,'sha256'),'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended(concat_ws(':',p_order_id,p_actor_user_id,p_idempotency_key),0));
  SELECT * INTO v_existing FROM public.reseller_sales_order_edit_idempotency i
  WHERE i.order_id=p_order_id AND i.actor_user_id=p_actor_user_id AND i.idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_existing.payload_sha256<>v_payload_hash THEN
      RAISE EXCEPTION 'RESELLER_ORDER_EDIT_IDEMPOTENCY_MISMATCH' USING ERRCODE='23505';
    END IF;
    RETURN jsonb_build_object('orderId',p_order_id,'pricingState',v_order.pricing_state,
      'stateVersion',v_existing.state_version,'replayed',true);
  END IF;
  IF v_order.pricing_state<>'provisional' OR statement_timestamp()>=v_order.cutoff_at
     OR v_order.state_version<>p_expected_version THEN
    RAISE EXCEPTION 'RESELLER_ORDER_NOT_EDITABLE_OR_STALE' USING ERRCODE='40001';
  END IF;
  IF jsonb_typeof(p_items)<>'array' OR jsonb_array_length(p_items)<1 OR jsonb_array_length(p_items)>50 THEN
    RAISE EXCEPTION 'RESELLER_ORDER_ITEM_INVALID' USING ERRCODE='22023';
  END IF;
  DELETE FROM public.reseller_sales_order_provisional_items WHERE order_id=p_order_id;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_item)<>'object'
      OR coalesce(v_item->>'product_id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR coalesce(v_item->>'quantity','') !~ '^[1-9][0-9]{0,5}$' THEN
      RAISE EXCEPTION 'RESELLER_ORDER_ITEM_INVALID' USING ERRCODE='22023';
    END IF;
    v_product_id:=(v_item->>'product_id')::uuid; v_quantity:=(v_item->>'quantity')::integer;
    IF EXISTS(SELECT 1 FROM public.reseller_sales_order_provisional_items i WHERE i.order_id=p_order_id AND i.product_id=v_product_id) THEN
      RAISE EXCEPTION 'RESELLER_ORDER_DUPLICATE_PRODUCT' USING ERRCODE='22023';
    END IF;
    SELECT p.name INTO v_product_name FROM public.products p
    JOIN public.tenant_product_catalog c ON c.product_id=p.id AND c.tenant_id=v_order.seller_tenant_id
    WHERE p.id=v_product_id AND p.is_active IS TRUE AND c.is_active IS TRUE AND c.mapping_status='approved';
    IF v_product_name IS NULL THEN RAISE EXCEPTION 'RESELLER_PRODUCT_NOT_AVAILABLE' USING ERRCODE='P0002'; END IF;
    INSERT INTO public.reseller_sales_order_provisional_items(order_id,product_id,product_name_snapshot,quantity)
    VALUES(p_order_id,v_product_id,v_product_name,v_quantity); v_count:=v_count+1;
  END LOOP;
  UPDATE public.reseller_sales_orders SET state_version=state_version+1,updated_at=statement_timestamp() WHERE id=p_order_id;
  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(p_order_id,'order.provisional_edited','submitted','submitted',p_actor_user_id,
    jsonb_build_object('item_count',v_count,'state_version',v_order.state_version+1));
  INSERT INTO public.reseller_sales_order_edit_idempotency(order_id,actor_user_id,idempotency_key,payload_sha256,state_version)
  VALUES(p_order_id,p_actor_user_id,p_idempotency_key,v_payload_hash,v_order.state_version+1);
  RETURN jsonb_build_object('orderId',p_order_id,'pricingState','provisional','stateVersion',v_order.state_version+1,'replayed',false);
END;
$$;

CREATE OR REPLACE FUNCTION public.dlice_finalize_reseller_sales_order(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_order public.reseller_sales_orders%ROWTYPE; v_item record; v_policy public.customer_price_policies%ROWTYPE;
  v_reseller_tier1_price bigint; v_standard_tier1_price bigint;
  v_item_id uuid; v_line bigint; v_total bigint:=0; v_count integer:=0; v_actor uuid;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' AND session_user<>'postgres' THEN
    RAISE EXCEPTION 'TRUSTED_FINALIZER_CONTEXT_REQUIRED' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_order FROM public.reseller_sales_orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_ORDER_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_order.pricing_state='finalized' THEN
    RETURN jsonb_build_object('orderId',p_order_id,'pricingState','finalized','totalIdr',v_order.total_idr,'replayed',true);
  END IF;
  IF statement_timestamp()<v_order.cutoff_at THEN
    RAISE EXCEPTION 'RESELLER_CUTOFF_NOT_REACHED' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches b JOIN public.tenants t ON t.id=b.tenant_id
    WHERE b.id=v_order.reseller_branch_id AND b.status='active'
      AND t.id=v_order.reseller_tenant_id AND t.account_type='reseller' AND t.status IN ('active','trial'))
    OR NOT EXISTS (SELECT 1 FROM public.tenants s WHERE s.id=v_order.seller_tenant_id
      AND s.account_type='standard' AND s.status IN ('active','trial')) THEN
    RAISE EXCEPTION 'RESELLER_ORDER_TENANT_OR_BRANCH_INACTIVE' USING ERRCODE='55000';
  END IF;
  FOR v_item IN SELECT * FROM public.reseller_sales_order_provisional_items
    WHERE order_id=p_order_id ORDER BY product_id LOOP
    -- Tier 1 is the buyer retail price; verify parity against the policy effective at the order cutoff.
    SELECT cp.unit_price_idr INTO v_reseller_tier1_price
    FROM public.customer_price_policies cp
    JOIN public.admin_profiles ap ON ap.user_id=cp.created_by AND ap.role='owner' AND ap.is_active IS TRUE
    JOIN auth.users au ON au.id=cp.created_by AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
    WHERE cp.seller_tenant_id=v_order.seller_tenant_id AND cp.customer_type='reseller'
      AND cp.scope='central' AND cp.product_id=v_item.product_id AND cp.min_quantity=1
      AND (cp.max_quantity IS NULL OR cp.max_quantity>=1)
      AND cp.effective_from<=v_order.cutoff_at
      AND (cp.effective_to IS NULL OR cp.effective_to>v_order.cutoff_at)
    ORDER BY cp.effective_from DESC,cp.version DESC LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_PRICE_TIER_NOT_FOUND' USING ERRCODE='P0002'; END IF;

    SELECT cp.unit_price_idr INTO v_standard_tier1_price
    FROM public.customer_price_policies cp
    JOIN public.admin_profiles ap ON ap.user_id=cp.created_by AND ap.role='owner' AND ap.is_active IS TRUE
    JOIN auth.users au ON au.id=cp.created_by AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
    WHERE cp.seller_tenant_id=v_order.seller_tenant_id AND cp.customer_type='standard'
      AND cp.scope='central' AND cp.product_id=v_item.product_id AND cp.min_quantity=1
      AND (cp.max_quantity IS NULL OR cp.max_quantity>=1)
      AND cp.effective_from<=v_order.cutoff_at
      AND (cp.effective_to IS NULL OR cp.effective_to>v_order.cutoff_at)
    ORDER BY cp.effective_from DESC,cp.version DESC LIMIT 1;
    IF NOT FOUND OR v_standard_tier1_price IS DISTINCT FROM v_reseller_tier1_price THEN
      RAISE EXCEPTION 'RESELLER_TIER1_RETAIL_PRICE_PARITY_REQUIRED' USING ERRCODE='55000';
    END IF;

    SELECT cp.* INTO v_policy FROM public.customer_price_policies cp
    JOIN public.admin_profiles ap ON ap.user_id=cp.created_by AND ap.role='owner' AND ap.is_active IS TRUE
    JOIN auth.users au ON au.id=cp.created_by AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
    WHERE cp.seller_tenant_id=v_order.seller_tenant_id AND cp.customer_type='reseller'
      AND cp.scope='central' AND cp.product_id=v_item.product_id
      AND cp.effective_from<=v_order.cutoff_at
      AND (cp.effective_to IS NULL OR cp.effective_to>v_order.cutoff_at)
      AND cp.min_quantity<=v_item.quantity
      AND (cp.max_quantity IS NULL OR cp.max_quantity>=v_item.quantity)
    ORDER BY cp.min_quantity DESC,cp.effective_from DESC,cp.version DESC LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_PRICE_TIER_NOT_FOUND' USING ERRCODE='P0002'; END IF;
    v_line:=v_policy.unit_price_idr*v_item.quantity;
    IF v_line>9000000000000000 OR v_total+v_line>9000000000000000 THEN
      RAISE EXCEPTION 'RESELLER_ORDER_AMOUNT_LIMIT' USING ERRCODE='22003';
    END IF;
    INSERT INTO public.reseller_sales_order_items(order_id,product_id,product_name_snapshot,quantity,unit_price_idr,line_total_idr)
    VALUES(p_order_id,v_item.product_id,v_item.product_name_snapshot,v_item.quantity,v_policy.unit_price_idr,v_line)
    RETURNING id INTO v_item_id;
    INSERT INTO public.reseller_order_price_snapshots(order_id,order_item_id,seller_tenant_id,policy_id,policy_version,
      policy_scope,quantity,unit_price_idr,line_total_idr)
    VALUES(p_order_id,v_item_id,v_order.seller_tenant_id,v_policy.id,v_policy.version,v_policy.scope,
      v_item.quantity,v_policy.unit_price_idr,v_line);
    v_total:=v_total+v_line; v_count:=v_count+1;
  END LOOP;
  IF v_count=0 THEN RAISE EXCEPTION 'RESELLER_ORDER_ITEMS_REQUIRED' USING ERRCODE='22023'; END IF;
  v_actor:=v_order.submitted_by;
  UPDATE public.reseller_sales_orders SET subtotal_idr=v_total,total_idr=v_total,
    pricing_state='finalized',finalized_at=statement_timestamp(),
    finalization_key=coalesce(finalization_key,'cutoff:'||id::text),
    state_version=state_version+1,updated_at=statement_timestamp()
  WHERE id=p_order_id;
  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(p_order_id,'order.price_finalized','submitted','submitted',v_actor,
    jsonb_build_object('item_count',v_count,'total_idr',v_total,'cutoff_at',v_order.cutoff_at,
      'finalized_at',statement_timestamp(),'policy_resolution','owner_authored_effective_highest_tier'));
  DELETE FROM public.reseller_sales_order_provisional_items WHERE order_id=p_order_id;
  RETURN jsonb_build_object('orderId',p_order_id,'pricingState','finalized','totalIdr',v_total,'replayed',false);
END;
$$;

CREATE OR REPLACE FUNCTION public.dlice_finalize_due_reseller_sales_orders(p_limit integer DEFAULT 100)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_order_id uuid; v_done integer:=0; v_results jsonb:='[]'::jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' AND session_user<>'postgres' THEN
    RAISE EXCEPTION 'TRUSTED_FINALIZER_CONTEXT_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>500 THEN RAISE EXCEPTION 'INVALID_BATCH_LIMIT' USING ERRCODE='22023'; END IF;
  FOR v_order_id IN SELECT id FROM public.reseller_sales_orders
    WHERE pricing_state='provisional' AND cutoff_at<=statement_timestamp()
    ORDER BY cutoff_at,id LIMIT p_limit FOR UPDATE SKIP LOCKED LOOP
    BEGIN
      v_results:=v_results||jsonb_build_array(public.dlice_finalize_reseller_sales_order(v_order_id));
      v_done:=v_done+1;
    EXCEPTION WHEN OTHERS THEN
      v_results:=v_results||jsonb_build_array(jsonb_build_object('orderId',v_order_id,'error',SQLERRM));
    END;
  END LOOP;
  RETURN jsonb_build_object('finalizedCount',v_done,'failedCount',jsonb_array_length(v_results)-v_done,'orders',v_results);
END;
$$;

CREATE TABLE IF NOT EXISTS internal.reseller_cutoff_finalizer_runs (
  run_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  started_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  finished_at timestamptz,
  status text NOT NULL DEFAULT 'running' CHECK (status IN ('running','succeeded','partial_failure','failed')),
  finalized_count integer NOT NULL DEFAULT 0 CHECK (finalized_count>=0),
  failed_count integer NOT NULL DEFAULT 0 CHECK (failed_count>=0),
  result jsonb,
  error_message text,
  executor_role name NOT NULL DEFAULT session_user
);
CREATE INDEX IF NOT EXISTS reseller_cutoff_finalizer_runs_started_at_idx
  ON internal.reseller_cutoff_finalizer_runs(started_at DESC);
ALTER TABLE internal.reseller_cutoff_finalizer_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE internal.reseller_cutoff_finalizer_runs FORCE ROW LEVEL SECURITY;
REVOKE ALL ON internal.reseller_cutoff_finalizer_runs FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION internal.run_reseller_cutoff_finalizer(p_limit integer DEFAULT 100)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE v_run_id bigint; v_result jsonb; v_finalized integer:=0; v_failed integer:=0;
BEGIN
  IF session_user<>'postgres' THEN
    RAISE EXCEPTION 'POSTGRES_SCHEDULER_CONTEXT_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>500 THEN
    RAISE EXCEPTION 'INVALID_BATCH_LIMIT' USING ERRCODE='22023';
  END IF;
  INSERT INTO internal.reseller_cutoff_finalizer_runs DEFAULT VALUES RETURNING run_id INTO v_run_id;
  DELETE FROM internal.reseller_cutoff_finalizer_runs WHERE started_at<clock_timestamp()-interval '30 days';
  BEGIN
    v_result:=public.dlice_finalize_due_reseller_sales_orders(p_limit);
    v_finalized:=coalesce((v_result->>'finalizedCount')::integer,0);
    v_failed:=coalesce((v_result->>'failedCount')::integer,0);
    UPDATE internal.reseller_cutoff_finalizer_runs
    SET finished_at=clock_timestamp(),
        status=CASE WHEN v_failed=0 THEN 'succeeded' ELSE 'partial_failure' END,
        finalized_count=v_finalized,failed_count=v_failed,result=v_result
    WHERE run_id=v_run_id;
    RETURN jsonb_build_object('runId',v_run_id,'status',CASE WHEN v_failed=0 THEN 'succeeded' ELSE 'partial_failure' END,
      'finalizedCount',v_finalized,'failedCount',v_failed);
  EXCEPTION WHEN OTHERS THEN
    UPDATE internal.reseller_cutoff_finalizer_runs
    SET finished_at=clock_timestamp(),status='failed',failed_count=1,
        error_message=left(SQLSTATE||':'||SQLERRM,1000)
    WHERE run_id=v_run_id;
    RETURN jsonb_build_object('runId',v_run_id,'status','failed','error',SQLSTATE);
  END;
END;
$fn$;
REVOKE ALL ON FUNCTION internal.run_reseller_cutoff_finalizer(integer) FROM PUBLIC,anon,authenticated,service_role;

DO $job$
DECLARE v_job_id bigint;
BEGIN
  SELECT jobid INTO v_job_id FROM cron.job WHERE jobname='dlice-reseller-cutoff-finalizer';
  IF v_job_id IS NOT NULL THEN PERFORM cron.unschedule(v_job_id); END IF;
  PERFORM cron.schedule(
    'dlice-reseller-cutoff-finalizer',
    '* * * * *',
    'SELECT internal.run_reseller_cutoff_finalizer(100);'
  );
END;
$job$;

CREATE OR REPLACE FUNCTION public.dlice_list_reseller_order_approvals(
  p_actor_user_id uuid,p_limit integer DEFAULT 50
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $approval_list$
DECLARE v_rows jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' OR p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_APPROVAL_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>100 THEN
    RAISE EXCEPTION 'RESELLER_APPROVAL_LIMIT_INVALID' USING ERRCODE='22023';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.admin_profiles ap JOIN auth.users au ON au.id=ap.user_id
    WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
      AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) THEN RAISE EXCEPTION 'ACTIVE_PLATFORM_OWNER_REQUIRED' USING ERRCODE='42501'; END IF;

  SELECT coalesce(jsonb_agg(q.row_data ORDER BY q.requested_at),'[]'::jsonb) INTO v_rows
  FROM (
    SELECT a.requested_at,jsonb_build_object(
      'approval_id',a.id,'order_id',o.id,'order_number',o.order_number,
      'reseller_tenant',t.legal_name,'reseller_tenant_slug',t.slug,
      'branch_code',b.code,'branch_name',b.name,
      'fulfillment_date',o.fulfillment_date,'cutoff_at',o.cutoff_at,
      'total_idr',o.total_idr,'submitted_at',o.submitted_at,
      'requested_by',a.requested_by,'requested_at',a.requested_at,
      'items',(SELECT coalesce(jsonb_agg(jsonb_build_object(
        'product_name',i.product_name_snapshot,'quantity',i.quantity,
        'unit_price_idr',i.unit_price_idr,'line_total_idr',i.line_total_idr
      ) ORDER BY i.created_at),'[]'::jsonb)
      FROM public.reseller_sales_order_items i WHERE i.order_id=o.id)
    ) AS row_data
    FROM public.reseller_order_approvals a
    JOIN public.reseller_sales_orders o ON o.id=a.order_id
    JOIN public.tenants t ON t.id=o.reseller_tenant_id
    JOIN public.branches b ON b.id=o.reseller_branch_id
    WHERE a.approval_type='order' AND a.decision='pending'
      AND o.pricing_state='finalized' AND o.approval_status='pending'
    ORDER BY a.requested_at
    LIMIT p_limit
  ) q;
  RETURN jsonb_build_object('approvals',v_rows);
END;
$approval_list$;

CREATE OR REPLACE FUNCTION public.dlice_decide_reseller_order_approval(
  p_actor_user_id uuid,p_order_id uuid,p_decision text,p_reason text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $approval_decide$
DECLARE v_order public.reseller_sales_orders%ROWTYPE; v_approval public.reseller_order_approvals%ROWTYPE;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
    RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_actor_user_id IS NULL OR p_order_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approved','rejected')
     OR length(btrim(coalesce(p_reason,'')))<8 OR length(btrim(p_reason))>1000 THEN
    RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_INPUT_INVALID' USING ERRCODE='22023';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.admin_profiles ap JOIN auth.users au ON au.id=ap.user_id
    WHERE ap.user_id=p_actor_user_id AND ap.role='owner' AND ap.is_active IS TRUE
      AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
  ) THEN RAISE EXCEPTION 'ACTIVE_PLATFORM_OWNER_REQUIRED' USING ERRCODE='42501'; END IF;

  SELECT * INTO v_order FROM public.reseller_sales_orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_ORDER_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_order.pricing_state<>'finalized' THEN
    RAISE EXCEPTION 'RESELLER_PRICE_FINALIZATION_REQUIRED' USING ERRCODE='55000';
  END IF;
  SELECT * INTO v_approval FROM public.reseller_order_approvals
  WHERE order_id=p_order_id AND approval_type='order' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_approval.decision<>'pending' THEN
    IF v_approval.decision=p_decision AND v_approval.decided_by=p_actor_user_id
       AND v_approval.decision_reason=btrim(p_reason) THEN
      RETURN jsonb_build_object('orderId',p_order_id,'decision',v_approval.decision,'replayed',true);
    END IF;
    RAISE EXCEPTION 'RESELLER_ORDER_APPROVAL_ALREADY_DECIDED' USING ERRCODE='23505';
  END IF;

  UPDATE public.reseller_order_approvals
  SET decision=p_decision,decided_by=p_actor_user_id,decision_reason=btrim(p_reason),decided_at=statement_timestamp()
  WHERE id=v_approval.id;
  UPDATE public.reseller_sales_orders
  SET approval_status=p_decision,updated_at=statement_timestamp()
  WHERE id=p_order_id;
  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(p_order_id,CASE WHEN p_decision='approved' THEN 'order.approved' ELSE 'order.rejected' END,
    'pending',p_decision,p_actor_user_id,jsonb_build_object('approval_id',v_approval.id,'reason',left(btrim(p_reason),1000)));
  RETURN jsonb_build_object('orderId',p_order_id,'decision',p_decision,'replayed',false);
END;
$approval_decide$;

REVOKE ALL ON FUNCTION public.dlice_list_reseller_order_approvals(uuid,integer) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_decide_reseller_order_approval(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_list_reseller_order_approvals(uuid,integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_decide_reseller_order_approval(uuid,uuid,text,text) TO service_role;
REVOKE ALL ON FUNCTION public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_edit_reseller_sales_order_provisional(uuid,uuid,uuid,integer,jsonb,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_finalize_reseller_sales_order(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dlice_finalize_due_reseller_sales_orders(integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_reseller_sales_order_provisional(uuid,uuid,date,jsonb,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_edit_reseller_sales_order_provisional(uuid,uuid,uuid,integer,jsonb,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_finalize_reseller_sales_order(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.dlice_finalize_due_reseller_sales_orders(integer) TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_list_reseller_sales_orders(
  p_actor_user_id uuid,p_reseller_branch_id uuid,p_limit integer DEFAULT 50
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_tenant uuid; v_timezone text; v_orders jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','')<>'service_role' OR p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>100 THEN RAISE EXCEPTION 'RESELLER_ORDER_LIMIT_INVALID' USING ERRCODE='22023'; END IF;
  SELECT b.tenant_id,b.timezone INTO v_tenant,v_timezone FROM public.branches b
  JOIN public.tenants t ON t.id=b.tenant_id
  WHERE b.id=p_reseller_branch_id AND b.status='active' AND t.account_type='reseller' AND t.status IN ('active','trial');
  IF v_tenant IS NULL THEN RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=p_actor_user_id AND m.tenant_id=v_tenant AND m.status='active')
    OR (NOT EXISTS(SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=p_actor_user_id AND m.tenant_id=v_tenant AND m.status='active' AND m.role IN ('tenant_admin','tenant_owner'))
      AND NOT EXISTS(SELECT 1 FROM public.branch_assignments a WHERE a.user_id=p_actor_user_id AND a.branch_id=p_reseller_branch_id
        AND a.employment_status='active' AND a.starts_on<=(statement_timestamp() AT TIME ZONE v_timezone)::date
        AND (a.ends_on IS NULL OR a.ends_on>=(statement_timestamp() AT TIME ZONE v_timezone)::date))) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501';
  END IF;
  SELECT coalesce(jsonb_agg(row_data ORDER BY submitted_at DESC),'[]'::jsonb) INTO v_orders
  FROM (
    SELECT o.submitted_at,jsonb_build_object(
      'id',o.id,'order_number',o.order_number,'fulfillment_date',o.fulfillment_date,
      'order_status',o.order_status,'payment_status',o.payment_status,
      'fulfillment_status',o.fulfillment_status,'state_version',o.state_version,'pricing_state',o.pricing_state,'approval_status',o.approval_status,
      'cutoff_at',o.cutoff_at,'finalized_at',o.finalized_at,
      'subtotal_idr',CASE WHEN o.pricing_state='finalized' THEN o.subtotal_idr ELSE NULL END,
      'total_idr',CASE WHEN o.pricing_state='finalized' THEN o.total_idr ELSE NULL END,
      'currency',o.currency,'submitted_at',o.submitted_at,
      'items',CASE WHEN o.pricing_state='finalized' THEN
        (SELECT coalesce(jsonb_agg(jsonb_build_object('product_id',i.product_id,'product_name',i.product_name_snapshot,'quantity',i.quantity,
          'unit_price_idr',i.unit_price_idr,'line_total_idr',i.line_total_idr) ORDER BY i.created_at),'[]'::jsonb)
         FROM public.reseller_sales_order_items i WHERE i.order_id=o.id)
        ELSE
        (SELECT coalesce(jsonb_agg(jsonb_build_object('product_id',i.product_id,'product_name',i.product_name_snapshot,'quantity',i.quantity,
          'unit_price_idr',NULL,'line_total_idr',NULL) ORDER BY i.created_at),'[]'::jsonb)
         FROM public.reseller_sales_order_provisional_items i WHERE i.order_id=o.id)
      END
    ) AS row_data
    FROM public.reseller_sales_orders o
    WHERE o.reseller_tenant_id=v_tenant AND o.reseller_branch_id=p_reseller_branch_id
    ORDER BY o.submitted_at DESC LIMIT p_limit
  ) rows;
  RETURN jsonb_build_object('branch_id',p_reseller_branch_id,'orders',v_orders);
END;
$$;
REVOKE ALL ON FUNCTION public.dlice_list_reseller_sales_orders(uuid,uuid,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_list_reseller_sales_orders(uuid,uuid,integer) TO service_role;
