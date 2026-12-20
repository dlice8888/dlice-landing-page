BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(9);

-- The canonical disposable fixture supplies two tenants and two branches.
-- All identities and business rows created here are rolled back at the end.
INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  'b1000000-0000-4000-8000-000000000001',
  'authenticated', 'authenticated', 'finance-journal-trigger@invalid.example', '',
  now(), '{}'::jsonb, '{}'::jsonb, now(), now()
);

INSERT INTO public.admin_profiles (user_id, role, display_name)
VALUES (
  'b1000000-0000-4000-8000-000000000001',
  'owner',
  'Finance Journal Trigger Test'
);

-- The POS tenant payment policy requires an active tenant membership.
-- Use the canonical disposable tenant that owns the fixture branch.
INSERT INTO public.tenant_memberships (tenant_id, user_id, role, permissions, status)
VALUES (
  '00000000-0000-4000-8000-000000000002',
  'b1000000-0000-4000-8000-000000000001',
  'tenant_owner',
  '["*"]'::jsonb,
  'active'
);

INSERT INTO public.pos_shifts (id, branch_id, opened_by)
VALUES (
  'b1000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000102',
  'b1000000-0000-4000-8000-000000000001'
);

INSERT INTO public.pos_sales (
  id, transaction_code, branch_id, shift_id, cashier_user_id,
  subtotal_idr, total_idr, payment_method, payment_status
) VALUES (
  'b1000000-0000-4000-8000-000000000003',
  'FIN-JOURNAL-TENANT-TEST',
  '00000000-0000-4000-8000-000000000102',
  'b1000000-0000-4000-8000-000000000002',
  'b1000000-0000-4000-8000-000000000001',
  10000, 10000, 'cash', 'paid'
);

INSERT INTO public.payment_settlements (
  id, settlement_code, payment_method, settlement_date, gross_amount_idr, tenant_id
) VALUES
  ('b1000000-0000-4000-8000-000000000004', 'FIN-JOURNAL-SETTLEMENT-A',
   'bank_transfer', current_date, 10000, '00000000-0000-4000-8000-000000000002'),
  ('b1000000-0000-4000-8000-000000000005', 'FIN-JOURNAL-SETTLEMENT-B',
   'qris', current_date, 10000, '00000000-0000-4000-8000-000000000002');

-- POS payment derives tenant from pos_sales.branch_id -> branches.tenant_id.
INSERT INTO public.finance_journal_entries (
  entry_code, branch_id, source_type, source_id, entry_date,
  debit_account, credit_account, amount_idr, description
) VALUES (
  'FIN-JOURNAL-POS-PAYMENT-OK',
  '00000000-0000-4000-8000-000000000102',
  'pos_sale_payment',
  'b1000000-0000-4000-8000-000000000003',
  current_date, 'cash', 'sales', 10000, 'POS tenant attribution test'
);

SELECT is(
  (SELECT tenant_id FROM public.finance_journal_entries WHERE entry_code='FIN-JOURNAL-POS-PAYMENT-OK'),
  '00000000-0000-4000-8000-000000000002'::uuid,
  'POS payment journal inherits tenant from the sale branch'
);

SELECT throws_ok(
  $$INSERT INTO public.finance_journal_entries (
      entry_code, tenant_id, branch_id, source_type, source_id, entry_date,
      debit_account, credit_account, amount_idr, description
    ) VALUES (
      'FIN-JOURNAL-POS-PAYMENT-CONFLICT',
      'aa712d6a-ffc5-44c5-a15b-11054b83b26c',
      '00000000-0000-4000-8000-000000000102',
      'pos_sale_payment', 'b1000000-0000-4000-8000-000000000003',
      current_date, 'cash', 'sales', 10000, 'must reject tenant mismatch'
    )$$,
  '23514',
  'POS_JOURNAL_TENANT_SOURCE_MISMATCH',
  'POS payment rejects caller-supplied foreign tenant'
);

SELECT throws_ok(
  $$INSERT INTO public.finance_journal_entries (
      entry_code, branch_id, source_type, source_id, entry_date,
      debit_account, credit_account, amount_idr, description
    ) VALUES (
      'FIN-JOURNAL-POS-PAYMENT-MISSING',
      '00000000-0000-4000-8000-000000000102',
      'pos_sale_payment', 'b1000000-0000-4000-8000-000000000099',
      current_date, 'cash', 'sales', 10000, 'must reject missing sale'
    )$$,
  '23514',
  'POS_PAYMENT_JOURNAL_SOURCE_TENANT_NOT_FOUND',
  'POS payment rejects missing source sale'
);

-- Both settlement source types inherit the settlement tenant.
INSERT INTO public.finance_journal_entries (
  entry_code, branch_id, source_type, source_id, entry_date,
  debit_account, credit_account, amount_idr, description
) VALUES
  ('FIN-JOURNAL-MANUAL-SETTLEMENT-OK',
   '00000000-0000-4000-8000-000000000102',
   'pos_manual_settlement', 'b1000000-0000-4000-8000-000000000004',
   current_date, 'bank', 'clearing', 10000, 'manual settlement tenant test'),
  ('FIN-JOURNAL-MIDTRANS-SETTLEMENT-OK',
   '00000000-0000-4000-8000-000000000102',
   'pos_midtrans_settlement', 'b1000000-0000-4000-8000-000000000005',
   current_date, 'bank', 'clearing', 10000, 'Midtrans settlement tenant test');

SELECT is(
  (SELECT tenant_id FROM public.finance_journal_entries WHERE entry_code='FIN-JOURNAL-MANUAL-SETTLEMENT-OK'),
  '00000000-0000-4000-8000-000000000002'::uuid,
  'manual settlement journal inherits tenant from payment settlement'
);

SELECT is(
  (SELECT tenant_id FROM public.finance_journal_entries WHERE entry_code='FIN-JOURNAL-MIDTRANS-SETTLEMENT-OK'),
  '00000000-0000-4000-8000-000000000002'::uuid,
  'Midtrans settlement journal inherits tenant from payment settlement'
);

SELECT throws_ok(
  $$INSERT INTO public.finance_journal_entries (
      entry_code, branch_id, source_type, source_id, entry_date,
      debit_account, credit_account, amount_idr, description
    ) VALUES (
      'FIN-JOURNAL-SETTLEMENT-BRANCH-MISMATCH',
      'aa712d6a-ffc5-44c5-a15b-11054b83b26d',
      'pos_manual_settlement', 'b1000000-0000-4000-8000-000000000004',
      current_date, 'bank', 'clearing', 10000, 'must reject branch tenant mismatch'
    )$$,
  '23514',
  'POS_SETTLEMENT_JOURNAL_BRANCH_TENANT_MISMATCH',
  'settlement journal rejects branch owned by another tenant'
);

SELECT throws_ok(
  $$INSERT INTO public.finance_journal_entries (
      entry_code, tenant_id, branch_id, source_type, source_id, entry_date,
      debit_account, credit_account, amount_idr, description
    ) VALUES (
      'FIN-JOURNAL-SETTLEMENT-TENANT-MISMATCH',
      'aa712d6a-ffc5-44c5-a15b-11054b83b26c',
      '00000000-0000-4000-8000-000000000102',
      'pos_midtrans_settlement', 'b1000000-0000-4000-8000-000000000005',
      current_date, 'bank', 'clearing', 10000, 'must reject settlement tenant mismatch'
    )$$,
  '23514',
  'POS_JOURNAL_TENANT_SOURCE_MISMATCH',
  'settlement journal rejects caller-supplied foreign tenant'
);

SELECT throws_ok(
  $$INSERT INTO public.finance_journal_entries (
      entry_code, source_type, source_id, entry_date,
      debit_account, credit_account, amount_idr, description
    ) VALUES (
      'FIN-JOURNAL-SETTLEMENT-MISSING',
      'pos_manual_settlement', 'b1000000-0000-4000-8000-000000000099',
      current_date, 'bank', 'clearing', 10000, 'must reject missing settlement'
    )$$,
  '23514',
  'POS_SETTLEMENT_JOURNAL_SOURCE_TENANT_NOT_FOUND',
  'settlement journal rejects missing settlement source'
);

SELECT ok(
  NOT has_function_privilege('service_role','public.finance_enforce_pos_journal_tenant_attribution()','EXECUTE'),
  'service_role cannot directly execute the trigger-only helper'
);

SELECT * FROM finish();
ROLLBACK;
