begin;
select plan(32);

select has_table('public','procurement_supplier_payments','supplier payment table exists');
select has_table('public','procurement_supplier_payment_settlements','supplier settlement table exists');
select has_function('public','procurement_record_supplier_payment',array['uuid','uuid','text','bigint','text','text','uuid'],'payment RPC exists');
select has_function('public','procurement_reconcile_supplier_payment',array['uuid','text','text','uuid'],'legacy settlement RPC remains for provenance but is disabled');
select has_function('public','procurement_reconcile_supplier_payment_verified',array['uuid','bigint','text','text','text','text','bigint','text','uuid'],'verified settlement RPC exists');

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
select ok(not has_function_privilege('service_role','public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE'),'legacy caller-hash settlement RPC is disabled even for service role');
select ok(has_function_privilege('service_role','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'service role can invoke verified settlement RPC');
select ok(not has_function_privilege('anon','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'anon cannot invoke verified settlement RPC');
select ok(not has_function_privilege('authenticated','public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)','EXECUTE'),'authenticated cannot invoke verified settlement RPC');

select has_column('public','procurement_supplier_payment_settlements','evidence_bucket','settlement evidence bucket is recorded');
select has_column('public','procurement_supplier_payment_settlements','evidence_object_path','settlement evidence object path is recorded');
select has_column('public','procurement_supplier_payment_settlements','evidence_mime_type','settlement evidence MIME is recorded');
select has_column('public','procurement_supplier_payment_settlements','evidence_size_bytes','settlement evidence byte size is recorded');
select has_column('public','procurement_supplier_payment_settlements','confirmed_amount_idr','independently confirmed settlement amount is recorded');
select has_column('public','procurement_supplier_payment_settlements','confirmed_provider_reference','independently confirmed provider reference is recorded');
select has_column('public','procurement_supplier_payment_settlements','verification_method','settlement verification method is recorded');
select has_column('public','procurement_supplier_payment_settlements','evidence_verified_at','server byte verification timestamp is recorded');

select ok(
  position('settlement-proofs/' in pg_get_functiondef('public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure))>0
  and position('p_evidence_sha256' in pg_get_functiondef('public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure))>0,
  'verified RPC validates deterministic evidence path and server-provided digest'
);
select ok(
  position('SUPPLIER_SETTLEMENT_BANK_EVIDENCE_MISMATCH' in pg_get_functiondef('public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure))>0,
  'confirmed bank statement amount and reference must match executed payment'
);
select ok(
  position('manual_bank_statement' in pg_get_functiondef('public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure))>0,
  'settlement is explicitly labelled as human-reviewed bank statement evidence, not provider API confirmation'
);
select ok(
  position('SUPPLIER_SETTLEMENT_BRANCH_FINANCE_ASSIGNMENT_REQUIRED' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'settlement reconciliation requires an active Finance assignment scoped to the invoice branch'
);
select ok(
  position('v_posting.prepared_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0
  and position('v_invoice.approved_by=p_actor_user_id' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  )) > 0,
  'settlement reconciler must be independent from AP preparation, posting, invoice approval and payment execution'
);

select ok(
  position('v_invoice.status not in (''posted'',''paid'')' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  ))>0
  and position('if v_invoice.status<>''posted'' then' in pg_get_functiondef(
    'public.procurement_reconcile_supplier_payment_verified(uuid,bigint,text,text,text,text,bigint,text,uuid)'::regprocedure
  ))>0,
  'idempotent retry may return an existing settlement after invoice paid but cannot create a second settlement'
);

select * from finish();
rollback;
