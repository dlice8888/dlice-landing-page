BEGIN;

-- Reseller payments are their own commercial ledger. They must never be
-- represented by synthetic rows in public.payment_records/orders.
ALTER TABLE public.reseller_sales_orders
  ADD CONSTRAINT reseller_sales_orders_id_seller_tenant_unique
  UNIQUE (id, seller_tenant_id),
  ADD CONSTRAINT reseller_sales_orders_payment_scope_unique
  UNIQUE (id, seller_tenant_id, reseller_tenant_id, reseller_branch_id);

ALTER TABLE public.branches
  ADD CONSTRAINT branches_id_tenant_unique UNIQUE (id, tenant_id);

ALTER TABLE public.payment_settlements
  ADD CONSTRAINT payment_settlements_id_tenant_unique UNIQUE (id, tenant_id);

CREATE TABLE public.reseller_order_payment_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_order_id uuid NOT NULL,
  reseller_branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  payment_method text NOT NULL CHECK (payment_method IN ('bank_transfer','qris')),
  amount_idr bigint NOT NULL CHECK (amount_idr > 0),
  currency text NOT NULL DEFAULT 'IDR' CHECK (currency = 'IDR'),
  proof_storage_path text NOT NULL CHECK (length(btrim(proof_storage_path)) BETWEEN 1 AND 512),
  provider_reference text,
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  status text NOT NULL DEFAULT 'submitted'
    CHECK (status IN ('submitted','verified','rejected','settled','reversed')),
  submitted_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  submitted_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  decided_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decided_at timestamptz,
  decision_note text,
  settled_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_order_payment_order_scope_fk
    FOREIGN KEY (reseller_order_id, seller_tenant_id, reseller_tenant_id, reseller_branch_id)
    REFERENCES public.reseller_sales_orders(id, seller_tenant_id, reseller_tenant_id, reseller_branch_id) ON DELETE RESTRICT,
  CONSTRAINT reseller_order_payment_branch_tenant_fk
    FOREIGN KEY (reseller_branch_id, reseller_tenant_id)
    REFERENCES public.branches(id, tenant_id) ON DELETE RESTRICT,
  CONSTRAINT reseller_order_payment_tenant_unique
    UNIQUE (id, seller_tenant_id),
  CONSTRAINT reseller_order_payment_identity_unique
    UNIQUE (id, seller_tenant_id, reseller_order_id),
  CONSTRAINT reseller_order_payment_decision_consistency CHECK (
    (status IN ('submitted') AND decided_by IS NULL AND decided_at IS NULL)
    OR
    (status IN ('verified','rejected','settled','reversed') AND decided_by IS NOT NULL AND decided_at IS NOT NULL)
  )
);

CREATE UNIQUE INDEX reseller_order_payment_idempotency_unique
  ON public.reseller_order_payment_records(seller_tenant_id, reseller_tenant_id, idempotency_key);
CREATE UNIQUE INDEX reseller_order_payment_provider_reference_unique
  ON public.reseller_order_payment_records(seller_tenant_id, provider_reference)
  WHERE provider_reference IS NOT NULL;
CREATE INDEX reseller_order_payment_order_history_idx
  ON public.reseller_order_payment_records(reseller_order_id, submitted_at DESC);

-- A settlement item may point to exactly one commercial source.
ALTER TABLE public.payment_settlement_items
  ADD COLUMN reseller_order_payment_id uuid,
  ADD COLUMN reseller_payment_seller_tenant_id uuid,
  DROP CONSTRAINT payment_settlement_items_check,
  ADD CONSTRAINT payment_settlement_items_exactly_one_source_check
    CHECK (num_nonnulls(payment_record_id, pos_sale_id, reseller_order_payment_id) = 1),
  ADD CONSTRAINT payment_settlement_items_reseller_payment_tenant_fk
    FOREIGN KEY (reseller_order_payment_id, reseller_payment_seller_tenant_id)
    REFERENCES public.reseller_order_payment_records(id, seller_tenant_id) ON DELETE RESTRICT,
  ADD CONSTRAINT payment_settlement_items_reseller_settlement_tenant_fk
    FOREIGN KEY (settlement_id, reseller_payment_seller_tenant_id)
    REFERENCES public.payment_settlements(id, tenant_id) ON DELETE RESTRICT,
  ADD CONSTRAINT payment_settlement_items_reseller_tenant_required_check
    CHECK (reseller_order_payment_id IS NULL OR reseller_payment_seller_tenant_id IS NOT NULL);

CREATE UNIQUE INDEX payment_settlement_items_settlement_reseller_payment_unique
  ON public.payment_settlement_items(settlement_id, reseller_order_payment_id)
  WHERE reseller_order_payment_id IS NOT NULL;
CREATE UNIQUE INDEX payment_settlement_items_reseller_payment_once_unique
  ON public.payment_settlement_items(reseller_order_payment_id)
  WHERE reseller_order_payment_id IS NOT NULL;

-- Finance mapping is tenant-owned and requires explicit Owner/Finance approval.
-- No account codes or account identities are seeded by this migration.
CREATE TABLE public.reseller_finance_account_mappings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  purpose text NOT NULL CHECK (purpose IN ('bank_asset','reseller_customer_advance','reseller_sales_revenue','payment_fee_expense')),
  account_id uuid NOT NULL,
  approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_finance_mapping_account_fk
    FOREIGN KEY (tenant_id, account_id)
    REFERENCES public.finance_chart_of_accounts(tenant_id, id) ON DELETE RESTRICT,
  CONSTRAINT reseller_finance_mapping_purpose_unique UNIQUE (tenant_id, purpose)
);

-- Immutable receipt snapshot. Reissues use a new version and preserve history.
CREATE TABLE public.reseller_order_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_order_id uuid NOT NULL,
  settlement_id uuid NOT NULL,
  receipt_number text NOT NULL UNIQUE,
  receipt_version integer NOT NULL CHECK (receipt_version >= 1),
  snapshot jsonb NOT NULL CHECK (jsonb_typeof(snapshot) = 'object'),
  snapshot_sha256 text NOT NULL CHECK (snapshot_sha256 ~ '^[0-9a-f]{64}$'),
  issued_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  issued_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_order_receipt_order_seller_fk
    FOREIGN KEY (reseller_order_id, seller_tenant_id)
    REFERENCES public.reseller_sales_orders(id, seller_tenant_id) ON DELETE RESTRICT,
  CONSTRAINT reseller_order_receipt_version_unique UNIQUE (reseller_order_id, receipt_version),
  CONSTRAINT reseller_order_receipt_settlement_unique UNIQUE (settlement_id),
  CONSTRAINT reseller_order_receipt_settlement_scope_fk
    FOREIGN KEY (settlement_id, seller_tenant_id)
    REFERENCES public.payment_settlements(id, tenant_id) ON DELETE RESTRICT
);

CREATE OR REPLACE FUNCTION public.dlice_reject_reseller_receipt_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'RESELLER_RECEIPT_SNAPSHOT_IMMUTABLE' USING ERRCODE = '55000';
END;
$$;

CREATE TRIGGER reseller_order_receipts_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_receipts
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_receipt_mutation();

ALTER TABLE public.reseller_order_payment_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_payment_records FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.reseller_order_payment_records FROM anon, authenticated;
CREATE POLICY reseller_order_payment_deny_client
  ON public.reseller_order_payment_records FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reseller_order_payment_records TO service_role;

ALTER TABLE public.reseller_finance_account_mappings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_finance_account_mappings FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.reseller_finance_account_mappings FROM anon, authenticated;
CREATE POLICY reseller_finance_mapping_deny_client
  ON public.reseller_finance_account_mappings FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reseller_finance_account_mappings TO service_role;

ALTER TABLE public.reseller_order_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_receipts FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.reseller_order_receipts FROM anon, authenticated;
CREATE POLICY reseller_order_receipt_deny_client
  ON public.reseller_order_receipts FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT ON public.reseller_order_receipts TO service_role;

REVOKE ALL ON FUNCTION public.dlice_reject_reseller_receipt_mutation() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_reject_reseller_receipt_mutation() TO service_role;


-- One reseller settlement posts two balanced journal rows (net cash and fee).
-- Preserve one-active-source idempotency for every other journal source, while
-- allowing exactly one active row per debit account for reseller settlements.
DROP INDEX IF EXISTS public.finance_journal_one_active_source_idx;
CREATE UNIQUE INDEX finance_journal_one_active_source_idx
  ON public.finance_journal_entries(source_type, source_id)
  WHERE source_id IS NOT NULL
    AND status <> 'reversed'
    AND source_type <> 'reseller_payment_settlement';
CREATE UNIQUE INDEX finance_journal_reseller_settlement_source_debit_idx
  ON public.finance_journal_entries(source_type, source_id, debit_account_id)
  WHERE source_type = 'reseller_payment_settlement'
    AND source_id IS NOT NULL
    AND debit_account_id IS NOT NULL
    AND status <> 'reversed';

-- Atomic reseller settlement matching + Finance posting. This function only
-- consumes payments already verified by an authorized payment decision flow.
CREATE OR REPLACE FUNCTION public.reseller_reconcile_settlement_atomic(
  p_tenant_id uuid,
  p_actor_user_id uuid,
  p_settlement_id uuid,
  p_items jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_settlement public.payment_settlements%rowtype;
  v_item jsonb;
  v_payment public.reseller_order_payment_records%rowtype;
  v_order public.reseller_sales_orders%rowtype;
  v_order_id uuid;
  v_amount bigint;
  v_total bigint := 0;
  v_count integer := 0;
  v_role text;
  v_bank public.finance_chart_of_accounts%rowtype;
  v_advance public.finance_chart_of_accounts%rowtype;
  v_fee public.finance_chart_of_accounts%rowtype;
  v_fiscal_period_id uuid;
  v_snapshot jsonb;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING errcode='42501', message='RESELLER_SETTLEMENT_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) < 1 OR jsonb_array_length(p_items) > 200 THEN
    RAISE EXCEPTION USING errcode='22023', message='RESELLER_SETTLEMENT_ITEMS_INVALID';
  END IF;

  SELECT role INTO v_role
  FROM public.tenant_memberships
  WHERE tenant_id=p_tenant_id AND user_id=p_actor_user_id AND status='active';
  IF coalesce(v_role,'') NOT IN ('tenant_owner','tenant_admin','finance','finance_manager','finance_head')
     AND NOT EXISTS (
       SELECT 1
       FROM auth.users au
       JOIN public.admin_profiles ap ON ap.user_id=au.id
       WHERE au.id=p_actor_user_id
         AND ap.is_active=true
         AND ap.role='owner'
         AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
     ) THEN
    RAISE EXCEPTION USING errcode='42501', message='RESELLER_SETTLEMENT_FINANCE_AUTHORITY_REQUIRED';
  END IF;

  SELECT * INTO v_settlement
  FROM public.payment_settlements
  WHERE id=p_settlement_id AND tenant_id=p_tenant_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION USING errcode='P0002', message='RESELLER_SETTLEMENT_NOT_FOUND'; END IF;
  IF v_settlement.status NOT IN ('pending','disputed')
     OR v_settlement.payment_method NOT IN ('bank_transfer','qris')
     OR v_settlement.net_amount_idr IS NULL
     OR v_settlement.net_amount_idr <= 0
     OR v_settlement.net_amount_idr <> v_settlement.gross_amount_idr-v_settlement.fee_amount_idr
     OR v_settlement.received_amount_idr IS DISTINCT FROM v_settlement.net_amount_idr THEN
    RAISE EXCEPTION USING errcode='23514', message='RESELLER_SETTLEMENT_NOT_CONFIRMED';
  END IF;
  IF EXISTS (SELECT 1 FROM public.payment_settlement_items WHERE settlement_id=p_settlement_id) THEN
    RAISE EXCEPTION USING errcode='23505', message='RESELLER_SETTLEMENT_ALREADY_MATCHED';
  END IF;

  SELECT id INTO v_fiscal_period_id
  FROM public.fiscal_periods
  WHERE starts_on <= v_settlement.settlement_date
    AND ends_on >= v_settlement.settlement_date
    AND status IN ('open','reopened')
  ORDER BY starts_on DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514', message='RESELLER_FISCAL_PERIOD_NOT_OPEN';
  END IF;

  SELECT a.* INTO v_bank
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_tenant_id AND m.purpose='bank_asset' AND m.is_active
    AND a.is_active AND a.is_postable AND a.account_nature='asset';
  IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514', message='RESELLER_BANK_COA_MAPPING_REQUIRED'; END IF;

  SELECT a.* INTO v_advance
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_tenant_id AND m.purpose='reseller_customer_advance' AND m.is_active
    AND a.is_active AND a.is_postable AND a.account_nature='liability';
  IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514', message='RESELLER_CUSTOMER_ADVANCE_COA_MAPPING_REQUIRED'; END IF;

  IF v_settlement.fee_amount_idr > 0 THEN
    SELECT a.* INTO v_fee
    FROM public.reseller_finance_account_mappings m
    JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
    WHERE m.tenant_id=p_tenant_id AND m.purpose='payment_fee_expense' AND m.is_active
      AND a.is_active AND a.is_postable AND a.account_nature='expense';
    IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514', message='RESELLER_FEE_COA_MAPPING_REQUIRED'; END IF;
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF nullif(v_item->>'reseller_order_payment_id','') IS NULL
       OR nullif(v_item->>'amount_idr','') IS NULL THEN
      RAISE EXCEPTION USING errcode='22023', message='RESELLER_SETTLEMENT_ITEM_INVALID';
    END IF;
    v_amount := (v_item->>'amount_idr')::bigint;
    IF v_amount <= 0 THEN RAISE EXCEPTION USING errcode='22023', message='RESELLER_SETTLEMENT_AMOUNT_INVALID'; END IF;

    SELECT * INTO v_payment
    FROM public.reseller_order_payment_records
    WHERE id=(v_item->>'reseller_order_payment_id')::uuid
      AND seller_tenant_id=p_tenant_id
      AND status='verified'
      AND payment_method=v_settlement.payment_method
      AND amount_idr=v_amount
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION USING errcode='23514', message='RESELLER_PAYMENT_NOT_VERIFIED_OR_AMOUNT_MISMATCH'; END IF;

    IF v_order_id IS NULL THEN
      v_order_id := v_payment.reseller_order_id;
      SELECT * INTO v_order FROM public.reseller_sales_orders
      WHERE id=v_order_id AND seller_tenant_id=p_tenant_id
      FOR UPDATE;
      IF NOT FOUND OR v_order.order_status NOT IN ('submitted','accepted')
         OR v_order.pricing_state <> 'finalized'
         OR v_order.approval_status NOT IN ('approved','not_required')
         OR v_order.payment_status <> 'unpaid' THEN
        RAISE EXCEPTION USING errcode='23514', message='RESELLER_ORDER_NOT_APPROVED_FOR_PAYMENT';
      END IF;
    ELSIF v_payment.reseller_order_id <> v_order_id THEN
      RAISE EXCEPTION USING errcode='23514', message='RESELLER_SETTLEMENT_MUST_MATCH_ONE_ORDER';
    END IF;

    v_total := v_total + v_amount;
    v_count := v_count + 1;
    INSERT INTO public.payment_settlement_items(
      settlement_id,payment_record_id,pos_sale_id,amount_idr,
      reseller_order_payment_id,reseller_payment_seller_tenant_id
    ) VALUES (
      p_settlement_id,NULL,NULL,v_amount,
      v_payment.id,p_tenant_id
    );
    UPDATE public.reseller_order_payment_records
    SET status='settled',settled_at=v_now
    WHERE id=v_payment.id AND status='verified';
  END LOOP;

  IF v_total <> v_settlement.gross_amount_idr OR v_total <> v_order.total_idr THEN
    RAISE EXCEPTION USING errcode='23514', message='RESELLER_SETTLEMENT_GROSS_OR_ORDER_TOTAL_MISMATCH';
  END IF;

  -- Settlement clears cash received and fee against the customer-advance liability.
  INSERT INTO public.finance_journal_entries(
    entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,debit_account,credit_account,
    amount_idr,description,status,created_by,tenant_id,debit_account_id,credit_account_id
  ) VALUES (
    left('RSL-'||v_settlement.settlement_code||'-NET',60),
    v_fiscal_period_id,NULL,'reseller_payment_settlement',p_settlement_id,v_settlement.settlement_date,
    v_bank.account_name,v_advance.account_name,v_settlement.net_amount_idr,
    'Reseller settlement net receipt '||v_settlement.settlement_code,'posted',
    p_actor_user_id,p_tenant_id,v_bank.id,v_advance.id
  );

  IF v_settlement.fee_amount_idr > 0 THEN
    INSERT INTO public.finance_journal_entries(
      entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,debit_account,credit_account,
      amount_idr,description,status,created_by,tenant_id,debit_account_id,credit_account_id
    ) VALUES (
      left('RSL-'||v_settlement.settlement_code||'-FEE',60),
      v_fiscal_period_id,NULL,'reseller_payment_settlement',p_settlement_id,v_settlement.settlement_date,
      v_fee.account_name,v_advance.account_name,v_settlement.fee_amount_idr,
      'Reseller settlement fee '||v_settlement.settlement_code,'posted',
      p_actor_user_id,p_tenant_id,v_fee.id,v_advance.id
    );
  END IF;

  UPDATE public.payment_settlements
  SET status='matched',reconciled_by=p_actor_user_id,reconciled_at=v_now
  WHERE id=p_settlement_id;

  UPDATE public.reseller_sales_orders
  SET payment_status='paid',state_version=state_version+1,updated_at=v_now
  WHERE id=v_order_id AND seller_tenant_id=p_tenant_id;

  SELECT jsonb_build_object(
    'schema_version',1,
    'receipt_type','reseller_sales_order_payment',
    'seller_tenant_id',p_tenant_id,
    'reseller_tenant_id',v_order.reseller_tenant_id,
    'reseller_branch_id',v_order.reseller_branch_id,
    'order_id',v_order.id,
    'order_number',v_order.order_number,
    'currency',v_order.currency,
    'subtotal_idr',v_order.subtotal_idr,
    'total_idr',v_order.total_idr,
    'order_items',coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'product_id',i.product_id,'product_name',i.product_name_snapshot,
        'quantity',i.quantity,'unit_price_idr',i.unit_price_idr,'line_total_idr',i.line_total_idr
      ) ORDER BY i.created_at,i.id)
      FROM public.reseller_sales_order_items i WHERE i.order_id=v_order.id
    ),'[]'::jsonb),
    'settlement',jsonb_build_object(
      'settlement_id',v_settlement.id,'settlement_code',v_settlement.settlement_code,
      'settlement_date',v_settlement.settlement_date,'payment_method',v_settlement.payment_method,
      'gross_amount_idr',v_settlement.gross_amount_idr,'fee_amount_idr',v_settlement.fee_amount_idr,
      'net_amount_idr',v_settlement.net_amount_idr,'status','matched'
    ),
    'payments',coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'payment_id',p.id,'amount_idr',p.amount_idr,'payment_method',p.payment_method,
        'provider_reference',p.provider_reference,'verified_at',p.decided_at,'settled_at',p.settled_at
      ) ORDER BY p.submitted_at,p.id)
      FROM public.payment_settlement_items si
      JOIN public.reseller_order_payment_records p ON p.id=si.reseller_order_payment_id
      WHERE si.settlement_id=p_settlement_id
    ),'[]'::jsonb),
    'issued_at',v_now
  ) INTO v_snapshot;

  INSERT INTO public.reseller_order_receipts(
    seller_tenant_id,reseller_order_id,settlement_id,receipt_number,
    receipt_version,snapshot,snapshot_sha256,issued_by,issued_at
  ) VALUES (
    p_tenant_id,v_order.id,p_settlement_id,
    left('RSL-'||v_order.order_number::text||'-'||v_settlement.settlement_code,120),
    1,v_snapshot,
    encode(extensions.digest(convert_to(v_snapshot::text,'UTF8'),'sha256'),'hex'),
    p_actor_user_id,v_now
  );

  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(v_order_id,'payment_settled',v_order.payment_status,'paid',p_actor_user_id,
    jsonb_build_object('settlement_id',p_settlement_id,'gross_amount_idr',v_total,'matched_items',v_count));

  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES(p_actor_user_id,'reseller_payment_settlement_reconciled','payment_settlement',p_settlement_id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'reseller_order_id',v_order_id,
      'gross_amount_idr',v_total,'fee_amount_idr',v_settlement.fee_amount_idr,
      'net_amount_idr',v_settlement.net_amount_idr,'matched_items',v_count));

  RETURN jsonb_build_object('ok',true,'settlement_id',p_settlement_id,
    'reseller_order_id',v_order_id,'status','matched','gross_amount_idr',v_total,
    'fee_amount_idr',v_settlement.fee_amount_idr,'net_amount_idr',v_settlement.net_amount_idr,
    'matched_items',v_count);
END;
$$;

REVOKE ALL ON FUNCTION public.reseller_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reseller_reconcile_settlement_atomic(uuid,uuid,uuid,jsonb) TO service_role;

-- Payment decision is atomic, tenant-scoped, auditable, and separates payment
-- verification from settlement: verification never marks the order paid.
CREATE OR REPLACE FUNCTION public.reseller_decide_order_payment_atomic(
  p_payment_id uuid,
  p_actor_user_id uuid,
  p_decision text,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_payment public.reseller_order_payment_records%rowtype;
  v_order public.reseller_sales_orders%rowtype;
  v_role text;
  v_note text := nullif(left(btrim(coalesce(p_note,'')),1000),'');
  v_now timestamptz := statement_timestamp();
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING errcode='42501', message='RESELLER_PAYMENT_DECISION_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_payment_id IS NULL OR p_actor_user_id IS NULL OR p_decision IS NULL
     OR p_decision NOT IN ('verified','rejected')
     OR (p_decision='rejected' AND length(coalesce(v_note,'')) < 8) THEN
    RAISE EXCEPTION USING errcode='22023', message='RESELLER_PAYMENT_DECISION_INPUT_INVALID';
  END IF;

  SELECT * INTO v_payment
  FROM public.reseller_order_payment_records
  WHERE id=p_payment_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002', message='RESELLER_PAYMENT_NOT_FOUND';
  END IF;

  SELECT role INTO v_role
  FROM public.tenant_memberships
  WHERE tenant_id=v_payment.seller_tenant_id
    AND user_id=p_actor_user_id
    AND status='active';
  IF coalesce(v_role,'') NOT IN ('tenant_owner','tenant_admin','finance','finance_manager','finance_head')
     AND NOT EXISTS (
       SELECT 1
       FROM auth.users au
       JOIN public.admin_profiles ap ON ap.user_id=au.id
       WHERE au.id=p_actor_user_id
         AND ap.is_active=true
         AND ap.role='owner'
         AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
     ) THEN
    RAISE EXCEPTION USING errcode='42501', message='RESELLER_PAYMENT_FINANCE_AUTHORITY_REQUIRED';
  END IF;
  IF v_payment.submitted_by=p_actor_user_id THEN
    RAISE EXCEPTION USING errcode='42501', message='RESELLER_PAYMENT_SELF_APPROVAL_DENIED';
  END IF;

  IF v_payment.status <> 'submitted' THEN
    IF v_payment.status=p_decision AND v_payment.decided_by=p_actor_user_id
       AND v_payment.decision_note IS NOT DISTINCT FROM v_note THEN
      RETURN jsonb_build_object('ok',true,'payment_id',v_payment.id,'status',v_payment.status,'replayed',true);
    END IF;
    RAISE EXCEPTION USING errcode='23505', message='RESELLER_PAYMENT_ALREADY_DECIDED';
  END IF;

  SELECT * INTO v_order
  FROM public.reseller_sales_orders
  WHERE id=v_payment.reseller_order_id
    AND seller_tenant_id=v_payment.seller_tenant_id
    AND reseller_tenant_id=v_payment.reseller_tenant_id
    AND reseller_branch_id=v_payment.reseller_branch_id
  FOR UPDATE;
  IF NOT FOUND OR v_order.pricing_state <> 'finalized'
     OR v_order.order_status NOT IN ('submitted','accepted')
     OR v_order.approval_status NOT IN ('approved','not_required')
     OR v_order.payment_status <> 'unpaid'
     OR v_order.total_idr <> v_payment.amount_idr THEN
    RAISE EXCEPTION USING errcode='23514', message='RESELLER_ORDER_NOT_PAYABLE_OR_AMOUNT_MISMATCH';
  END IF;

  UPDATE public.reseller_order_payment_records
  SET status=p_decision,decided_by=p_actor_user_id,decided_at=v_now,decision_note=v_note
  WHERE id=v_payment.id AND status='submitted';

  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(v_order.id,CASE WHEN p_decision='verified' THEN 'payment.verified' ELSE 'payment.rejected' END,
    'submitted',p_decision,p_actor_user_id,
    jsonb_build_object('payment_id',v_payment.id,'amount_idr',v_payment.amount_idr,'decision_note',v_note));

  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES(p_actor_user_id,'reseller_order_payment_'||p_decision,'reseller_order_payment',v_payment.id::text,
    jsonb_build_object('seller_tenant_id',v_payment.seller_tenant_id,
      'reseller_tenant_id',v_payment.reseller_tenant_id,'reseller_order_id',v_order.id,
      'amount_idr',v_payment.amount_idr,'payment_method',v_payment.payment_method));

  RETURN jsonb_build_object('ok',true,'payment_id',v_payment.id,'reseller_order_id',v_order.id,
    'status',p_decision,'replayed',false);
END;
$$;

REVOKE ALL ON FUNCTION public.reseller_decide_order_payment_atomic(uuid,uuid,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reseller_decide_order_payment_atomic(uuid,uuid,text,text) TO service_role;


-- Fulfillment is a separate accounting event: payment receipt credits a
-- customer-advance liability; only trusted delivery evidence recognizes revenue.
CREATE TABLE public.reseller_order_fulfillment_recognitions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE RESTRICT,
  reseller_order_id uuid NOT NULL,
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 8 AND 160),
  fulfillment_reference text NOT NULL CHECK (length(btrim(fulfillment_reference)) BETWEEN 8 AND 200),
  amount_idr bigint NOT NULL CHECK (amount_idr > 0),
  actor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  fulfilled_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT reseller_fulfillment_order_seller_fk
    FOREIGN KEY (reseller_order_id, seller_tenant_id)
    REFERENCES public.reseller_sales_orders(id, seller_tenant_id) ON DELETE RESTRICT,
  CONSTRAINT reseller_fulfillment_idempotency_unique
    UNIQUE (seller_tenant_id, idempotency_key),
  CONSTRAINT reseller_fulfillment_reference_unique
    UNIQUE (seller_tenant_id, reseller_order_id, fulfillment_reference)
);
CREATE INDEX reseller_fulfillment_order_history_idx
  ON public.reseller_order_fulfillment_recognitions(seller_tenant_id,reseller_order_id,fulfilled_at,id);

ALTER TABLE public.reseller_order_fulfillment_recognitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_fulfillment_recognitions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.reseller_order_fulfillment_recognitions FROM anon, authenticated;
CREATE POLICY reseller_fulfillment_recognition_deny_client
  ON public.reseller_order_fulfillment_recognitions FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT ON public.reseller_order_fulfillment_recognitions TO service_role;

CREATE OR REPLACE FUNCTION public.dlice_reject_reseller_fulfillment_recognition_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'RESELLER_FULFILLMENT_RECOGNITION_IMMUTABLE' USING ERRCODE='55000';
END;
$$;
CREATE TRIGGER reseller_fulfillment_recognitions_immutable
  BEFORE UPDATE OR DELETE ON public.reseller_order_fulfillment_recognitions
  FOR EACH ROW EXECUTE FUNCTION public.dlice_reject_reseller_fulfillment_recognition_mutation();
REVOKE ALL ON FUNCTION public.dlice_reject_reseller_fulfillment_recognition_mutation() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_reject_reseller_fulfillment_recognition_mutation() TO service_role;

CREATE OR REPLACE FUNCTION public.reseller_recognize_order_fulfillment_atomic(
  p_tenant_id uuid,
  p_actor_user_id uuid,
  p_order_id uuid,
  p_amount_idr bigint,
  p_fulfillment_reference text,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_order public.reseller_sales_orders%rowtype;
  v_existing public.reseller_order_fulfillment_recognitions%rowtype;
  v_advance public.finance_chart_of_accounts%rowtype;
  v_revenue public.finance_chart_of_accounts%rowtype;
  v_period_id uuid;
  v_recognized_before bigint := 0;
  v_recognized_after bigint := 0;
  v_recognition_id uuid;
  v_now timestamptz := statement_timestamp();
  v_fulfillment_date date;
  v_membership_role text;
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='RESELLER_FULFILLMENT_SERVICE_ROLE_REQUIRED';
  END IF;
  -- Fail closed until reseller dispatch/POD is canonically linked to this order,
  -- fulfilled quantities are derived from immutable order items, and the
  -- authenticated actor's tenant + branch assignment is validated.
  RAISE EXCEPTION USING ERRCODE='55000',
    MESSAGE='RESELLER_FULFILLMENT_RECOGNITION_BLOCKED_UNTRUSTED_EVIDENCE';

  IF p_tenant_id IS NULL OR p_actor_user_id IS NULL OR p_order_id IS NULL
     OR p_amount_idr IS NULL OR p_amount_idr <= 0
     OR length(btrim(coalesce(p_fulfillment_reference,''))) NOT BETWEEN 8 AND 200
     OR length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160 THEN
    RAISE EXCEPTION USING errcode='22023',message='RESELLER_FULFILLMENT_INPUT_INVALID';
  END IF;

  SELECT role INTO v_membership_role
  FROM public.tenant_memberships
  WHERE tenant_id=p_tenant_id AND user_id=p_actor_user_id AND status='active';
  IF coalesce(v_membership_role,'') NOT IN ('tenant_owner','tenant_admin','branch_manager','inventory','production')
     AND NOT EXISTS (
       SELECT 1 FROM auth.users au
       JOIN public.admin_profiles ap ON ap.user_id=au.id
       WHERE au.id=p_actor_user_id AND ap.is_active=true AND ap.role='owner'
         AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
     ) THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FULFILLMENT_ACTOR_SCOPE_DENIED';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.admin_profiles ap
    WHERE ap.user_id=p_actor_user_id AND ap.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FULFILLMENT_ADMIN_PROFILE_REQUIRED';
  END IF;

  SELECT * INTO v_order
  FROM public.reseller_sales_orders
  WHERE id=p_order_id AND seller_tenant_id=p_tenant_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002',message='RESELLER_ORDER_NOT_FOUND';
  END IF;

  SELECT * INTO v_existing
  FROM public.reseller_order_fulfillment_recognitions
  WHERE seller_tenant_id=p_tenant_id AND idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF v_existing.reseller_order_id=p_order_id
       AND v_existing.amount_idr=p_amount_idr
       AND v_existing.fulfillment_reference=btrim(p_fulfillment_reference) THEN
      RETURN jsonb_build_object('ok',true,'recognition_id',v_existing.id,
        'order_id',p_order_id,'recognized_amount_idr',v_existing.amount_idr,'replayed',true);
    END IF;
    RAISE EXCEPTION USING errcode='23505',message='RESELLER_FULFILLMENT_IDEMPOTENCY_CONFLICT';
  END IF;

  IF v_order.payment_status <> 'paid'
     OR v_order.approval_status NOT IN ('approved','not_required')
     OR v_order.pricing_state <> 'finalized'
     OR v_order.order_status NOT IN ('submitted','accepted')
     OR v_order.fulfillment_status NOT IN ('packed','dispatched') THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_ORDER_NOT_READY_FOR_FULFILLMENT_RECOGNITION';
  END IF;

  SELECT coalesce(sum(amount_idr),0) INTO v_recognized_before
  FROM public.reseller_order_fulfillment_recognitions
  WHERE seller_tenant_id=p_tenant_id AND reseller_order_id=p_order_id;
  IF v_recognized_before + p_amount_idr > v_order.total_idr THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_FULFILLMENT_EXCEEDS_ORDER_TOTAL';
  END IF;
  v_recognized_after := v_recognized_before + p_amount_idr;

  v_fulfillment_date := (v_now AT TIME ZONE v_order.timezone)::date;
  SELECT id INTO v_period_id
  FROM public.fiscal_periods
  WHERE starts_on <= v_fulfillment_date
    AND ends_on >= v_fulfillment_date
    AND status IN ('open','reopened')
  ORDER BY starts_on DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_FULFILLMENT_FISCAL_PERIOD_NOT_OPEN';
  END IF;

  SELECT a.* INTO v_advance
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_tenant_id AND m.purpose='reseller_customer_advance'
    AND m.is_active AND a.is_active AND a.is_postable AND a.account_nature='liability';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_CUSTOMER_ADVANCE_COA_MAPPING_REQUIRED';
  END IF;

  SELECT a.* INTO v_revenue
  FROM public.reseller_finance_account_mappings m
  JOIN public.finance_chart_of_accounts a ON a.id=m.account_id AND a.tenant_id=m.tenant_id
  WHERE m.tenant_id=p_tenant_id AND m.purpose='reseller_sales_revenue'
    AND m.is_active AND a.is_active AND a.is_postable AND a.account_nature='revenue';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_SALES_REVENUE_COA_MAPPING_REQUIRED';
  END IF;

  INSERT INTO public.reseller_order_fulfillment_recognitions(
    seller_tenant_id,reseller_order_id,idempotency_key,fulfillment_reference,
    amount_idr,actor_user_id,fulfilled_at
  ) VALUES (
    p_tenant_id,p_order_id,btrim(p_idempotency_key),btrim(p_fulfillment_reference),
    p_amount_idr,p_actor_user_id,v_now
  ) RETURNING id INTO v_recognition_id;

  INSERT INTO public.finance_journal_entries(
    entry_code,fiscal_period_id,branch_id,source_type,source_id,entry_date,
    debit_account,credit_account,amount_idr,description,status,created_by,
    tenant_id,debit_account_id,credit_account_id
  ) VALUES (
    left('RSL-FUL-'||v_order.order_number::text||'-'||replace(v_recognition_id::text,'-',''),60),
    v_period_id,NULL,'reseller_order_fulfillment',v_recognition_id,v_fulfillment_date,
    v_advance.account_name,v_revenue.account_name,p_amount_idr,
    'Reseller fulfillment revenue recognition order '||v_order.order_number::text,
    'posted',p_actor_user_id,p_tenant_id,v_advance.id,v_revenue.id
  );

  UPDATE public.reseller_sales_orders
  SET fulfillment_status=CASE WHEN v_recognized_after=v_order.total_idr THEN 'delivered' ELSE 'dispatched' END,
      order_status=CASE WHEN v_recognized_after=v_order.total_idr THEN 'completed' ELSE order_status END,
      state_version=state_version+1,updated_at=v_now
  WHERE id=p_order_id AND seller_tenant_id=p_tenant_id;

  INSERT INTO public.reseller_order_events(order_id,event_type,from_status,to_status,actor_user_id,metadata)
  VALUES(p_order_id,'fulfillment.revenue_recognized',v_order.fulfillment_status,
    CASE WHEN v_recognized_after=v_order.total_idr THEN 'delivered' ELSE 'dispatched' END,
    p_actor_user_id,jsonb_build_object('recognition_id',v_recognition_id,
      'amount_idr',p_amount_idr,'cumulative_recognized_idr',v_recognized_after,
      'fulfillment_reference',btrim(p_fulfillment_reference)));

  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES(p_actor_user_id,'reseller_fulfillment_revenue_recognized',
    'reseller_sales_order',p_order_id::text,jsonb_build_object(
      'tenant_id',p_tenant_id,'recognition_id',v_recognition_id,
      'amount_idr',p_amount_idr,'cumulative_recognized_idr',v_recognized_after,
      'order_total_idr',v_order.total_idr));

  RETURN jsonb_build_object('ok',true,'recognition_id',v_recognition_id,
    'order_id',p_order_id,'recognized_amount_idr',p_amount_idr,
    'cumulative_recognized_idr',v_recognized_after,
    'remaining_advance_idr',v_order.total_idr-v_recognized_after,
    'fulfillment_status',CASE WHEN v_recognized_after=v_order.total_idr THEN 'delivered' ELSE 'dispatched' END,
    'replayed',false);
END;
$$;
REVOKE ALL ON FUNCTION public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.reseller_recognize_order_fulfillment_atomic(uuid,uuid,uuid,bigint,text,text) FROM service_role;



-- Owner/Finance-controlled, tenant-scoped COA mapping with explicit account
-- nature validation and idempotent audit history.
CREATE OR REPLACE FUNCTION public.reseller_set_finance_account_mapping_atomic(
  p_tenant_id uuid,
  p_actor_user_id uuid,
  p_purpose text,
  p_account_id uuid,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_mapping public.reseller_finance_account_mappings%rowtype;
  v_account public.finance_chart_of_accounts%rowtype;
  v_membership_role text;
  v_expected_nature text;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FINANCE_MAPPING_SERVICE_ROLE_REQUIRED';
  END IF;
  IF p_tenant_id IS NULL OR p_actor_user_id IS NULL OR p_account_id IS NULL OR p_purpose IS NULL
     OR p_purpose NOT IN ('bank_asset','reseller_customer_advance','reseller_sales_revenue','payment_fee_expense')
     OR length(btrim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 160 THEN
    RAISE EXCEPTION USING errcode='22023',message='RESELLER_FINANCE_MAPPING_INPUT_INVALID';
  END IF;

  SELECT role INTO v_membership_role
  FROM public.tenant_memberships
  WHERE tenant_id=p_tenant_id AND user_id=p_actor_user_id AND status='active';
  IF coalesce(v_membership_role,'') NOT IN ('tenant_owner','tenant_admin','finance')
     AND NOT EXISTS (
       SELECT 1 FROM auth.users au
       JOIN public.admin_profiles ap ON ap.user_id=au.id
       WHERE au.id=p_actor_user_id AND ap.is_active=true AND ap.role='owner'
         AND au.raw_app_meta_data->'platform_owner'='true'::jsonb
     ) THEN
    RAISE EXCEPTION USING errcode='42501',message='RESELLER_FINANCE_MAPPING_OWNER_OR_FINANCE_REQUIRED';
  END IF;

  v_expected_nature := CASE p_purpose
    WHEN 'bank_asset' THEN 'asset'
    WHEN 'reseller_customer_advance' THEN 'liability'
    WHEN 'reseller_sales_revenue' THEN 'revenue'
    WHEN 'payment_fee_expense' THEN 'expense'
  END;
  SELECT * INTO v_account
  FROM public.finance_chart_of_accounts
  WHERE id=p_account_id AND tenant_id=p_tenant_id
    AND is_active IS TRUE AND is_postable IS TRUE
    AND account_nature=v_expected_nature;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='23514',message='RESELLER_FINANCE_MAPPING_ACCOUNT_SCOPE_OR_NATURE_INVALID';
  END IF;

  SELECT * INTO v_mapping
  FROM public.reseller_finance_account_mappings
  WHERE tenant_id=p_tenant_id AND purpose=p_purpose
  FOR UPDATE;
  IF FOUND AND v_mapping.idempotency_key=p_idempotency_key THEN
    IF v_mapping.account_id=p_account_id AND v_mapping.is_active IS TRUE THEN
      RETURN jsonb_build_object('ok',true,'mapping_id',v_mapping.id,'purpose',p_purpose,'account_id',p_account_id,'replayed',true);
    END IF;
    RAISE EXCEPTION USING errcode='23505',message='RESELLER_FINANCE_MAPPING_IDEMPOTENCY_CONFLICT';
  END IF;

  INSERT INTO public.reseller_finance_account_mappings(
    tenant_id,purpose,account_id,approved_by,approved_at,idempotency_key,is_active
  ) VALUES (
    p_tenant_id,p_purpose,p_account_id,p_actor_user_id,v_now,btrim(p_idempotency_key),true
  )
  ON CONFLICT (tenant_id,purpose) DO UPDATE
    SET account_id=EXCLUDED.account_id,approved_by=EXCLUDED.approved_by,
        approved_at=EXCLUDED.approved_at,idempotency_key=EXCLUDED.idempotency_key,is_active=true
  RETURNING * INTO v_mapping;

  INSERT INTO public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  VALUES(p_actor_user_id,'reseller_finance_account_mapping_set',
    'reseller_finance_account_mapping',v_mapping.id::text,
    jsonb_build_object('tenant_id',p_tenant_id,'purpose',p_purpose,
      'account_id',p_account_id,'account_code',v_account.account_code,
      'account_nature',v_expected_nature));

  RETURN jsonb_build_object('ok',true,'mapping_id',v_mapping.id,
    'purpose',p_purpose,'account_id',p_account_id,'account_nature',v_expected_nature,'replayed',false);
END;
$$;
REVOKE ALL ON FUNCTION public.reseller_set_finance_account_mapping_atomic(uuid,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reseller_set_finance_account_mapping_atomic(uuid,uuid,text,uuid,text) TO service_role;



-- Pin the server-only Procurement AP settlement RPC ACL after the full
-- migration chain. The source migration that creates this RPC grants
-- service_role, but the disposable replay exposed an ACL drift that the
-- global callable-RPC contract correctly rejects. Keep browser roles denied.
DO $acl$
BEGIN
  IF to_regprocedure('public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Required Procurement settlement RPC is missing';
  END IF;
  REVOKE ALL ON FUNCTION public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
    FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)
    TO service_role;
END
$acl$;

COMMIT;
