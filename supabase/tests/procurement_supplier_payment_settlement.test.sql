begin;
select plan(29);

select has_table('public','procurement_supplier_payments','supplier payment table exists');
select has_table('public','procurement_supplier_payment_settlements','supplier settlement table exists');
select ok(exists(
  select 1 from storage.buckets
  where id='dlice-supplier-invoice-proofs'
    and name='dlice-supplier-invoice-proofs'
    and public is false
    and file_size_limit=5242880
    and allowed_mime_types @> array['application/pdf','image/jpeg','image/png','image/webp']
), 'supplier settlement evidence bucket is private, 5 MiB bounded and MIME restricted');
select has_function('public','procurement_record_supplier_payment',array['uuid','uuid','text','bigint','text','text','uuid'],'payment RPC exists');
select has_function('public','procurement_reconcile_supplier_payment',array['uuid','text','text','uuid'],'settlement RPC exists');

select ok(coalesce((select relrowsecurity from pg_class where oid='public.procurement_supplier_payments'::regclass),false),'payment RLS enabled');
select ok(coalesce((select relrowsecurity from pg_class where oid='public.procurement_supplier_payment_settlements'::regclass),false),'settlement RLS enabled');
select ok(not has_table_privilege('anon','public.procurement_supplier_payments','SELECT'),'anon cannot read supplier payments');
select ok(not has_table_privilege('authenticated','public.procurement_supplier_payments','SELECT'),'authenticated cannot read supplier payments');
select ok(not has_table_privilege('anon','public.procurement_supplier_payment_settlements','SELECT'),'anon cannot read settlements');
select ok(not has_table_privilege('authenticated','public.procurement_supplier_payment_settlements','SELECT'),'authenticated cannot read settlements');

select ok(exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid
  where c.relname='procurement_supplier_payments' and t.tgname='procurement_supplier_payments_immutable' and not t.tgisinternal),'payment records are immutable');
select ok(exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid
  where c.relname='procurement_supplier_payment_settlements' and t.tgname='procurement_supplier_payment_settlements_immutable' and not t.tgisinternal),'settlement records are immutable');
select ok(has_function_privilege('service_role','public.procurement_record_supplier_payment(uuid,uuid,text,bigint,text,text,uuid)','EXECUTE'),'service role can record supplier payment');
select ok(not has_function_privilege('service_role','public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE'),'legacy hash-only settlement RPC is disabled');
select has_function('public','procurement_reconcile_supplier_payment_verified',array['uuid','bigint','text','text','text','text','bigint','text','uuid'],'verified settlement RPC exists');
select ok(has_function_privilege('service_role','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'service role can invoke verified settlement RPC');
select ok(not has_function_privilege('anon','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'anon cannot invoke verified settlement RPC');
select ok(not has_function_privilege('authenticated','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'authenticated cannot invoke verified settlement RPC');
select ok(not (select prosecdef from pg_proc where oid='public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure)
  and (select proconfig @> array['search_path=""'] from pg_proc where oid='public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure),
  'verified settlement RPC is SECURITY INVOKER with empty search_path');
select has_column('public','procurement_supplier_payment_settlements','evidence_object_path','settlement stores verified object path');
select has_column('public','procurement_supplier_payment_settlements','evidence_mime_type','settlement stores verified MIME type');
select has_column('public','procurement_supplier_payment_settlements','evidence_size_bytes','settlement stores verified byte size');
select ok(exists(select 1 from pg_constraint where conrelid='public.procurement_supplier_payment_settlements'::regclass
  and conname='procurement_supplier_payment_settlements_evidence_object_metadata_check'),
  'verified evidence metadata is constrained as a complete tuple');
select ok(
  position('evidence_mime_type IS NOT NULL' in pg_get_constraintdef((
    select oid from pg_constraint
    where conrelid='public.procurement_supplier_payment_settlements'::regclass
      and conname='procurement_supplier_payment_settlements_evidence_object_metadata_check'
  ))) > 0
  and position('evidence_size_bytes IS NOT NULL' in pg_get_constraintdef((
    select oid from pg_constraint
    where conrelid='public.procurement_supplier_payment_settlements'::regclass
      and conname='procurement_supplier_payment_settlements_evidence_object_metadata_check'
  ))) > 0,
  'non-null evidence object path requires non-null MIME type and byte size'
);
select ok(
  position('SUPPLIER_SETTLEMENT_EVIDENCE_OBJECT_SCOPE_MISMATCH' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0
  and position('SUPPLIER_SETTLEMENT_PROVIDER_AMOUNT_OR_REFERENCE_MISMATCH' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'verified settlement binds evidence object, confirmed amount and provider reference');
select ok(
  position('SUPPLIER_SETTLEMENT_IDEMPOTENCY_CONFLICT' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0
  and position('INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0
  and position('SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'verified settlement enforces idempotency, segregation of duties and active Finance assignment');

select ok(
  position('SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)'::regprocedure
  )) > 0,
  'settlement reconciliation requires an active Finance assignment scoped to the invoice branch'
);

select ok(
  position('v_posting.prepared_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)'::regprocedure
  )) > 0
  and position('v_invoice.approved_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)'::regprocedure
  )) > 0,
  'settlement reconciler must be independent from AP preparation, posting, invoice approval and payment execution'
);

select * from finish();
rollback;
