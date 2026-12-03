-- Contract tests for reuse of a cash tender preallocated by the atomic POS sale RPC.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

select ok(
 position('POS_TENDER_PREALLOCATED_MISMATCH' in pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 ))>0,
 'preallocated cash tender must be validated before it is reused'
);
select ok(
 position('if v_total=0 then' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0,
 'normal tender allocation still inserts when no tender exists'
);
select ok(
 position('not exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0,
 'preallocated tender reuse is restricted to an unfinalized sale'
);
select ok(
 position('t.created_by=p_actor_user_id' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0
 and position('t.reference is null' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0,
 'only the actor-bound cash tender created by the sale RPC is reused'
);
select ok(
 position('public.pos_sale_receipts' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0,
 'cash finalization still creates an immutable receipt snapshot'
);
select ok(
 position('public.finance_journal_entries' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0
 and position('public.admin_audit_logs' in lower(pg_get_functiondef(
  'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
 )))>0,
 'cash finalization still posts Finance and audit records'
);
select ok(
 has_function_privilege('service_role','public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)','EXECUTE')
 and not has_function_privilege('authenticated','public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)','EXECUTE')
 and not has_function_privilege('anon','public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)','EXECUTE'),
 'tender finalization remains service-role-only'
);

select * from finish();
rollback;
