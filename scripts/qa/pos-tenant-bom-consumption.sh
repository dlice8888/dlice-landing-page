#!/usr/bin/env bash
set -euo pipefail
: "${LOCAL_DB_URL:?LOCAL_DB_URL must point to the disposable local Supabase database}"

tenant_id="b4000000-0000-4000-8000-000000000001"
actor_id="b4000000-0000-4000-8000-000000000010"
branch_id="b4000000-0000-4000-8000-000000000101"
shift_id="b4000000-0000-4000-8000-000000000301"
product_id="b4000000-0000-4000-8000-000000000401"
recipe_id="b4000000-0000-4000-8000-000000000501"
flour_id="b4000000-0000-4000-8000-000000000201"
sugar_id="b4000000-0000-4000-8000-000000000202"
sale_id="b4000000-0000-4000-8000-000000000601"
sale_item_id="b4000000-0000-4000-8000-000000000602"
cash_product_id="b4000000-0000-4000-8000-000000000402"

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);

insert into public.tenants(id,slug,legal_name,status,plan_code,settings)
values ('$tenant_id','pos-tenant-bom-test','POS Tenant BOM Test','active','starter','{}');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values ('$actor_id','authenticated','authenticated','pos-tenant-bom-test@invalid.example','{"platform_owner":true}','{}',now(),now());
insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values ('$actor_id','owner','POS tenant BOM actor',true,'["*"]');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values ('$tenant_id','$actor_id','tenant_owner','["*"]','active');
insert into public.branches(id,tenant_id,code,name,status)
values ('$branch_id','$tenant_id','POS-TENANT-BOM','POS Tenant BOM','active');
insert into public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status)
values ('$shift_id','$branch_id','$actor_id',1000,1000,'open');

insert into public.products(id,slug,name,unit_price_idr,is_active,stock_tracking_enabled)
values ('$product_id','pos-tenant-bom-test-product','POS Tenant BOM Test Product',100,true,true);
insert into public.products(id,slug,name,unit_price_idr,is_active,stock_tracking_enabled)
values ('$cash_product_id','pos-tenant-bom-cash-test-product','POS Tenant BOM Cash Test Product',100,true,false);
insert into public.inventory_items(id,sku,name,unit,category,is_active)
values
 ('$flour_id','POS-BOM-FLOUR','POS BOM Flour','g','ingredients',true),
 ('$sugar_id','POS-BOM-SUGAR','POS BOM Sugar','g','ingredients',true);
insert into public.recipes(id,product_id,version,yield_quantity,yield_unit,status,effective_from,created_by,approved_by,approved_at)
values ('$recipe_id','$product_id',1,10,'pcs','active',current_date,'$actor_id','$actor_id',now());

insert into public.tenant_product_catalog(
 tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
 mapping_evidence_reference,mapped_by,approved_by,approved_at,published_by,published_at
) values (
 '$tenant_id','$product_id',1,true,'approved','existing_branch_product_capacity',
 'pos-tenant-bom-test-catalog','$actor_id','$actor_id',now(),'$actor_id',now()
);
insert into public.branch_product_availability(
 tenant_id,branch_id,product_id,is_available,starts_at,ends_at,reason,updated_by
) values (
 '$tenant_id','$branch_id','$product_id',true,now()-interval '1 day',null,'disposable tenant BOM test','$actor_id'
);
insert into public.tenant_recipe_scopes(tenant_id,recipe_id,product_id,is_active,approved_by,approved_at)
values ('$tenant_id','$recipe_id','$product_id',true,'$actor_id',now());
insert into public.tenant_inventory_catalog(
 tenant_id,inventory_item_id,is_active,mapping_source,mapping_evidence_reference,mapped_by
) values
 ('$tenant_id','$flour_id',true,'existing_branch_inventory','pos-tenant-bom-test-flour','$actor_id'),
 ('$tenant_id','$sugar_id',true,'existing_branch_inventory','pos-tenant-bom-test-sugar','$actor_id');

insert into public.recipe_bom_versions(
 tenant_id,recipe_id,version,status,effective_from,payload_sha256,created_by,approved_by,approved_at
) values (
 '$tenant_id','$recipe_id',1,'active',current_date,repeat('a',64),'$actor_id','$actor_id',now()
);
insert into public.recipe_bom_lines(tenant_id,recipe_id,version,inventory_item_id,quantity,unit,position)
values
 ('$tenant_id','$recipe_id',1,'$flour_id',500,'g',0),
 ('$tenant_id','$recipe_id',1,'$sugar_id',100,'g',1);

insert into public.branch_inventory(branch_id,inventory_item_id,on_hand)
values ('$branch_id','$flour_id',1000),('$branch_id','$sugar_id',300);

insert into public.pos_sales(
 id,transaction_code,branch_id,shift_id,cashier_user_id,subtotal_idr,discount_idr,total_idr,
 payment_method,payment_status,business_date,created_at,paid_at
) values (
 '$sale_id','DLC-03/12/2026-00999','$branch_id','$shift_id','$actor_id',100,0,100,
 'cash','paid',current_date,now(),now()
);
insert into public.pos_sale_items(id,sale_id,product_id,product_name_snapshot,quantity,unit_price_idr,line_total_idr)
values ('$sale_item_id','$sale_id','$product_id','POS Tenant BOM Test Product',1,100,100);
commit;
SQL

cash_sale_id="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 <<SQL | tail -n1
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.pos_create_order_with_fulfillment_atomic(
 '$tenant_id','$branch_id','$actor_id','$shift_id','pos-tenant-bom-cash-test',
 jsonb_build_array(jsonb_build_object('slug','pos-tenant-bom-cash-test-product','quantity',1)),
 'cash',0,null,'Disposable cash preallocation test',null,
 jsonb_build_object('order_type','takeaway')
)->>'sale_id';
commit;
SQL
)"
cash_tender_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.pos_sale_tenders where sale_id='$cash_sale_id' and payment_method='cash' and amount_idr=100;")"
cash_receipt_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.pos_sale_receipts where sale_id='$cash_sale_id';")"
cash_journal_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.finance_journal_entries where source_type='pos_sale_payment' and source_id='$cash_sale_id';")"
cash_audit_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.admin_audit_logs where action='pos_tender_recorded' and metadata->>'sale_id'='$cash_sale_id';")"
cash_tender_idempotency_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.pos_tender_idempotency_requests where sale_id='$cash_sale_id';")"
cash_expected_drawer="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select expected_cash_idr from public.pos_shifts where id='$shift_id';")"
if [[ "$cash_tender_count" != "1" || "$cash_receipt_count" != "1" || "$cash_journal_count" != "1" || "$cash_audit_count" != "1" || "$cash_tender_idempotency_count" != "1" || "$cash_expected_drawer" != "1100" ]]; then
  echo "FAIL: preallocated cash tender was not finalized exactly once: tender=$cash_tender_count receipt=$cash_receipt_count journal=$cash_journal_count audit=$cash_audit_count idempotency=$cash_tender_idempotency_count expected_drawer=$cash_expected_drawer"
  exit 1
fi
echo "PASS: preallocated cash tender finalized once with immutable receipt, Finance journal, audit/idempotency and exact drawer cash."

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.set_tenant_recipe_bom_enforcement_atomic(
 '$tenant_id','$actor_id',true,'Disposable tenant BOM readiness verified'
);
commit;
SQL

first_result="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.consume_pos_sale_recipe_bom_atomic('$branch_id','$sale_id','$actor_id');
commit;
SQL
)"
if ! grep -q '"replayed": false' <<<"$first_result"; then
  echo "FAIL: first BOM consumption did not create a new snapshot: $first_result"
  exit 1
fi

second_result="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.consume_pos_sale_recipe_bom_atomic('$branch_id','$sale_id','$actor_id');
commit;
SQL
)"
if ! grep -q '"replayed": true' <<<"$second_result"; then
  echo "FAIL: duplicate BOM consumption did not return the existing snapshot: $second_result"
  exit 1
fi

flour_on_hand="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select on_hand::int from public.branch_inventory where branch_id='$branch_id' and inventory_item_id='$flour_id';")"
sugar_on_hand="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select on_hand::int from public.branch_inventory where branch_id='$branch_id' and inventory_item_id='$sugar_id';")"
movement_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.stock_movements where reference_type='pos_sale' and reference_id='$sale_id';")"
snapshot_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.pos_sale_recipe_snapshots where sale_id='$sale_id';")"
snapshot_valid="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.pos_sale_recipe_snapshots where sale_id='$sale_id' and recipe_version=1 and bom_version=1 and payload_sha256=encode(extensions.digest(bom_snapshot::text,'sha256'),'hex') and jsonb_array_length(bom_snapshot->'ingredients')=2;")"
kds_ticket_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.kitchen_tickets where pos_sale_id='$sale_id';")"
kds_item_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.kitchen_ticket_items where pos_sale_item_id='$sale_item_id';")"
kds_scope_valid="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select count(*) from public.kitchen_ticket_items where pos_sale_item_id='$sale_item_id' and tenant_id='$tenant_id' and branch_id='$branch_id';")"

if [[ "$flour_on_hand" != "950" || "$sugar_on_hand" != "290" || "$movement_count" != "2" || "$snapshot_count" != "1" || "$snapshot_valid" != "1" || "$kds_ticket_count" != "1" || "$kds_item_count" != "1" || "$kds_scope_valid" != "1" ]]; then
  echo "FAIL: POS/KDS/BOM reconciliation mismatch: flour=$flour_on_hand sugar=$sugar_on_hand movements=$movement_count snapshots=$snapshot_count valid=$snapshot_valid kds_tickets=$kds_ticket_count kds_items=$kds_item_count kds_scope_valid=$kds_scope_valid"
  exit 1
fi

# The entire local Supabase stack is disposable and is stopped by the workflow.
echo "PASS: POS sale dispatched one tenant-scoped KDS ticket; tenant BOM consumed 50g flour and 10g sugar exactly once; duplicate replay returned the same immutable snapshot."
