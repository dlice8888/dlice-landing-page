begin;
select plan(21);
select ok(to_regclass('public.crm_customer_segments') is not null,'CRM segmentation definition table exists');
select ok(to_regclass('public.crm_customer_segment_snapshots') is not null,'CRM segmentation snapshots table exists');
select ok(to_regclass('public.crm_customer_segment_memberships') is not null,'CRM segmentation memberships table exists');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.crm_customer_segments'::regclass),'segment definitions enforce RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.crm_customer_segment_snapshots'::regclass),'segment snapshots enforce RLS');
select ok((select relrowsecurity and relforcerowsecurity from pg_class where oid='public.crm_customer_segment_memberships'::regclass),'segment memberships enforce RLS');
select ok(exists(select 1 from pg_constraint where conrelid='public.crm_customer_segments'::regclass and conname='crm_customer_segments_branch_tenant_fk'),'segment branch scope is tenant-composite');
select ok(exists(select 1 from pg_constraint where conrelid='public.crm_customer_segment_snapshots'::regclass and contype='u' and pg_get_constraintdef(oid) ilike '%tenant_id, idempotency_key%'),'snapshot refresh idempotency is tenant-scoped');
select ok(exists(select 1 from pg_constraint where conrelid='public.crm_customer_segment_memberships'::regclass and contype='f' and pg_get_constraintdef(oid) ilike 'FOREIGN KEY (tenant_id, customer_id)%'),'membership customer FK enforces tenant scope');
select ok(to_regprocedure('public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text)') is not null,'atomic CRM segmentation RPC exists');
select ok((select prosecdef from pg_proc where oid=to_regprocedure('public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text)')),'CRM segmentation RPC is security definer');
select ok(has_function_privilege('service_role',to_regprocedure('public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text)'),'EXECUTE'),'service_role can execute CRM segmentation RPC');
select ok(not has_function_privilege('authenticated',to_regprocedure('public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text)'),'EXECUTE'),'authenticated cannot execute CRM segmentation RPC directly');
select ok(not has_function_privilege('anon',to_regprocedure('public.crm_refresh_customer_segment_atomic(uuid,uuid,uuid,text)'),'EXECUTE'),'anon cannot execute CRM segmentation RPC');

-- Exercise the actual RPC on the disposable database with isolated fixtures.
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
 ('d1000000-0000-4000-8000-000000000001','authenticated','authenticated','crm-segment-actor@example.test','', '{"provider":"email","providers":["email"]}'::jsonb,'{}'::jsonb,now(),now()),
 ('d1000000-0000-4000-8000-000000000002','authenticated','authenticated','crm-segment-outsider@example.test','', '{"provider":"email","providers":["email"]}'::jsonb,'{}'::jsonb,now(),now());
insert into public.tenants(id,slug,legal_name,status,plan_code)
values
 ('d2000000-0000-4000-8000-000000000001','crm-seg-tenant-a','CRM Segmentation Tenant A','active','starter'),
 ('d2000000-0000-4000-8000-000000000002','crm-seg-tenant-b','CRM Segmentation Tenant B','active','starter');
insert into public.branches(id,tenant_id,code,name,status)
values
 ('d3000000-0000-4000-8000-000000000001','d2000000-0000-4000-8000-000000000001','CRM-SEGA','CRM Segment Branch A','active'),
 ('d3000000-0000-4000-8000-000000000002','d2000000-0000-4000-8000-000000000002','CRM-SEGB','CRM Segment Branch B','active');
insert into public.tenant_memberships(tenant_id,user_id,role,status)
values ('d2000000-0000-4000-8000-000000000001','d1000000-0000-4000-8000-000000000001','tenant_admin','active');
insert into public.crm_customers(id,tenant_id,branch_id,display_name,phone_e164,status,marketing_status)
values
 ('d4000000-0000-4000-8000-000000000001','d2000000-0000-4000-8000-000000000001','d3000000-0000-4000-8000-000000000001','Segment Customer A','+6281234567890','active','unknown'),
 ('d4000000-0000-4000-8000-000000000002','d2000000-0000-4000-8000-000000000002','d3000000-0000-4000-8000-000000000002','Segment Customer B','+6281234567891','active','unknown');
insert into public.crm_customer_segments(id,tenant_id,branch_id,name,rules,match_mode,status,created_by,updated_by)
values
 ('d5000000-0000-4000-8000-000000000001','d2000000-0000-4000-8000-000000000001','d3000000-0000-4000-8000-000000000001',
  'Active customer segment','[{"field":"customer_status","op":"eq","value":"active"}]'::jsonb,'all','active',
  'd1000000-0000-4000-8000-000000000001','d1000000-0000-4000-8000-000000000001'),
 ('d5000000-0000-4000-8000-000000000002','d2000000-0000-4000-8000-000000000001','d3000000-0000-4000-8000-000000000001',
  'Second active segment','[{"field":"customer_status","op":"eq","value":"active"}]'::jsonb,'all','active',
  'd1000000-0000-4000-8000-000000000001','d1000000-0000-4000-8000-000000000001');

select is((public.crm_refresh_customer_segment_atomic(
 'd2000000-0000-4000-8000-000000000001','d5000000-0000-4000-8000-000000000001',
 'd1000000-0000-4000-8000-000000000001','crm-segment-refresh-qa-0001')->>'status'),
 'refreshed','atomic refresh creates a persisted snapshot');
select is((public.crm_refresh_customer_segment_atomic(
 'd2000000-0000-4000-8000-000000000001','d5000000-0000-4000-8000-000000000001',
 'd1000000-0000-4000-8000-000000000001','crm-segment-refresh-qa-0002')->>'evaluated_customer_count'),
 '1','segment evaluation is tenant- and branch-scoped');
select is((public.crm_refresh_customer_segment_atomic(
 'd2000000-0000-4000-8000-000000000001','d5000000-0000-4000-8000-000000000001',
 'd1000000-0000-4000-8000-000000000001','crm-segment-refresh-qa-0003')->>'matched_count'),
 '1','active customer matches the persisted rule');
select is((public.crm_refresh_customer_segment_atomic(
 'd2000000-0000-4000-8000-000000000001','d5000000-0000-4000-8000-000000000001',
 'd1000000-0000-4000-8000-000000000001','crm-segment-refresh-qa-0001')->>'status'),
 'duplicate','same idempotency key returns duplicate without another snapshot');
select is((select count(*)::text from public.crm_customer_segment_snapshots
 where tenant_id='d2000000-0000-4000-8000-000000000001'
  and idempotency_key='crm-segment-refresh-qa-0001'),
 '1','idempotent replay stores exactly one snapshot');
select throws_ok('select public.crm_refresh_customer_segment_atomic(''d2000000-0000-4000-8000-000000000001'',''d5000000-0000-4000-8000-000000000001'',''d1000000-0000-4000-8000-000000000002'',''crm-segment-unauth-0001'')',
 '42501','CRM_SEGMENT_ACTOR_NOT_AUTHORIZED','non-member actor cannot refresh tenant segment');
select throws_ok('select public.crm_refresh_customer_segment_atomic(''d2000000-0000-4000-8000-000000000001'',''d5000000-0000-4000-8000-000000000002'',''d1000000-0000-4000-8000-000000000001'',''crm-segment-refresh-qa-0001'')',
 '23505','CRM_SEGMENT_IDEMPOTENCY_COLLISION','idempotency key cannot be reused across segments');

select * from finish();
rollback;
