begin;
create extension if not exists pgtap with schema extensions;
select plan(63);

select ok(to_regclass('public.procurement_purchase_order_approval_policies') is not null,
  'PO approval policies table exists');
select ok(to_regclass('public.procurement_purchase_order_transitions') is not null,
  'PO transition audit table exists');
select ok((select relrowsecurity from pg_class where oid=to_regclass('public.procurement_purchase_order_approval_policies')),
  'PO approval policies enable RLS');
select ok((select relrowsecurity from pg_class where oid=to_regclass('public.procurement_purchase_order_transitions')),
  'PO transition audit enables RLS');
select ok(exists (
  select 1 from pg_constraint
  where conrelid=to_regclass('public.procurement_purchase_order_approval_policies')
    and conname='procurement_po_policy_create_idempotency_unique'
), 'policy creation keys are unique within each tenant');
select ok(not has_table_privilege('anon','public.procurement_purchase_order_approval_policies','SELECT'),
  'anon cannot read PO approval policies');
select ok(not has_table_privilege('authenticated','public.procurement_purchase_order_approval_policies','SELECT'),
  'authenticated cannot read PO approval policies');
select ok(not has_table_privilege('anon','public.procurement_purchase_order_transitions','SELECT'),
  'anon cannot read PO transition history');
select ok(not has_table_privilege('authenticated','public.procurement_purchase_order_transitions','SELECT'),
  'authenticated cannot read PO transition history');
select ok(has_table_privilege('service_role','public.procurement_purchase_order_approval_policies','SELECT'),
  'service_role can read PO approval policies');
select ok(has_table_privilege('service_role','public.procurement_purchase_order_approval_policies','INSERT'),
  'service_role can manage PO approval policies');
select ok(has_table_privilege('service_role','public.procurement_purchase_order_transitions','SELECT'),
  'service_role can read PO transition history');
select ok(not has_function_privilege('anon',
  'public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text)','EXECUTE'),
  'anon cannot execute PO transition RPC');
select ok(not has_function_privilege('authenticated',
  'public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text)','EXECUTE'),
  'authenticated cannot execute PO transition RPC');
select ok(has_function_privilege('service_role',
  'public.procurement_transition_purchase_order_atomic(uuid,uuid,uuid,uuid,text,text,text,integer,text)','EXECUTE'),
  'service_role can execute PO transition RPC');
select ok(not has_function_privilege('anon',
  'public.procurement_create_purchase_order_approval_policy(uuid,uuid,text,bigint,bigint,integer,text,integer,uuid,text)','EXECUTE'),
  'anon cannot create PO approval policies');
select ok(not has_function_privilege('authenticated',
  'public.procurement_create_purchase_order_approval_policy(uuid,uuid,text,bigint,bigint,integer,text,integer,uuid,text)','EXECUTE'),
  'authenticated cannot create PO approval policies');
select ok(has_function_privilege('service_role',
  'public.procurement_create_purchase_order_approval_policy(uuid,uuid,text,bigint,bigint,integer,text,integer,uuid,text)','EXECUTE'),
  'service_role can invoke the policy creation RPC');
select ok(not has_function_privilege('anon',
  'public.procurement_approve_purchase_order_approval_policy(uuid,uuid)','EXECUTE'),
  'anon cannot approve PO policies');
select ok(not has_function_privilege('authenticated',
  'public.procurement_approve_purchase_order_approval_policy(uuid,uuid)','EXECUTE'),
  'authenticated cannot approve PO policies');
select ok(has_function_privilege('service_role',
  'public.procurement_approve_purchase_order_approval_policy(uuid,uuid)','EXECUTE'),
  'service_role can invoke the policy approval RPC');
select is((select count(*)::integer from public.procurement_purchase_order_approval_policies),0,
  'migration does not silently create an approval policy');

insert into public.tenants(id,slug,legal_name,status,plan_code)
values
 ('d7000000-0000-4000-8000-000000000001','po-approval-test','PO Approval Test','active','starter'),
 ('d7000000-0000-4000-8000-000000000002','po-approval-other','PO Approval Other','active','starter');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,email_confirmed_at,created_at,updated_at)
values
 ('d7000000-0000-4000-8000-000000000010','authenticated','authenticated','po-requester@invalid.example','{}','{}',now(),now(),now()),
 ('d7000000-0000-4000-8000-000000000011','authenticated','authenticated','po-finance-one@invalid.example','{}','{}',now(),now(),now()),
 ('d7000000-0000-4000-8000-000000000012','authenticated','authenticated','po-finance-two@invalid.example','{}','{}',now(),now(),now()),
 ('d7000000-0000-4000-8000-000000000013','authenticated','authenticated','po-owner@invalid.example','{"platform_owner":true}','{}',now(),now(),now()),
 ('d7000000-0000-4000-8000-000000000014','authenticated','authenticated','po-owner-two@invalid.example','{}','{}',now(),now(),now()),
 ('d7000000-0000-4000-8000-000000000015','authenticated','authenticated','po-other-owner@invalid.example','{}','{}',now(),now(),now());

select ok((select raw_app_meta_data @> '{"platform_owner":true}'::jsonb
  from auth.users where id='d7000000-0000-4000-8000-000000000013'),
  'Platform Owner requisition fixture carries server-controlled Auth metadata');
insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values
 ('d7000000-0000-4000-8000-000000000010','sales_admin','PO Requester',true,'["procurement"]'),
 ('d7000000-0000-4000-8000-000000000011','sales_admin','PO Finance One',true,'["finance"]'),
 ('d7000000-0000-4000-8000-000000000012','sales_admin','PO Finance Two',true,'["finance"]'),
 ('d7000000-0000-4000-8000-000000000013','owner','PO Policy Owner',true,'["*"]'),
 ('d7000000-0000-4000-8000-000000000014','owner','PO Policy Approver',true,'["*"]'),
 ('d7000000-0000-4000-8000-000000000015','owner','Other Tenant Policy Owner',true,'["*"]');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values
 ('d7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000010','branch_manager','["procurement"]','active'),
 ('d7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000011','finance','["finance"]','active'),
 ('d7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000012','finance','["finance"]','active'),
 ('d7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000013','tenant_owner','["*"]','active'),
 ('d7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000014','tenant_owner','["*"]','active'),
 ('d7000000-0000-4000-8000-000000000002','d7000000-0000-4000-8000-000000000015','tenant_owner','["*"]','active');
insert into public.branches(id,tenant_id,code,name,status)
values
 ('d7000000-0000-4000-8000-000000000101','d7000000-0000-4000-8000-000000000001','PO-QA-A','PO Approval QA','active'),
 ('d7000000-0000-4000-8000-000000000102','d7000000-0000-4000-8000-000000000002','PO-QA-B','PO Approval Other','active');
insert into public.branch_assignments(branch_id,user_id,job_position_id,employment_status,starts_on,assigned_by)
select 'd7000000-0000-4000-8000-000000000101',u.user_id,j.id,'active',current_date,
  'd7000000-0000-4000-8000-000000000013'
from (values
 ('d7000000-0000-4000-8000-000000000010'::uuid,'procurement_officer'),
 ('d7000000-0000-4000-8000-000000000011'::uuid,'finance_controller'),
 ('d7000000-0000-4000-8000-000000000012'::uuid,'finance_controller')
) u(user_id,position_code)
join public.job_positions j on j.code=u.position_code;
insert into public.inventory_items(id,sku,name,unit,category,is_active)
values ('d7000000-0000-4000-8000-000000000201','PO-TEST-ITEM','PO Test Ingredient','kg','food',true);
insert into public.tenant_inventory_catalog(
 tenant_id,inventory_item_id,is_active,mapping_source,mapping_evidence_reference,mapped_by
) values (
 'd7000000-0000-4000-8000-000000000001',
 'd7000000-0000-4000-8000-000000000201',
 true,'owner_approved_explicit','procurement_purchase_order_approval_test',
 'd7000000-0000-4000-8000-000000000013'
);
create temporary table po_requisition_created as
select public.erp_create_purchase_requisition(
 'd7000000-0000-4000-8000-000000000101',
 jsonb_build_array(jsonb_build_object(
  'inventory_item_id','d7000000-0000-4000-8000-000000000201',
  'quantity',2,'estimated_unit_cost_idr',150)),
 'd7000000-0000-4000-8000-000000000010',
 'PO conversion forward-fix test',current_date,'pgTAP generated line test') as result;
select is((select result->'requisition'->>'status' from po_requisition_created),'draft',
  'requisition starts in draft before PO conversion');
create temporary table po_requisition_submitted as
select public.erp_transition_purchase_requisition(
 (select (result->'requisition'->>'id')::uuid from po_requisition_created),
 'submitted','d7000000-0000-4000-8000-000000000010',null) as result;
create temporary table po_requisition_approved as
select public.erp_transition_purchase_requisition(
 (select (result->'requisition'->>'id')::uuid from po_requisition_created),
 'approved','d7000000-0000-4000-8000-000000000013',null) as result;
create temporary table po_requisition_converted as
select public.erp_transition_purchase_requisition(
 (select (result->'requisition'->>'id')::uuid from po_requisition_created),
 'converted','d7000000-0000-4000-8000-000000000013',null) as result;
select is((select result->'requisition'->>'status' from po_requisition_converted),'converted',
  'approved requisition converts to a draft PO');
select is((select line_total_idr from public.purchase_order_items
 where purchase_order_id=(select (result->'purchase_order'->>'id')::uuid from po_requisition_converted)),
 300::bigint,'requisition conversion derives the generated PO line total');
select is((select category_snapshot from public.purchase_order_items
 where purchase_order_id=(select (result->'purchase_order'->>'id')::uuid from po_requisition_converted)),
 'food','requisition conversion snapshots the inventory category');
insert into public.purchase_orders(id,po_number,branch_id,status,subtotal_idr,requested_by)
values
 ('d7000000-0000-4000-8000-000000000301','PO-QA-0001','d7000000-0000-4000-8000-000000000101','draft',1000000,'d7000000-0000-4000-8000-000000000010'),
 ('d7000000-0000-4000-8000-000000000302','PO-QA-0002','d7000000-0000-4000-8000-000000000101','draft',0,'d7000000-0000-4000-8000-000000000010');
insert into public.purchase_order_items(purchase_order_id,inventory_item_id,item_name_snapshot,quantity,unit_cost_idr,category_snapshot)
values
 ('d7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000201','PO Test Ingredient',1,1000000,'food');
select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
  'submit',null,'',1,'po-submit-no-policy')$$,
 '23514','PROCUREMENT_PO_APPROVAL_POLICY_MISSING','submission fails closed without an approved policy'
);
select throws_ok(
 $$select public.procurement_create_purchase_order_approval_policy(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'food',0,2000000,1,'finance',2,'d7000000-0000-4000-8000-000000000010')$$,
 '42501','PROCUREMENT_PO_TENANT_OWNER_REQUIRED','only an active tenant owner can create a PO policy'
);
create temporary table po_policy_create_result as
select public.procurement_create_purchase_order_approval_policy(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'food',0,2000000,1,'finance',2,'d7000000-0000-4000-8000-000000000013',
 'policy-create-idempotency-0001') as result;
select is((select result->>'status' from po_policy_create_result),'draft',
  'tenant owner creates policy in draft state');
create temporary table po_policy_create_replay as
select public.procurement_create_purchase_order_approval_policy(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'food',0,2000000,1,'finance',2,'d7000000-0000-4000-8000-000000000013',
 'policy-create-idempotency-0001') as result;
select is((select result->>'policy_id' from po_policy_create_replay),
  (select result->>'policy_id' from po_policy_create_result),
  'policy creation retry returns the original policy');
select is((select result->>'created' from po_policy_create_replay),'false',
  'policy creation retry reports that no new policy was created');
select is((select count(*)::integer from public.procurement_purchase_order_approval_policies
  where create_idempotency_key='policy-create-idempotency-0001'),1,
  'policy creation retry does not duplicate policy rows');
select throws_ok(
 $$select public.procurement_create_purchase_order_approval_policy(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'food',100,2000000,1,'finance',2,'d7000000-0000-4000-8000-000000000013',
  'policy-create-idempotency-0001')$$,
 '23505','PROCUREMENT_PO_POLICY_IDEMPOTENCY_KEY_REUSED','policy creation rejects key reuse with changed input'
);
select throws_ok(
 $$select public.procurement_create_purchase_order_approval_policy(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'food',0,2000000,1,'finance',2,'d7000000-0000-4000-8000-000000000013','short')$$,
 '22023','PROCUREMENT_PO_POLICY_IDEMPOTENCY_INVALID','policy creation rejects short idempotency keys'
);
select throws_ok(
 $$select public.procurement_approve_purchase_order_approval_policy(
  (select (result->>'policy_id')::uuid from po_policy_create_result),
  'd7000000-0000-4000-8000-000000000013')$$,
 '42501','PROCUREMENT_PO_POLICY_APPROVER_INDEPENDENT_REQUIRED','policy creator cannot approve their own policy'
);
create temporary table po_policy_approve_result as
select public.procurement_approve_purchase_order_approval_policy(
 (select (result->>'policy_id')::uuid from po_policy_create_result),
 'd7000000-0000-4000-8000-000000000014') as result;
select is((select result->>'status' from po_policy_approve_result),'approved',
  'a distinct tenant owner approves the PO policy');
select throws_ok(
 $$select public.procurement_create_purchase_order_approval_policy(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000102',
  'food',0,2000000,1,'finance',1,'d7000000-0000-4000-8000-000000000013')$$,
 '42501','PROCUREMENT_PO_TENANT_SCOPE_DENIED','policy creation cannot cross tenant and branch scope'
);
create temporary table po_other_tenant_policy as
select public.procurement_create_purchase_order_approval_policy(
 'd7000000-0000-4000-8000-000000000002','d7000000-0000-4000-8000-000000000102',
 'food',0,2000000,1,'finance',1,'d7000000-0000-4000-8000-000000000015') as result;
select throws_ok(
 $$select public.procurement_approve_purchase_order_approval_policy(
  (select (result->>'policy_id')::uuid from po_other_tenant_policy),
  'd7000000-0000-4000-8000-000000000013')$$,
 '42501','PROCUREMENT_PO_TENANT_OWNER_REQUIRED','owner from another tenant cannot approve a PO policy'
);
select is((select count(*)::integer from public.admin_audit_logs
 where entity_type='purchase_order_approval_policy'
   and entity_id=(select result->>'policy_id' from po_policy_create_result)),2,
  'policy creation and independent approval are audited');

create temporary table po_submit_result as
select public.procurement_transition_purchase_order_atomic(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
 'submit',null,'',1,'po-submit-test-001') as result;
select is((select result->>'status' from po_submit_result),'submitted','PO submits after policy validation');
select is((select status from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 'submitted','submission updates the PO');
select is((select version from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 2,'submission increments the PO version');
select is(
 (public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
  'submit',null,'',1,'po-submit-test-001')->>'transition_id'),
 (select result->>'transition_id' from po_submit_result),
 'same idempotency key returns the original transition'
);
select ok(exists(select 1 from public.procurement_approval_events
 where entity_type='purchase_order' and entity_id='d7000000-0000-4000-8000-000000000301'
   and event_type='submitted'),'submission writes a procurement approval event');

select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
  'approve','approve','Requester cannot approve',2,'po-requester-approve')$$,
 '42501','PROCUREMENT_PO_SELF_APPROVAL_DENIED','requester cannot approve their PO'
);

create temporary table po_first_approval as
select public.procurement_transition_purchase_order_atomic(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000011',
 'approve','approve','First independent approval',2,'po-approve-test-001') as result;
select is((select result->>'status' from po_first_approval),'submitted',
 'first approval leaves the PO submitted when a second approval is required');
select is((select (result->>'approval_count')::integer from po_first_approval),1,
 'first approval is recorded in the approval count');
select is((select version from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 3,'partial approval increments the PO version');
select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000011',
  'approve','approve','Repeated approval attempt',3,'po-approve-repeat-001')$$,
 '23514','PROCUREMENT_PO_APPROVER_ALREADY_RECORDED','one person cannot satisfy two approval slots'
);

create temporary table po_second_approval as
select public.procurement_transition_purchase_order_atomic(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000012',
 'approve','approve','Second independent approval',3,'po-approve-test-002') as result;
select is((select result->>'status' from po_second_approval),'approved',
 'distinct Finance approvers complete the policy threshold');
select is((select (result->>'approval_count')::integer from po_second_approval),2,
 'final approval records both distinct approvers');
select is((select (result->>'required_approvals')::integer from po_second_approval),2,
 'approval response includes the policy threshold');
select is(length((select result->>'policy_snapshot_version' from po_second_approval)),32,
 'approval response identifies the policy snapshot');
select is((select approved_by from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 'd7000000-0000-4000-8000-000000000012'::uuid,'final approver is recorded on the PO');
select is((select version from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 4,'final approval increments the PO version');

create temporary table po_issue_result as
select public.procurement_transition_purchase_order_atomic(
 'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
 'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
 'issue',null,'',4,'po-issue-test-001') as result;
select is((select result->>'status' from po_issue_result),'ordered','approved PO can be issued');
select ok((select result->>'issued_at' from po_issue_result) is not null,'issue response includes issue timestamp');
select is((select status from public.purchase_orders where id='d7000000-0000-4000-8000-000000000301'),
 'ordered','issue transition persists ordered status');
select is((select count(*)::integer from public.procurement_purchase_order_transitions
 where purchase_order_id='d7000000-0000-4000-8000-000000000301'),4,
 'each successful action has a single immutable transition record');
select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
  'issue',null,'',4,'po-stale-version-001')$$,
 '40001','PROCUREMENT_PO_VERSION_STALE','stale PO versions are rejected');
select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000099','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000301','d7000000-0000-4000-8000-000000000010',
  'issue',null,'',5,'po-wrong-tenant-001')$$,
 '42501','PROCUREMENT_PO_TENANT_SCOPE_DENIED','tenant scope is checked against the branch');
select throws_ok(
 $$select public.procurement_transition_purchase_order_atomic(
  'd7000000-0000-4000-8000-000000000001','d7000000-0000-4000-8000-000000000101',
  'd7000000-0000-4000-8000-000000000302','d7000000-0000-4000-8000-000000000011',
  'submit',null,'',1,'po-finance-submit-001')$$,
 '42501','PROCUREMENT_PO_PERMISSION_REQUIRED','Finance cannot submit procurement orders');

select * from finish();
rollback;
