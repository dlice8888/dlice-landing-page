-- Behavioral POS cash reconciliation and close-gate tests.
-- All committed multi-session fixtures are created and removed only in the disposable replay DB.
create extension if not exists pgtap with schema extensions;
begin;
select plan(28);

-- Static contracts retained as a baseline, but are not treated as behavioral proof.
select ok(
 exists(select 1 from pg_indexes where schemaname='public' and tablename='pos_cash_reconciliation_snapshots'
  and indexname='pos_cash_reconciliation_snapshots_shift_id_key' and indexdef ilike 'create unique index%'),
 'enforces one reconciliation snapshot per shift with a unique index'
);
select has_trigger(
 'public','pos_cash_reconciliation_snapshots','pos_cash_reconciliation_snapshot_immutable',
 'installs immutable snapshot trigger'
);
select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_idempotency_conflict%',
 'contains changed-payload rejection'
);
select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_existing.ledger_snapshot=v_ledger%',
 'compares the current ledger during replay'
);
select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_required%',
 'contains missing-snapshot close gate'
);
select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%pos_cash_reconciliation_stale%',
 'contains stale-snapshot close gate'
);
select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_reconciliation.tenant_id<>p_tenant_id%',
 'checks reconciliation tenant scope'
);
select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%v_reconciliation.branch_id<>p_branch_id%',
 'checks reconciliation branch scope'
);
select ok(
 not has_function_privilege('anon','public.reject_pos_cash_reconciliation_snapshot_mutation()','execute')
 and not has_function_privilege('authenticated','public.reject_pos_cash_reconciliation_snapshot_mutation()','execute'),
 'trigger function is not directly executable by client roles'
);
select ok(
 (select prosecdef=false from pg_proc where oid='public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure)
 and (select prosecdef=false from pg_proc where oid='public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 'preserves SECURITY INVOKER on both atomic POS RPCs'
);
select alike(
 pg_get_functiondef('public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure),
 '%insert into public.pos_sale_tenders%',
 'cash POS sale writes its final amount into the tender ledger'
);
select alike(
 pg_get_functiondef('public.pos_reconcile_cash_drawer_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%where shift_id=p_shift_id for update%',
 'reconciliation locks the shift row before replay or insert'
);
select alike(
 pg_get_functiondef('public.pos_close_shift_atomic(uuid,uuid,uuid,uuid,bigint,text)'::regprocedure),
 '%from public.pos_shifts where id=p_shift_id and branch_id=p_branch_id for update%',
 'close locks the shift row before evaluating the close gate'
);

-- Isolated disposable fixtures. All rows are rolled back at the end of this file.
insert into public.tenants(id,slug,legal_name,status,plan_code,settings) values
 ('b1000000-0000-4000-8000-000000000001','pos-cash-guard-test-a','POS Cash Guard Test A','active','starter','{}'),
 ('b1000000-0000-4000-8000-000000000002','pos-cash-guard-test-b','POS Cash Guard Test B','active','starter','{}');

insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values
 ('b1000000-0000-4000-8000-000000000010','authenticated','authenticated','pos-cash-guard-test-actor@invalid.example','{}','{}',now(),now()),
 ('b1000000-0000-4000-8000-000000000011','authenticated','authenticated','pos-cash-guard-test-actor-2@invalid.example','{}','{}',now(),now()),
 ('b1000000-0000-4000-8000-000000000012','authenticated','authenticated','pos-cash-guard-test-actor-3@invalid.example','{}','{}',now(),now());

insert into public.admin_profiles(user_id,role,display_name,is_active,permissions) values
 ('b1000000-0000-4000-8000-000000000010','owner','POS cash guard test actor',true,'["*"]'),
 ('b1000000-0000-4000-8000-000000000011','branch_worker','POS cash guard test actor 2',true,'["pos"]'),
 ('b1000000-0000-4000-8000-000000000012','branch_worker','POS cash guard test actor 3',true,'["pos"]');

insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status) values
 ('b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000010','tenant_owner','["*"]','active'),
 ('b1000000-0000-4000-8000-000000000002','b1000000-0000-4000-8000-000000000010','tenant_owner','["*"]','active');

insert into public.branches(id,tenant_id,code,name,status,pos_shift_variance_threshold_idr) values
 ('b1000000-0000-4000-8000-000000000101','b1000000-0000-4000-8000-000000000001','POS-CASH-GUARD-A','POS Cash Guard A','active',5000),
 ('b1000000-0000-4000-8000-000000000102','b1000000-0000-4000-8000-000000000001','POS-CASH-GUARD-B','POS Cash Guard B','active',5000),
 ('b1000000-0000-4000-8000-000000000201','b1000000-0000-4000-8000-000000000002','POS-CASH-GUARD-C','POS Cash Guard C','active',5000);

insert into public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status) values
 ('b1000000-0000-4000-8000-000000000301','b1000000-0000-4000-8000-000000000101','b1000000-0000-4000-8000-000000000010',1000,1000,'open'),
 ('b1000000-0000-4000-8000-000000000302','b1000000-0000-4000-8000-000000000101','b1000000-0000-4000-8000-000000000011',1000,1000,'open'),
 ('b1000000-0000-4000-8000-000000000303','b1000000-0000-4000-8000-000000000101','b1000000-0000-4000-8000-000000000012',1000,1000,'open');
insert into public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status) values
 ('b1000000-0000-4000-8000-000000000304','b1000000-0000-4000-8000-000000000102','b1000000-0000-4000-8000-000000000010',1000,1000,'open');

select set_config('request.jwt.claims','{"role":"service_role"}',true);

create temporary table pos_cash_guard_test_ids(case_key text primary key,snapshot_id uuid);

-- Identical replay must return the exact same immutable row, not insert another.
insert into pos_cash_guard_test_ids(case_key,snapshot_id)
select 'duplicate', (public.pos_reconcile_cash_drawer_atomic(
 'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
 'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'same replay payload'
 )->>'reconciliationId')::uuid;
select is(
 (public.pos_reconcile_cash_drawer_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'same replay payload'
 )->>'reconciliationId')::uuid,
 (select snapshot_id from pos_cash_guard_test_ids where case_key='duplicate'),
 'identical duplicate replay returns the original snapshot ID'
);
select is(
 (select count(*)::integer from public.pos_cash_reconciliation_snapshots where shift_id='b1000000-0000-4000-8000-000000000301'),
 1,
 'identical duplicate replay persists exactly one snapshot'
);
select throws_ok(
 $$select public.pos_reconcile_cash_drawer_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1001,'changed replay payload'
 )$$,
 'P0001','pos_cash_reconciliation_idempotency_conflict',
 'changed duplicate payload is rejected'
);

-- Closing a valid open shift without any reconciliation snapshot must fail.
select throws_ok(
 $$select public.pos_close_shift_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000302',1000,'missing snapshot close'
 )$$,
 'P0001','pos_cash_reconciliation_required',
 'close is blocked when the reconciliation snapshot is missing'
);

-- A legitimate cash movement after reconciliation changes the ledger and makes the snapshot stale.
select public.pos_reconcile_cash_drawer_atomic(
 'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
 'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000303',1000,'stale snapshot baseline'
);
select public.pos_record_cash_movement_atomic(
 'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
 'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000303',
 'pos-cash-stale-001','cash_in',100,'movement after reconciliation'
);
select throws_ok(
 $$select public.pos_close_shift_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000101',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000303',1000,'stale snapshot close'
 )$$,
 'P0001','pos_cash_reconciliation_stale',
 'close is blocked when the cash ledger changed after reconciliation'
);

-- The caller cannot redirect a shift through another branch or tenant.
select throws_ok(
 $$select public.pos_reconcile_cash_drawer_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000102',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'wrong branch'
 )$$,
 'P0001','open_shift_required','reconciliation rejects a shift/branch mismatch'
);
select throws_ok(
 $$select public.pos_reconcile_cash_drawer_atomic(
  'b1000000-0000-4000-8000-000000000002','b1000000-0000-4000-8000-000000000201',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'wrong tenant'
 )$$,
 'P0001','open_shift_required','reconciliation rejects a shift/tenant mismatch'
);
select throws_ok(
 $$select public.pos_close_shift_atomic(
  'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000102',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'wrong branch close'
 )$$,
 'P0001','pos_shift_not_open','close rejects a shift/branch mismatch'
);
select throws_ok(
 $$select public.pos_close_shift_atomic(
  'b1000000-0000-4000-8000-000000000002','b1000000-0000-4000-8000-000000000201',
  'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000301',1000,'wrong tenant close'
 )$$,
 'P0001','pos_shift_not_open','close rejects a shift/tenant mismatch'
);

-- Immutable trigger must reject both mutation paths.
select throws_ok(
 $$update public.pos_cash_reconciliation_snapshots set reason='tampered' where shift_id='b1000000-0000-4000-8000-000000000301'$$,
 '55000','pos_cash_reconciliation_snapshot_immutable','snapshot UPDATE is rejected'
);
select throws_ok(
 $$delete from public.pos_cash_reconciliation_snapshots where shift_id='b1000000-0000-4000-8000-000000000301'$$,
 '55000','pos_cash_reconciliation_snapshot_immutable','snapshot DELETE is rejected'
);

-- Positive path: a current matching reconciliation permits an atomic close and writes its close snapshot.
select public.pos_reconcile_cash_drawer_atomic(
 'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000102',
 'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000304',1000,'valid close baseline'
);
create temporary table pos_cash_guard_close_result as
select public.pos_close_shift_atomic(
 'b1000000-0000-4000-8000-000000000001','b1000000-0000-4000-8000-000000000102',
 'b1000000-0000-4000-8000-000000000010','b1000000-0000-4000-8000-000000000304',1000,'valid reconciled close'
) as result;
select is(
 (select result->'shift'->>'status' from pos_cash_guard_close_result),
 'closed',
 'a current matching cash reconciliation permits shift close'
);
select is(
 (select status from public.pos_shifts where id='b1000000-0000-4000-8000-000000000304'),
 'closed',
 'successful close persists the closed shift state'
);
select is(
 (select count(*)::integer from public.pos_shift_close_snapshots where shift_id='b1000000-0000-4000-8000-000000000304'),
 1,
 'successful close writes exactly one immutable close snapshot'
);
select is(
 (select counted_cash_idr from public.pos_shift_close_snapshots where shift_id='b1000000-0000-4000-8000-000000000304'),
 1000::bigint,
 'successful close snapshot records the operator counted cash amount'
);

select * from finish();
rollback;
