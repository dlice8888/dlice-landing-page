begin;
create extension if not exists pgtap with schema extensions;
select plan(14);
select has_table('public','finished_goods_inventory_mappings','approved mapping table exists');
select has_table('public','finished_goods_inventory_mapping_requests','mapping request table exists');
select has_table('public','finished_goods_inventory_outbox','FG inventory outbox exists');
select has_table('public','finished_goods_inventory_mapping_events','mapping event history exists');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.finished_goods_inventory_mappings'::regclass),'mapping table has forced RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.finished_goods_inventory_outbox'::regclass),'outbox has forced RLS');
select ok(not has_table_privilege('anon','public.finished_goods_inventory_mappings','SELECT'),'anon cannot read mapping table');
select ok(not has_table_privilege('authenticated','public.finished_goods_inventory_mappings','SELECT'),'authenticated cannot read mapping table directly');
select ok(not has_table_privilege('service_role','public.finished_goods_inventory_mappings','INSERT'),'service role cannot bypass mapping approval RPC');
select ok(has_function_privilege('service_role','public.finished_goods_inventory_mapping_request(uuid,uuid,uuid,uuid,uuid,uuid,text,uuid,text)','EXECUTE'),'service role can request a mapping');
select ok(not has_function_privilege('authenticated','public.finished_goods_inventory_mapping_request(uuid,uuid,uuid,uuid,uuid,uuid,text,uuid,text)','EXECUTE'),'authenticated cannot call service mapping RPC directly');
select ok(has_function_privilege('service_role','public.finished_goods_inventory_mapping_review(uuid,boolean,uuid)','EXECUTE'),'service role can review a mapping');
select ok(has_function_privilege('service_role','public.finished_goods_inventory_post_movement(uuid,uuid)','EXECUTE'),'service role can process FG inventory outbox');
select ok(exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relname='finished_goods_movements'
 and t.tgname='finished_goods_inventory_outbox_enqueue' and not t.tgisinternal),'FG ledger movements enqueue inventory bridge events');
select ok(position('inventory_post_stock_ledger' in lower(pg_get_functiondef(
 to_regprocedure('public.finished_goods_inventory_post_movement(uuid,uuid)'))))>0,
 'bridge posts through immutable Inventory v2 stock ledger RPC');
select * from finish();
rollback;
