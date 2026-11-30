BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(15);

-- Two tenants (Standard + Reseller), branch cashiers, tenant Finance and global HQ Finance.
INSERT INTO auth.users
(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
('f9000000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa.hq.finance@dlice.internal','',now(),'{}'::jsonb,'{}'::jsonb,now(),now()),
('f9000000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa.cashier.standard@dlice.internal','',now(),'{}'::jsonb,'{}'::jsonb,now(),now()),
('f9000000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa.cashier.reseller@dlice.internal','',now(),'{}'::jsonb,'{}'::jsonb,now(),now()),
('f9000000-0000-4000-8000-000000000004','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa.tenant.finance@dlice.internal','',now(),'{}'::jsonb,'{}'::jsonb,now(),now())
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.admin_profiles(user_id,username,role,display_name,is_active,permissions)
VALUES
('f9000000-0000-4000-8000-000000000001','qa_hq_finance_runtime','sales_admin','QA HQ Finance',true,'["finance"]'::jsonb),
('f9000000-0000-4000-8000-000000000002','qa_cashier_standard_runtime','sales_admin','QA Standard Cashier',true,'["pos"]'::jsonb),
('f9000000-0000-4000-8000-000000000003','qa_cashier_reseller_runtime','sales_admin','QA Reseller Cashier',true,'["pos"]'::jsonb),
('f9000000-0000-4000-8000-000000000004','qa_tenant_finance_runtime','sales_admin','QA Tenant Finance',true,'["finance"]'::jsonb)
ON CONFLICT(user_id) DO UPDATE SET is_active=excluded.is_active,permissions=excluded.permissions;

INSERT INTO public.tenants(id,slug,legal_name,status,account_type)
VALUES
('f9000000-0000-4000-8000-000000000010','qa-hq-standard-runtime','QA HQ Standard Runtime','active','standard'),
('f9000000-0000-4000-8000-000000000011','qa-hq-reseller-runtime','QA HQ Reseller Runtime','active','reseller')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.branches(id,code,name,status,tenant_id)
VALUES
('f9000000-0000-4000-8000-000000000020','QA-HQ-STD','QA HQ Standard Branch','active','f9000000-0000-4000-8000-000000000010'),
('f9000000-0000-4000-8000-000000000021','QA-HQ-RSL','QA HQ Reseller Branch','active','f9000000-0000-4000-8000-000000000011')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.job_positions(id,code,title,department,job_description,default_permissions,is_head_office,is_active)
VALUES
('f9000000-0000-4000-8000-000000000030','qa-hq-finance-runtime','QA HQ Finance','finance','Disposable HQ finance authorization fixture','["finance"]'::jsonb,true,true),
('f9000000-0000-4000-8000-000000000031','qa-tenant-finance-runtime','QA Tenant Finance','finance','Disposable tenant finance authorization fixture','["finance"]'::jsonb,false,true),
('f9000000-0000-4000-8000-000000000032','qa-pos-cashier-runtime','QA Cashier','operations','Disposable cashier fixture','["pos"]'::jsonb,false,true)
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.tenant_memberships(tenant_id,user_id,role,permissions,status)
VALUES
('f9000000-0000-4000-8000-000000000010','f9000000-0000-4000-8000-000000000002','cashier','["pos"]'::jsonb,'active'),
('f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000003','cashier','["pos"]'::jsonb,'active'),
('f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000004','finance','["finance"]'::jsonb,'active')
ON CONFLICT(tenant_id,user_id) DO NOTHING;

INSERT INTO public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by)
VALUES
('f9000000-0000-4000-8000-000000000020','f9000000-0000-4000-8000-000000000001','f9000000-0000-4000-8000-000000000030','active',current_date,'f9000000-0000-4000-8000-000000000001'),
('f9000000-0000-4000-8000-000000000021','f9000000-0000-4000-8000-000000000004','f9000000-0000-4000-8000-000000000031','active',current_date,'f9000000-0000-4000-8000-000000000001'),
('f9000000-0000-4000-8000-000000000020','f9000000-0000-4000-8000-000000000002','f9000000-0000-4000-8000-000000000032','active',current_date,'f9000000-0000-4000-8000-000000000001'),
('f9000000-0000-4000-8000-000000000021','f9000000-0000-4000-8000-000000000003','f9000000-0000-4000-8000-000000000032','active',current_date,'f9000000-0000-4000-8000-000000000001');

INSERT INTO public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status)
VALUES
('f9000000-0000-4000-8000-000000000040','f9000000-0000-4000-8000-000000000020','f9000000-0000-4000-8000-000000000002',0,0,'open'),
('f9000000-0000-4000-8000-000000000041','f9000000-0000-4000-8000-000000000021','f9000000-0000-4000-8000-000000000003',0,0,'open');

INSERT INTO public.payment_settings(method,display_name,is_enabled)
SELECT 'bank_transfer','QA Bank Transfer',true
WHERE NOT EXISTS(SELECT 1 FROM public.payment_settings WHERE method='bank_transfer');
UPDATE public.payment_settings SET is_enabled=true WHERE method='bank_transfer';

INSERT INTO public.pos_sales
(id,transaction_code,branch_id,shift_id,cashier_user_id,subtotal_idr,discount_idr,total_idr,payment_method,payment_status)
VALUES
('f9000000-0000-4000-8000-000000000050','QA-HQ-STD-001','f9000000-0000-4000-8000-000000000020','f9000000-0000-4000-8000-000000000040','f9000000-0000-4000-8000-000000000002',60000,0,60000,'bank_transfer','pending'),
('f9000000-0000-4000-8000-000000000051','QA-HQ-RSL-001','f9000000-0000-4000-8000-000000000021','f9000000-0000-4000-8000-000000000041','f9000000-0000-4000-8000-000000000003',60000,0,60000,'bank_transfer','pending');

INSERT INTO public.pos_manual_payment_submissions
(id,tenant_id,branch_id,sale_id,payment_method,amount_idr,external_reference,proof_storage_path,submitted_by,idempotency_key,payload_fingerprint)
VALUES
('f9000000-0000-4000-8000-000000000060','f9000000-0000-4000-8000-000000000010','f9000000-0000-4000-8000-000000000020','f9000000-0000-4000-8000-000000000050','bank_transfer',60000,'QA-BANK-STD-001','qa-runtime/standard-proof.png','f9000000-0000-4000-8000-000000000002','qa-hq-std-submit-001',repeat('a',64)),
('f9000000-0000-4000-8000-000000000061','f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000021','f9000000-0000-4000-8000-000000000051','bank_transfer',60000,'QA-BANK-RSL-001','qa-runtime/reseller-proof.png','f9000000-0000-4000-8000-000000000003','qa-hq-rsl-submit-001',repeat('b',64));

SELECT ok(
 NOT EXISTS(SELECT 1 FROM public.tenant_memberships WHERE user_id='f9000000-0000-4000-8000-000000000001'),
 'HQ Finance fixture has no tenant membership in either tenant'
);
SELECT ok(
 EXISTS(SELECT 1 FROM public.branch_assignments ba JOIN public.job_positions jp ON jp.id=ba.job_position_id
  WHERE ba.user_id='f9000000-0000-4000-8000-000000000001' AND jp.is_head_office IS TRUE AND jp.default_permissions @> '["finance"]'::jsonb),
 'HQ Finance has a valid Head Office Finance assignment'
);
SELECT ok(
 EXISTS(SELECT 1 FROM public.tenant_memberships WHERE user_id='f9000000-0000-4000-8000-000000000004' AND role='finance')
 AND NOT EXISTS(SELECT 1 FROM public.branch_assignments ba JOIN public.job_positions jp ON jp.id=ba.job_position_id
  WHERE ba.user_id='f9000000-0000-4000-8000-000000000004' AND jp.is_head_office IS TRUE),
 'tenant Finance fixture is not Head Office Finance'
);

SELECT set_config('request.jwt.claim.role','service_role',true);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

SELECT throws_ok(
 $$SELECT public.pos_decide_manual_payment_atomic(
  'f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000021',
  'f9000000-0000-4000-8000-000000000004','f9000000-0000-4000-8000-000000000061',
  'approved','Tenant finance cannot approve global HQ payment'
 )$$,
 '42501','POS_MANUAL_PAYMENT_HQ_AUTHORITY_REQUIRED',
 'tenant Finance cannot approve a global payment without Head Office authority'
);
SELECT throws_ok(
 $$SELECT public.pos_decide_manual_payment_atomic(
  'f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000021',
  'f9000000-0000-4000-8000-000000000003','f9000000-0000-4000-8000-000000000061',
  'approved','Submitter cannot approve own payment'
 )$$,
 '42501','POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED',
 'cashier cannot approve their own submitted proof'
);
SELECT throws_ok(
 $$SELECT public.pos_decide_manual_payment_atomic(
  'f9000000-0000-4000-8000-000000000010','f9000000-0000-4000-8000-000000000020',
  'f9000000-0000-4000-8000-000000000001','f9000000-0000-4000-8000-000000000061',
  'approved','Cross-tenant identifiers must match the submission'
 )$$,
 'P0002','POS_MANUAL_PAYMENT_SUBMISSION_NOT_FOUND',
 'HQ approval cannot rebind a submission to another tenant or branch'
);

SELECT is(
 (public.pos_decide_manual_payment_atomic(
  'f9000000-0000-4000-8000-000000000010','f9000000-0000-4000-8000-000000000020',
  'f9000000-0000-4000-8000-000000000001','f9000000-0000-4000-8000-000000000060',
  'approved','Verified Standard tenant bank transfer proof'
 )->>'paymentStatus'),
 'paid',
 'HQ Finance approves and finalizes Standard tenant payment without tenant membership'
);
SELECT is(
 (public.pos_decide_manual_payment_atomic(
  'f9000000-0000-4000-8000-000000000011','f9000000-0000-4000-8000-000000000021',
  'f9000000-0000-4000-8000-000000000001','f9000000-0000-4000-8000-000000000061',
  'approved','Verified Reseller tenant bank transfer proof'
 )->>'paymentStatus'),
 'paid',
 'HQ Finance approves and finalizes Reseller tenant payment without tenant membership'
);
SELECT is(
 (SELECT count(*)::integer FROM public.pos_sale_tenders
  WHERE sale_id IN ('f9000000-0000-4000-8000-000000000050','f9000000-0000-4000-8000-000000000051')),
 2,
 'each cross-tenant approval allocates exactly one tender'
);
SELECT is(
 (SELECT count(*)::integer FROM public.pos_sale_receipts
  WHERE sale_id IN ('f9000000-0000-4000-8000-000000000050','f9000000-0000-4000-8000-000000000051')),
 2,
 'each cross-tenant approval creates one immutable receipt'
);
SELECT is(
 (SELECT count(*)::integer FROM public.finance_journal_entries
  WHERE source_type='pos_sale_payment' AND source_id IN ('f9000000-0000-4000-8000-000000000050','f9000000-0000-4000-8000-000000000051')),
 2,
 'each cross-tenant approval creates one Finance journal entry'
);

SELECT is(
 (SELECT count(*)::integer FROM public.pos_manual_payment_decisions
  WHERE submission_id IN ('f9000000-0000-4000-8000-000000000060','f9000000-0000-4000-8000-000000000061')
    AND decision='approved' AND approver_user_id='f9000000-0000-4000-8000-000000000001'),
 2,
 'only the HQ Finance actor records the two approved decisions'
);
SELECT is(
 (SELECT count(*)::integer FROM public.pos_sales
  WHERE id IN ('f9000000-0000-4000-8000-000000000050','f9000000-0000-4000-8000-000000000051')
    AND payment_status='paid'),
 2,
 'both tenant sales reach paid status'
);
SELECT is(
 (SELECT sum(amount_idr)::bigint FROM public.pos_sale_tenders
  WHERE sale_id IN ('f9000000-0000-4000-8000-000000000050','f9000000-0000-4000-8000-000000000051')),
 120000::bigint,
 'tender allocation reconciles exactly to the two sale totals'
);
SELECT is(
 (SELECT count(*)::integer FROM public.admin_audit_logs
  WHERE action='pos_manual_payment_approved'
    AND entity_id IN ('f9000000-0000-4000-8000-000000000060','f9000000-0000-4000-8000-000000000061')),
 2,
 'each HQ approval is auditable'
);

SELECT * FROM finish();
ROLLBACK;
