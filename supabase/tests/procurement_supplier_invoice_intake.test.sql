begin;
select plan(25);

select ok(to_regprocedure(
  'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)'
) is not null, 'supplier invoice intake RPC exists');
select ok((select relrowsecurity from pg_class where oid='public.procurement_supplier_invoices'::regclass),
  'supplier invoice rows remain protected by RLS');
select ok(not has_table_privilege('anon','public.procurement_supplier_invoices','SELECT'),
  'anon cannot read supplier invoices');
select ok(not has_table_privilege('authenticated','public.procurement_supplier_invoices','SELECT'),
  'authenticated cannot read supplier invoices directly');
select ok(has_table_privilege('service_role','public.procurement_supplier_invoices','SELECT'),
  'service role can read supplier invoices');
select ok(not has_function_privilege('anon',
  'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)',
  'EXECUTE'), 'anon cannot call invoice intake RPC');
select ok(not has_function_privilege('authenticated',
  'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)',
  'EXECUTE'), 'authenticated cannot call invoice intake RPC');
select ok(has_function_privilege('service_role',
  'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)',
  'EXECUTE'), 'service role can call invoice intake RPC');
select ok(not (select prosecdef from pg_proc
  where oid='public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)'::regprocedure),
  'intake RPC remains invoker-security and relies on the service-role caller');
select ok((select public from storage.buckets where id='dlice-supplier-invoice-proofs') is false,
  'supplier invoice proof bucket is private');
select ok((select file_size_limit=5242880 from storage.buckets where id='dlice-supplier-invoice-proofs'),
  'proof bucket enforces the 5 MiB limit');
select ok((select allowed_mime_types @> array['application/pdf','image/jpeg','image/png','image/webp']
  from storage.buckets where id='dlice-supplier-invoice-proofs'),
  'proof bucket allows only the intended document image formats');
select ok((select count(*)=3 from information_schema.columns
  where table_schema='public' and table_name='procurement_supplier_invoices'
    and column_name in ('attachment_sha256','attachment_mime_type','attachment_size_bytes')),
  'invoice records retain proof digest, MIME type and size');
select throws_ok(
  $$select public.procurement_receive_supplier_invoice(
    null,null,null,null,null,null,null,null,null,null,null,null,null,null,null
  )$$,
  '22023','SUPPLIER_INVOICE_INVALID_INPUT',
  'intake RPC rejects incomplete request before mutation'
);

insert into public.tenants(id,slug,legal_name,status,plan_code,settings) values
  ('c6100000-0000-4000-8000-000000000001','supplier-invoice-intake-a','Invoice Intake Test A','active','starter','{}'),
  ('c6100000-0000-4000-8000-000000000002','supplier-invoice-intake-b','Invoice Intake Test B','active','starter','{}');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values ('c6100000-0000-4000-8000-000000000010','authenticated','authenticated',
  'supplier-invoice-intake@invalid.example','{}','{}',now(),now());
insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values ('c6100000-0000-4000-8000-000000000010','branch_worker','Invoice Intake Test Buyer',true,'["procurement"]');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000010',
  'branch_manager','["procurement"]','active');
insert into public.branches(id,tenant_id,code,name,status) values
  ('c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000001','INV-INTAKE-A1','Invoice Intake A1','active'),
  ('c6100000-0000-4000-8000-000000000102','c6100000-0000-4000-8000-000000000001','INV-INTAKE-A2','Invoice Intake A2','active'),
  ('c6100000-0000-4000-8000-000000000201','c6100000-0000-4000-8000-000000000002','INV-INTAKE-B1','Invoice Intake B1','active');
insert into public.job_positions(code,title,department,job_description,default_permissions,recommended_headcount_per_branch,is_head_office,is_active)
values ('supplier-invoice-intake-test','Invoice Intake Test Buyer','Procurement','Disposable invoice intake test role','["procurement"]',1,false,true);
insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by)
select 'c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000010',id,'active',current_date,
  'c6100000-0000-4000-8000-000000000010'
from public.job_positions where code='supplier-invoice-intake-test';
insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,assigned_by)
select 'c6100000-0000-4000-8000-000000000102','c6100000-0000-4000-8000-000000000010',id,'active',current_date-30,current_date-1,
  'c6100000-0000-4000-8000-000000000010'
from public.job_positions where code='supplier-invoice-intake-test';
insert into public.suppliers(id,supplier_code,name,is_active) values
  ('c6100000-0000-4000-8000-000000000301','INV-INTAKE-A','Invoice Intake Supplier A',true);
insert into public.supplier_tenant_links(tenant_id,supplier_id,status,relationship_type,approved_by,approved_at,created_by)
values ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000301',
  'active','exclusive','c6100000-0000-4000-8000-000000000010',now(),'c6100000-0000-4000-8000-000000000010');
insert into public.purchase_orders(id,po_number,branch_id,supplier_id,status,subtotal_idr,requested_by)
values
  ('c6100000-0000-4000-8000-000000000401','INV-INTAKE-PO-A1','c6100000-0000-4000-8000-000000000101',
    'c6100000-0000-4000-8000-000000000301','ordered',1000,'c6100000-0000-4000-8000-000000000010'),
  ('c6100000-0000-4000-8000-000000000402','INV-INTAKE-PO-A2','c6100000-0000-4000-8000-000000000102',
    'c6100000-0000-4000-8000-000000000301','ordered',1000,'c6100000-0000-4000-8000-000000000010'),
  ('c6100000-0000-4000-8000-000000000403','INV-INTAKE-PO-B1','c6100000-0000-4000-8000-000000000201',
    'c6100000-0000-4000-8000-000000000301','ordered',1000,'c6100000-0000-4000-8000-000000000010');

insert into storage.objects(bucket_id,name,metadata)
select 'dlice-supplier-invoice-proofs',
  format('tenants/%s/branches/%s/invoice-proofs/%s-%s.pdf',tenant_id,branch_id,idempotency_key,digest),
  jsonb_build_object('mimetype','application/pdf','size',10)
from (values
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000501',repeat('a',64)),
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000501',repeat('b',64)),
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000502',repeat('c',64)),
  ('c6100000-0000-4000-8000-000000000002','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000503',repeat('d',64)),
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000102','c6100000-0000-4000-8000-000000000504',repeat('e',64)),
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000505',repeat('f',64)),
  ('c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101','c6100000-0000-4000-8000-000000000506',repeat('a',64))
) as proof(tenant_id,branch_id,idempotency_key,digest);

create temporary table supplier_invoice_intake_result(invoice_id uuid);
insert into supplier_invoice_intake_result
select (public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-TEST-001','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000501-'||repeat('a',64)||'.pdf',
  repeat('a',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000501',
  'c6100000-0000-4000-8000-000000000010'
)->>'invoice_id')::uuid;
select is(public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-TEST-001','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000501-'||repeat('a',64)||'.pdf',
  repeat('a',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000501',
  'c6100000-0000-4000-8000-000000000010'
)->>'created','false','identical request replays without creating a second invoice');
select is((public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-TEST-001','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000501-'||repeat('a',64)||'.pdf',
  repeat('a',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000501',
  'c6100000-0000-4000-8000-000000000010')->>'invoice_id')::uuid,
  (select invoice_id from supplier_invoice_intake_result),'idempotent replay returns the original invoice ID');
select is((select count(*)::integer from public.procurement_supplier_invoices
  where tenant_id='c6100000-0000-4000-8000-000000000001'),1,
  'idempotent retry leaves exactly one invoice');
select ok(exists(select 1 from public.admin_audit_logs
  where action='procurement.supplier_invoice.received'
    and entity_id=(select invoice_id::text from supplier_invoice_intake_result)),
  'invoice create and audit event commit together');
select throws_ok($$select public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-TEST-CHANGED','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000501-'||repeat('b',64)||'.pdf',
  repeat('b',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000501',
  'c6100000-0000-4000-8000-000000000010')$$,
  '23505','SUPPLIER_INVOICE_IDEMPOTENCY_KEY_REUSED','same key with changed payload is rejected');
select throws_ok($$select public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-TEST-001','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000502-'||repeat('c',64)||'.pdf',
  repeat('c',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000502',
  'c6100000-0000-4000-8000-000000000010')$$,
  '23505','SUPPLIER_INVOICE_NUMBER_EXISTS','duplicate supplier invoice number is rejected');
select throws_ok($$select public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000002','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000401','c6100000-0000-4000-8000-000000000301',
  'INV-CROSS-TENANT','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000002/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000503-'||repeat('d',64)||'.pdf',
  repeat('d',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000503',
  'c6100000-0000-4000-8000-000000000010')$$,
  '42501','SUPPLIER_INVOICE_BRANCH_SCOPE_DENIED','tenant A cannot create an invoice under tenant B identity');
select throws_ok($$select public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000102',
  'c6100000-0000-4000-8000-000000000402','c6100000-0000-4000-8000-000000000301',
  'INV-UNASSIGNED-BRANCH','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000102/invoice-proofs/c6100000-0000-4000-8000-000000000504-'||repeat('e',64)||'.pdf',
  repeat('e',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000504',
  'c6100000-0000-4000-8000-000000000010')$$,
  '42501','SUPPLIER_INVOICE_BRANCH_ASSIGNMENT_REQUIRED','expired branch assignment cannot authorize invoice intake');
select throws_ok($$select public.procurement_receive_supplier_invoice(
  'c6100000-0000-4000-8000-000000000001','c6100000-0000-4000-8000-000000000101',
  'c6100000-0000-4000-8000-000000000403','c6100000-0000-4000-8000-000000000301',
  'INV-CROSS-BRANCH-PO','2026-12-01',null,1000,100,
  'tenants/c6100000-0000-4000-8000-000000000001/branches/c6100000-0000-4000-8000-000000000101/invoice-proofs/c6100000-0000-4000-8000-000000000506-'||repeat('a',64)||'.pdf',
  repeat('a',64),'application/pdf',10,'c6100000-0000-4000-8000-000000000506',
  'c6100000-0000-4000-8000-000000000010')$$,
  '23514','SUPPLIER_INVOICE_ELIGIBLE_PURCHASE_ORDER_REQUIRED','invoice cannot reference a purchase order from another branch');

select ok(
  position('metadata->>''mimetype''' in pg_get_functiondef(
    'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'invoice intake verifies stored object MIME type against the declared MIME type'
);
select ok(
  position('metadata->>''size''' in pg_get_functiondef(
    'public.procurement_receive_supplier_invoice(uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'invoice intake verifies stored object size against the declared size'
);

select * from finish();
rollback;
