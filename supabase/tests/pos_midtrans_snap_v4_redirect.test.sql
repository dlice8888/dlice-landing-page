begin;
select plan(4);
select ok(to_regprocedure('public.pos_create_payment_intent_atomic(uuid,uuid,uuid,uuid,text,text,text)') is null,'new Midtrans payment-intent creation RPC is decommissioned');
select ok(to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)') is null,'new Midtrans Snap attachment RPC is decommissioned');
select ok(exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='pos_apply_provider_event_atomic'),'verified historical provider-event applier remains available');
select ok(exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='pos_apply_provider_event_atomic' and has_function_privilege('service_role',p.oid,'EXECUTE') and not has_function_privilege('authenticated',p.oid,'EXECUTE')),'provider-event applier remains service-role only');
select * from finish();
rollback;
