-- D'Lice reseller outbound sales orders.
-- Creates a separate reseller-to-seller order aggregate; never reuses Procurement purchase_orders.
-- Forward-only; replay locally before any staging migration.

BEGIN;

CREATE TABLE IF NOT EXISTS public.reseller_sales_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  order_number bigint GENERATED ALWAYS AS IDENTITY,
  fulfillment_date date NOT NULL,
  timezone text NOT NULL,
  order_status text NOT NULL DEFAULT 'submitted'
    CHECK (order_status IN ('submitted','accepted','rejected','cancelled','completed')),
  payment_status text NOT NULL DEFAULT 'unpaid'
    CHECK (payment_status IN ('unpaid','pending','proof_submitted','approved','rejected','paid','refunded','partially_refunded')),
  fulfillment_status text NOT NULL DEFAULT 'unassigned'
    CHECK (fulfillment_status IN ('unassigned','reserved','picking','packed','dispatched','delivered','failed','cancelled')),
  currency text NOT NULL DEFAULT 'IDR' CHECK (currency = 'IDR'),
  subtotal_idr bigint NOT NULL CHECK (subtotal_idr >= 0),
  total_idr bigint NOT NULL CHECK (total_idr >= 0),
  submitted_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  customer_reference text NULL CHECK (customer_reference IS NULL OR length(customer_reference) <= 160),
  state_version integer NOT NULL DEFAULT 1 CHECK (state_version >= 1),
  submitted_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_sales_order_total_check CHECK (total_idr = subtotal_idr),
  CONSTRAINT reseller_sales_order_identity_unique UNIQUE (seller_tenant_id, order_number)
);

CREATE INDEX IF NOT EXISTS reseller_sales_orders_tenant_branch_date_idx
  ON public.reseller_sales_orders (reseller_tenant_id, reseller_branch_id, fulfillment_date DESC, submitted_at DESC);
CREATE INDEX IF NOT EXISTS reseller_sales_orders_seller_status_idx
  ON public.reseller_sales_orders (seller_tenant_id, order_status, submitted_at DESC);

CREATE TABLE IF NOT EXISTS public.reseller_sales_order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  product_name_snapshot text NOT NULL,
  quantity integer NOT NULL CHECK (quantity > 0),
  unit_price_idr bigint NOT NULL CHECK (unit_price_idr >= 0),
  line_total_idr bigint NOT NULL CHECK (line_total_idr >= 0),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_sales_order_item_product_unique UNIQUE (order_id, product_id),
  CONSTRAINT reseller_sales_order_item_total_check CHECK (line_total_idr = quantity::bigint * unit_price_idr)
);
CREATE INDEX IF NOT EXISTS reseller_sales_order_items_order_idx
  ON public.reseller_sales_order_items(order_id);

CREATE TABLE IF NOT EXISTS public.reseller_order_price_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  order_item_id uuid NOT NULL REFERENCES public.reseller_sales_order_items(id) ON DELETE RESTRICT,
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  customer_type text NOT NULL DEFAULT 'reseller' CHECK (customer_type = 'reseller'),
  policy_id uuid NOT NULL REFERENCES public.customer_price_policies(id) ON DELETE RESTRICT,
  policy_version integer NOT NULL CHECK (policy_version >= 1),
  policy_scope text NOT NULL CHECK (policy_scope IN ('central','regional','branch')),
  quantity integer NOT NULL CHECK (quantity > 0),
  unit_price_idr bigint NOT NULL CHECK (unit_price_idr >= 0),
  line_total_idr bigint NOT NULL CHECK (line_total_idr = quantity::bigint * unit_price_idr),
  resolved_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  UNIQUE(order_item_id)
);

CREATE TABLE IF NOT EXISTS public.reseller_order_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  event_type text NOT NULL,
  from_status text NULL,
  to_status text NULL,
  actor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  occurred_at timestamptz NOT NULL DEFAULT statement_timestamp()
);
CREATE INDEX IF NOT EXISTS reseller_order_events_timeline_idx
  ON public.reseller_order_events(order_id, occurred_at, id);

CREATE TABLE IF NOT EXISTS public.reseller_order_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  approval_type text NOT NULL CHECK (approval_type IN ('order','payment','exception')),
  decision text NOT NULL CHECK (decision IN ('pending','approved','rejected')),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  decided_by uuid NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision_reason text NULL,
  requested_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  decided_at timestamptz NULL,
  CHECK ((decision = 'pending' AND decided_by IS NULL AND decided_at IS NULL)
      OR (decision <> 'pending' AND decided_by IS NOT NULL AND decided_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS reseller_order_approvals_order_idx
  ON public.reseller_order_approvals(order_id, requested_at DESC);

CREATE TABLE IF NOT EXISTS public.reseller_order_idempotency (
  reseller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  payload_sha256 text NOT NULL CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  order_id uuid NOT NULL REFERENCES public.reseller_sales_orders(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY(reseller_tenant_id, actor_user_id, idempotency_key)
);

DO $$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'reseller_sales_orders','reseller_sales_order_items','reseller_order_price_snapshots',
    'reseller_order_events','reseller_order_approvals','reseller_order_idempotency'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', v_table);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', v_table);
    EXECUTE format('DROP POLICY IF EXISTS reseller_order_deny_client ON public.%I', v_table);
    EXECUTE format('CREATE POLICY reseller_order_deny_client ON public.%I FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)', v_table);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated', v_table);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.%I TO service_role', v_table);
  END LOOP;
END $$;


CREATE OR REPLACE FUNCTION public.dlice_reject_reseller_evidence_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'RESELLER_ORDER_EVIDENCE_IMMUTABLE'
    USING ERRCODE = '55000';
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_reject_reseller_evidence_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS reseller_order_items_immutable ON public.reseller_sales_order_items;
CREATE TRIGGER reseller_order_items_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_sales_order_items
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_evidence_mutation();

DROP TRIGGER IF EXISTS reseller_order_price_snapshots_immutable ON public.reseller_order_price_snapshots;
CREATE TRIGGER reseller_order_price_snapshots_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_price_snapshots
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_evidence_mutation();

DROP TRIGGER IF EXISTS reseller_order_events_immutable ON public.reseller_order_events;
CREATE TRIGGER reseller_order_events_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_events
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_evidence_mutation();

DROP TRIGGER IF EXISTS reseller_order_idempotency_immutable ON public.reseller_order_idempotency;
CREATE TRIGGER reseller_order_idempotency_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_idempotency
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_evidence_mutation();


CREATE OR REPLACE FUNCTION public.dlice_create_reseller_sales_order(
  p_actor_user_id uuid,
  p_reseller_branch_id uuid,
  p_fulfillment_date date,
  p_items jsonb,
  p_idempotency_key text,
  p_customer_reference text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := p_actor_user_id;
  v_reseller_tenant_id uuid;
  v_seller_tenant_id uuid;
  v_timezone text;
  v_now timestamptz := statement_timestamp();
  v_cutoff_date date;
  v_order_id uuid;
  v_order_number bigint;
  v_payload_hash text;
  v_existing public.reseller_order_idempotency%ROWTYPE;
  v_item jsonb;
  v_product_id uuid;
  v_quantity integer;
  v_product_name text;
  v_policy public.customer_price_policies%ROWTYPE;
  v_item_id uuid;
  v_subtotal bigint := 0;
  v_line_total bigint;
  v_item_count integer := 0;
BEGIN
  IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' OR v_actor IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_reseller_branch_id IS NULL OR p_fulfillment_date IS NULL
     OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) < 1 OR jsonb_array_length(p_items) > 50
     OR length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160
     OR (p_customer_reference IS NOT NULL AND length(p_customer_reference) > 160)
  THEN
    RAISE EXCEPTION 'RESELLER_ORDER_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT branch.tenant_id, branch.timezone INTO v_reseller_tenant_id, v_timezone
  FROM public.branches branch
  JOIN public.tenants tenant ON tenant.id = branch.tenant_id
  WHERE branch.id = p_reseller_branch_id
    AND branch.status = 'active'
    AND tenant.account_type = 'reseller'
    AND tenant.status IN ('active','trial');
  IF v_reseller_tenant_id IS NULL THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tenant_memberships membership
    WHERE membership.user_id = v_actor
      AND membership.tenant_id = v_reseller_tenant_id
      AND membership.status = 'active'
  ) THEN
    RAISE EXCEPTION 'ACTIVE_RESELLER_MEMBERSHIP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tenant_memberships membership
    WHERE membership.user_id = v_actor AND membership.tenant_id = v_reseller_tenant_id
      AND membership.status = 'active' AND membership.role IN ('tenant_admin','tenant_owner')
  ) AND NOT EXISTS (
    SELECT 1 FROM public.branch_assignments assignment
    WHERE assignment.user_id = v_actor AND assignment.branch_id = p_reseller_branch_id
      AND assignment.employment_status = 'active'
      AND assignment.starts_on <= (v_now AT TIME ZONE v_timezone)::date
      AND (assignment.ends_on IS NULL OR assignment.ends_on >= (v_now AT TIME ZONE v_timezone)::date)
  ) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE = '42501';
  END IF;

  SELECT tenant.id INTO v_seller_tenant_id
  FROM public.tenants tenant
  WHERE tenant.slug = 'dlice-default' AND tenant.account_type = 'standard'
    AND tenant.status IN ('active','trial');
  IF v_seller_tenant_id IS NULL THEN
    RAISE EXCEPTION 'DLICE_SELLER_TENANT_NOT_CONFIGURED' USING ERRCODE = '55000';
  END IF;

  IF v_timezone IS NULL OR v_timezone NOT IN ('Asia/Jakarta','Asia/Makassar','Asia/Jayapura') THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_TIMEZONE_INVALID' USING ERRCODE = '22023';
  END IF;

  v_payload_hash := encode(extensions.digest(
    jsonb_build_object('branch',p_reseller_branch_id,'fulfillment_date',p_fulfillment_date,
      'items',p_items,'customer_reference',p_customer_reference)::text,'sha256'),'hex');

  PERFORM pg_advisory_xact_lock(hashtextextended(
    concat_ws(':',v_reseller_tenant_id,v_actor,p_idempotency_key),0));

  SELECT * INTO v_existing FROM public.reseller_order_idempotency idem
  WHERE idem.reseller_tenant_id=v_reseller_tenant_id AND idem.actor_user_id=v_actor
    AND idem.idempotency_key=p_idempotency_key FOR UPDATE;
  IF FOUND THEN
    IF v_existing.payload_sha256 <> v_payload_hash THEN
      RAISE EXCEPTION 'RESELLER_ORDER_IDEMPOTENCY_MISMATCH' USING ERRCODE = '23505';
    END IF;
    SELECT order_number INTO v_order_number FROM public.reseller_sales_orders WHERE id=v_existing.order_id;
    RETURN jsonb_build_object('orderId',v_existing.order_id,'orderNumber',v_order_number,'replayed',true);
  END IF;

  -- Evaluate cutoff only for a new order. A retry of a previously accepted order
  -- must remain idempotent even after the fulfillment cutoff passes.
  v_cutoff_date := p_fulfillment_date - 2;
  IF (v_now AT TIME ZONE v_timezone)::date >= v_cutoff_date THEN
    RAISE EXCEPTION 'RESELLER_H2_CUTOFF_PASSED'
      USING ERRCODE = 'P0001',
      DETAIL = jsonb_build_object('cutoff_local', v_cutoff_date::text || 'T00:00:00', 'timezone', v_timezone)::text;
  END IF;

  INSERT INTO public.reseller_sales_orders(
    seller_tenant_id,reseller_tenant_id,reseller_branch_id,fulfillment_date,timezone,
    subtotal_idr,total_idr,submitted_by,customer_reference
  ) VALUES (
    v_seller_tenant_id,v_reseller_tenant_id,p_reseller_branch_id,p_fulfillment_date,v_timezone,
    0,0,v_actor,nullif(btrim(p_customer_reference),'')
  ) RETURNING id,order_number INTO v_order_id,v_order_number;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_item) <> 'object'
      OR coalesce(v_item->>'product_id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR coalesce(v_item->>'quantity','') !~ '^[1-9][0-9]{0,5}$'
    THEN
      RAISE EXCEPTION 'RESELLER_ORDER_ITEM_INVALID' USING ERRCODE = '22023';
    END IF;
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    v_item_count := v_item_count + 1;
    IF EXISTS (SELECT 1 FROM public.reseller_sales_order_items oi
      WHERE oi.order_id=v_order_id AND oi.product_id=v_product_id) THEN
      RAISE EXCEPTION 'RESELLER_ORDER_DUPLICATE_PRODUCT' USING ERRCODE = '22023';
    END IF;

    SELECT product.name INTO v_product_name
    FROM public.products product
    JOIN public.tenant_product_catalog catalog
      ON catalog.product_id=product.id AND catalog.tenant_id=v_seller_tenant_id
    WHERE product.id=v_product_id AND product.is_active IS TRUE
      AND catalog.is_active IS TRUE AND catalog.mapping_status='published';
    IF v_product_name IS NULL THEN
      RAISE EXCEPTION 'RESELLER_PRODUCT_NOT_AVAILABLE' USING ERRCODE = 'P0002';
    END IF;

    SELECT policy.* INTO v_policy
    FROM public.customer_price_policies policy
    WHERE policy.seller_tenant_id=v_seller_tenant_id
      AND policy.customer_type='reseller'
      AND policy.scope='central'
      AND policy.product_id=v_product_id
      AND policy.effective_from <= v_now
      AND (policy.effective_to IS NULL OR policy.effective_to > v_now)
      AND v_quantity >= policy.min_quantity
      AND (policy.max_quantity IS NULL OR v_quantity <= policy.max_quantity)
    ORDER BY policy.effective_from DESC,policy.version DESC
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'RESELLER_PRICE_TIER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    v_line_total := v_policy.unit_price_idr * v_quantity;
    IF v_line_total > 9000000000000000 OR v_subtotal + v_line_total > 9000000000000000 THEN
      RAISE EXCEPTION 'RESELLER_ORDER_AMOUNT_LIMIT' USING ERRCODE = '22003';
    END IF;
    INSERT INTO public.reseller_sales_order_items(order_id,product_id,product_name_snapshot,quantity,unit_price_idr,line_total_idr)
    VALUES(v_order_id,v_product_id,v_product_name,v_quantity,v_policy.unit_price_idr,v_line_total)
    RETURNING id INTO v_item_id;
    INSERT INTO public.reseller_order_price_snapshots(
      order_id,order_item_id,seller_tenant_id,policy_id,policy_version,policy_scope,quantity,unit_price_idr,line_total_idr
    ) VALUES(v_order_id,v_item_id,v_seller_tenant_id,v_policy.id,v_policy.version,v_policy.scope,v_quantity,v_policy.unit_price_idr,v_line_total);
    v_subtotal := v_subtotal + v_line_total;
  END LOOP;

  IF v_item_count = 0 THEN RAISE EXCEPTION 'RESELLER_ORDER_ITEMS_REQUIRED' USING ERRCODE = '22023'; END IF;

  UPDATE public.reseller_sales_orders
  SET subtotal_idr=v_subtotal,total_idr=v_subtotal,updated_at=statement_timestamp()
  WHERE id=v_order_id;

  INSERT INTO public.reseller_order_events(order_id,event_type,to_status,actor_user_id,metadata)
  VALUES(v_order_id,'order.submitted','submitted',v_actor,
    jsonb_build_object('item_count',v_item_count,'subtotal_idr',v_subtotal,
      'fulfillment_date',p_fulfillment_date,'cutoff_date',v_cutoff_date,'timezone',v_timezone));

  INSERT INTO public.reseller_order_idempotency(reseller_tenant_id,actor_user_id,idempotency_key,payload_sha256,order_id)
  VALUES(v_reseller_tenant_id,v_actor,p_idempotency_key,v_payload_hash,v_order_id);

  RETURN jsonb_build_object('orderId',v_order_id,'orderNumber',v_order_number,
    'orderStatus','submitted','paymentStatus','unpaid','fulfillmentStatus','unassigned',
    'subtotalIdr',v_subtotal,'currency','IDR','replayed',false);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text)
  TO service_role;

COMMENT ON FUNCTION public.dlice_create_reseller_sales_order(uuid,uuid,date,jsonb,text,text) IS
  'Authenticated reseller outbound order creation. Server resolves central reseller quantity-tier pricing, enforces H-2 cutoff, membership and branch assignment, immutable snapshots and idempotency.';


CREATE OR REPLACE FUNCTION public.dlice_list_reseller_order_catalog(
  p_actor_user_id uuid,
  p_reseller_branch_id uuid
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := p_actor_user_id;
  v_reseller_tenant_id uuid;
  v_seller_tenant_id uuid;
  v_timezone text;
  v_catalog jsonb;
BEGIN
  IF coalesce(auth.jwt() ->> 'role','') <> 'service_role' OR v_actor IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  SELECT branch.tenant_id,branch.timezone INTO v_reseller_tenant_id,v_timezone
  FROM public.branches branch JOIN public.tenants tenant ON tenant.id=branch.tenant_id
  WHERE branch.id=p_reseller_branch_id AND branch.status='active'
    AND tenant.account_type='reseller' AND tenant.status IN ('active','trial');
  IF v_reseller_tenant_id IS NULL THEN RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=v_actor AND m.tenant_id=v_reseller_tenant_id AND m.status='active')
     OR (NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=v_actor AND m.tenant_id=v_reseller_tenant_id
          AND m.status='active' AND m.role IN ('tenant_admin','tenant_owner'))
       AND NOT EXISTS (SELECT 1 FROM public.branch_assignments a WHERE a.user_id=v_actor AND a.branch_id=p_reseller_branch_id
         AND a.employment_status='active' AND a.starts_on <= (statement_timestamp() AT TIME ZONE v_timezone)::date
         AND (a.ends_on IS NULL OR a.ends_on >= (statement_timestamp() AT TIME ZONE v_timezone)::date))) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501';
  END IF;
  SELECT t.id INTO v_seller_tenant_id FROM public.tenants t
  WHERE t.slug='dlice-default' AND t.account_type='standard' AND t.status IN ('active','trial');
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'product_id',p.id,'product_name',p.name,'description',p.description,
    'tiers',tiers.tiers
  ) ORDER BY p.name),'[]'::jsonb) INTO v_catalog
  FROM public.products p
  JOIN public.tenant_product_catalog c ON c.product_id=p.id AND c.tenant_id=v_seller_tenant_id
  JOIN LATERAL (
    SELECT jsonb_agg(jsonb_build_object(
      'policy_id',price.id,'policy_version',price.version,
      'min_quantity',price.min_quantity,'max_quantity',price.max_quantity,
      'unit_price_idr',price.unit_price_idr
    ) ORDER BY price.min_quantity) AS tiers
    FROM public.customer_price_policies price
    WHERE price.seller_tenant_id=v_seller_tenant_id AND price.customer_type='reseller'
      AND price.scope='central' AND price.product_id=p.id
      AND price.effective_from <= statement_timestamp()
      AND (price.effective_to IS NULL OR price.effective_to > statement_timestamp())
  ) tiers ON tiers.tiers IS NOT NULL
  WHERE p.is_active IS TRUE AND c.is_active IS TRUE AND c.mapping_status='published';
  RETURN jsonb_build_object('seller_tenant_id',v_seller_tenant_id,
    'reseller_tenant_id',v_reseller_tenant_id,'branch_id',p_reseller_branch_id,'catalog',v_catalog);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dlice_list_reseller_sales_orders(
  p_actor_user_id uuid,
  p_reseller_branch_id uuid,
  p_limit integer DEFAULT 50
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := p_actor_user_id;
  v_reseller_tenant_id uuid;
  v_timezone text;
  v_orders jsonb;
BEGIN
  IF coalesce(auth.jwt() ->> 'role','') <> 'service_role' OR v_actor IS NULL THEN
    RAISE EXCEPTION 'TRUSTED_RESELLER_EDGE_CALL_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'RESELLER_ORDER_LIMIT_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT branch.tenant_id,branch.timezone INTO v_reseller_tenant_id,v_timezone
  FROM public.branches branch JOIN public.tenants tenant ON tenant.id=branch.tenant_id
  WHERE branch.id=p_reseller_branch_id AND branch.status='active'
    AND tenant.account_type='reseller' AND tenant.status IN ('active','trial');
  IF v_reseller_tenant_id IS NULL THEN RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=v_actor AND m.tenant_id=v_reseller_tenant_id AND m.status='active')
     OR (NOT EXISTS (SELECT 1 FROM public.tenant_memberships m WHERE m.user_id=v_actor AND m.tenant_id=v_reseller_tenant_id
          AND m.status='active' AND m.role IN ('tenant_admin','tenant_owner'))
       AND NOT EXISTS (SELECT 1 FROM public.branch_assignments a WHERE a.user_id=v_actor AND a.branch_id=p_reseller_branch_id
         AND a.employment_status='active' AND a.starts_on <= (statement_timestamp() AT TIME ZONE v_timezone)::date
         AND (a.ends_on IS NULL OR a.ends_on >= (statement_timestamp() AT TIME ZONE v_timezone)::date))) THEN
    RAISE EXCEPTION 'RESELLER_BRANCH_SCOPE_DENIED' USING ERRCODE='42501';
  END IF;
  SELECT coalesce(jsonb_agg(row_data ORDER BY submitted_at DESC),'[]'::jsonb) INTO v_orders
  FROM (
    SELECT o.submitted_at,jsonb_build_object(
      'id',o.id,'order_number',o.order_number,'fulfillment_date',o.fulfillment_date,
      'order_status',o.order_status,'payment_status',o.payment_status,
      'fulfillment_status',o.fulfillment_status,'subtotal_idr',o.subtotal_idr,
      'currency',o.currency,'submitted_at',o.submitted_at,
      'items',(SELECT coalesce(jsonb_agg(jsonb_build_object(
        'product_name',i.product_name_snapshot,'quantity',i.quantity,
        'unit_price_idr',i.unit_price_idr,'line_total_idr',i.line_total_idr
      ) ORDER BY i.created_at),'[]'::jsonb) FROM public.reseller_sales_order_items i WHERE i.order_id=o.id)
    ) AS row_data
    FROM public.reseller_sales_orders o
    WHERE o.reseller_tenant_id=v_reseller_tenant_id AND o.reseller_branch_id=p_reseller_branch_id
    ORDER BY o.submitted_at DESC LIMIT p_limit
  ) rows;
  RETURN jsonb_build_object('branch_id',p_reseller_branch_id,'orders',v_orders);
END;
$function$;

REVOKE ALL ON FUNCTION public.dlice_list_reseller_order_catalog(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_list_reseller_order_catalog(uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION public.dlice_list_reseller_sales_orders(uuid,uuid,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_list_reseller_sales_orders(uuid,uuid,integer) TO service_role;

COMMIT;
