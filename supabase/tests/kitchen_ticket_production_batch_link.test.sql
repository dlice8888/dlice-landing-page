begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

select ok(exists(select 1 from information_schema.columns where table_schema='public'
 and table_name='kitchen_ticket_items' and column_name='production_batch_id'),
 'kitchen ticket items expose production batch linkage');
select ok(exists(select 1 from pg_constraint where conname='kitchen_ticket_items_production_batch_fk'),
 'ticket item batch reference is a foreign key');
select ok(exists(select 1 from pg_indexes where schemaname='public' and indexname='kitchen_ticket_items_production_batch_idx'),
 'production batch linkage is indexed');
select ok((select relrowsecurity and relforcerowsecurity from pg_class
 where oid='public.kitchen_ticket_production_link_events'::regclass),
 'production link events force RLS');
select ok(not has_table_privilege('anon','public.kitchen_ticket_production_link_events','SELECT')
 and not has_table_privilege('authenticated','public.kitchen_ticket_production_link_events','SELECT')
 and not has_table_privilege('service_role','public.kitchen_ticket_production_link_events','INSERT'),
 'production link events deny direct client and service-role writes');
select ok(has_function_privilege('service_role',
 'public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)','EXECUTE')
 and not has_function_privilege('authenticated',
 'public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)','EXECUTE'),
 'link RPC is service-role only');
select ok((select prosecdef from pg_proc
 where oid='public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)'::regprocedure),
 'link RPC uses controlled security definer');
select ok((select proconfig @> array['search_path=""'] from pg_proc
 where oid='public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)'::regprocedure),
 'link RPC uses empty search path');
select ok((select prosrc like '%pos_actor_can_access_branch%' from pg_proc
 where oid='public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)'::regprocedure),
 'link RPC checks branch authorization');
select ok((select prosrc like '%permissions%' and prosrc like '%production%' from pg_proc
 where oid='public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)'::regprocedure),
 'link RPC checks production permission');
select ok((select prosrc like '%coalesce(%' and prosrc like '%false%' from pg_proc
 where oid='public.kitchen_link_ticket_item_production_batch(uuid,uuid,uuid,text)'::regprocedure),
 'missing tenant membership permissions fail closed');
select ok((select prosrc like '%tenant_product_catalog%' and prosrc like '%mapping_status%approved%' from pg_proc
 where oid='public.kitchen_guard_ticket_production_batch_link()'::regprocedure),
 'link trigger requires approved tenant product mapping');
select ok((select prosrc like '%KITCHEN_PRODUCTION_BATCH_SCOPE_OR_PRODUCT_MISMATCH%' from pg_proc
 where oid='public.kitchen_guard_ticket_production_batch_link()'::regprocedure),
 'link trigger enforces same branch and recipe product');
select ok((select prosrc like '%KITCHEN_PRODUCTION_BATCH_LINK_IMMUTABLE%' from pg_proc
 where oid='public.kitchen_guard_ticket_production_batch_link()'::regprocedure),
 'batch link cannot be reassigned after creation');

select * from finish();
rollback;
