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
  purpose text NOT NULL CHECK (purpose IN ('bank_asset','reseller_receivable','payment_fee_expense')),
  account_id uuid NOT NULL,
  approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_at timestamptz NOT NULL DEFAULT statement_timestamp(),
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
  payment_record_id uuid NOT NULL,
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
  CONSTRAINT reseller_order_receipt_payment_unique UNIQUE (payment_record_id),
  CONSTRAINT reseller_order_receipt_payment_scope_fk
    FOREIGN KEY (payment_record_id, seller_tenant_id, reseller_order_id)
    REFERENCES public.reseller_order_payment_records(id, seller_tenant_id, reseller_order_id) ON DELETE RESTRICT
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
CREATE POLICY reseller_order_payment_deny_client
  ON public.reseller_order_payment_records FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reseller_order_payment_records TO service_role;

ALTER TABLE public.reseller_finance_account_mappings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_finance_account_mappings FORCE ROW LEVEL SECURITY;
CREATE POLICY reseller_finance_mapping_deny_client
  ON public.reseller_finance_account_mappings FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reseller_finance_account_mappings TO service_role;

ALTER TABLE public.reseller_order_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reseller_order_receipts FORCE ROW LEVEL SECURITY;
CREATE POLICY reseller_order_receipt_deny_client
  ON public.reseller_order_receipts FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT SELECT, INSERT ON public.reseller_order_receipts TO service_role;

REVOKE ALL ON FUNCTION public.dlice_reject_reseller_receipt_mutation() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dlice_reject_reseller_receipt_mutation() TO service_role;

COMMIT;
