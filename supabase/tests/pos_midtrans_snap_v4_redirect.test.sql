begin;
select plan(4);
select ok(to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)') is not null,'Midtrans Snap persistence RPC exists');
select ok(pg_get_functiondef(to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)')) ilike '%snap/v4/redirection%','RPC accepts the Snap v4 redirection path');
select ok(has_function_privilege('service_role',to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)'),'EXECUTE'),'service_role can persist verified Snap response');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text)'),'EXECUTE'),'authenticated cannot persist Snap response directly');
select * from finish();
rollback;
