begin;
select plan(14);

select has_table('public','procurement_supplier_payments','supplier payment table exists');
select has_table('public','procurement_supplier_payment_settlements','supplier settlement table exists');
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
select ok(has_function_privilege('service_role','public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)','EXECUTE'),'service role can reconcile supplier settlement');

select * from finish();
rollback;
