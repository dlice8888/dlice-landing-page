#!/usr/bin/env bash
set -euo pipefail

: "${LOCAL_DB_URL:?LOCAL_DB_URL must point to the disposable local Supabase database}"

# All fixtures live only in the disposable database created by disposable-migration-replay.yml.
tenant_id="b5000000-0000-4000-8000-000000000001"
actor_id="b5000000-0000-4000-8000-000000000010"
branch_id="b5000000-0000-4000-8000-000000000101"
shift_id="b5000000-0000-4000-8000-000000000301"
product_id="b5000000-0000-4000-8000-000000000501"
baseline_sale_id="b5000000-0000-4000-8000-000000000601"
race_date="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c "select (statement_timestamp() at time zone 'Asia/Makassar')::date")"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
values ('$tenant_id','quota-race-disposable','Quota Race Disposable','active','qa','{}','standard');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values ('$actor_id','authenticated','authenticated','quota-race@invalid.example','{}','{"platform_owner":true}',now(),now());
insert into public.admin_profiles(user_id,role,display_name,is_active)
values ('$actor_id','owner','Quota race disposable actor',true);
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values ('$tenant_id','$actor_id','tenant_owner','["*"]','active');
insert into public.branches(
 id,tenant_id,code,name,status,timezone,accepts_online_orders,pickup_enabled,delivery_enabled,
 daily_order_capacity,business_day_cutoff
) values (
 '$branch_id','$tenant_id','QUOTA-RACE-01','Quota Race Disposable Branch','active',
 'Asia/Makassar',true,true,false,null,'23:59'
);
insert into public.products(id,slug,name,unit_price_idr,is_active)
values ('$product_id','quota-race-cookie','Quota Race Cookie',10000,true);
insert into public.tenant_product_catalog(
 tenant_id,product_id,catalog_version,is_active,mapping_status,mapping_source,
 mapping_evidence_reference,mapped_by,mapped_at,approved_by,approved_at,published_by,published_at
) values (
 '$tenant_id','$product_id',1,true,'approved','owner_approved_explicit',
 'disposable-quota-race-fixture','$actor_id',now(),'$actor_id',now(),'$actor_id',now()
);
insert into public.customer_price_policies(
 seller_tenant_id,customer_type,scope,branch_id,region_id,product_id,min_quantity,max_quantity,
 unit_price_idr,effective_from,effective_to,version,idempotency_key,payload_sha256,created_by
) values (
 '$tenant_id','standard','central',null,null,'$product_id',1,null,
 10000,now()-interval '1 day',null,1,'quota-race-price-policy','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','$actor_id'
);
insert into public.branch_product_daily_capacity_policy(branch_id,units_per_sku,service_timezone,effective_from)
values ('$branch_id',100,'Asia/Makassar',(statement_timestamp() at time zone 'Asia/Makassar')::date);
insert into public.product_capacity(product_id,service_date,capacity)
values ('$product_id','$race_date',100);
insert into public.branch_product_capacity(branch_id,product_id,service_date,capacity,reserved_quantity)
values ('$branch_id','$product_id','$race_date',100,0);
insert into public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status)
values ('$shift_id','$branch_id','$actor_id',0,0,'open');

-- Seed 99 committed POS units. The same production trigger under test validates this insert.
insert into public.pos_sales(
 id,transaction_code,branch_id,shift_id,cashier_user_id,subtotal_idr,discount_idr,total_idr,
 payment_method,payment_status,customer_reference,notes,created_at,business_date
) values (
 '$baseline_sale_id','POS-QUOTA-RACE-BASELINE','$branch_id','$shift_id','$actor_id',
 990000,0,990000,'bank_transfer','paid','quota-race-baseline','Disposable baseline',statement_timestamp(),'$race_date'
);
insert into public.pos_sale_items(
 sale_id,product_id,product_name_snapshot,quantity,unit_price_idr,line_total_idr
) values ('$baseline_sale_id','$product_id','Quota Race Cookie',99,10000,990000);
commit;
SQL

cat > "$tmp_dir/pos.sql" <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.erp_create_pos_sale(
 '$branch_id','$shift_id',
 jsonb_build_array(jsonb_build_object('slug','quota-race-cookie','quantity',1)),
 'bank_transfer',0,'quota-race-pos-contender','Disposable concurrent POS quota contender','$actor_id'
);
select pg_sleep(3);
commit;
SQL

cat > "$tmp_dir/online.sql" <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.create_order_with_reservations(
 jsonb_build_object(
   'branch_id','$branch_id',
   'customer_name','Quota Race Online',
   'customer_whatsapp','6280000000000',
   'requested_date','$race_date',
   'requested_time','12:00',
   'receiving_method','pickup',
   'idempotency_key_hash','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
   'idempotency_request_fingerprint','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
 ),
 jsonb_build_array(jsonb_build_object('product_id','$product_id','quantity',1)),
 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
);
select pg_sleep(3);
commit;
SQL

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q -f "$tmp_dir/pos.sql" >"$tmp_dir/pos.log" 2>&1 &
pos_pid=$!
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q -f "$tmp_dir/online.sql" >"$tmp_dir/online.log" 2>&1 &
online_pid=$!

blocked=0
for attempt in $(seq 1 60); do
  waiting="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
    "select count(*) from pg_stat_activity where wait_event_type='Lock' and (query ilike '%erp_create_pos_sale%' or query ilike '%create_order_with_reservations%');")"
  if [[ "$waiting" -gt 0 ]]; then blocked=1; break; fi
  if ! kill -0 "$pos_pid" 2>/dev/null || ! kill -0 "$online_pid" 2>/dev/null; then break; fi
  sleep 0.1
done

set +e
wait "$pos_pid"; pos_status=$?
wait "$online_pid"; online_status=$?
set -e

if [[ "$pos_status" -eq "$online_status" ]]; then
  cat "$tmp_dir/pos.log" "$tmp_dir/online.log"
  echo "FAIL: expected exactly one POS/online contender to commit; pos=$pos_status online=$online_status"
  exit 1
fi
if [[ "$pos_status" -ne 0 ]] && ! grep -Eq 'branch_daily_sku_capacity_exceeded|branch_capacity_exceeded' "$tmp_dir/pos.log"; then
  cat "$tmp_dir/pos.log"
  echo "FAIL: POS contender failed for a reason other than the shared quota."
  exit 1
fi
if [[ "$online_status" -ne 0 ]] && ! grep -Eq 'branch_daily_sku_capacity_exceeded|branch_capacity_exceeded' "$tmp_dir/online.log"; then
  cat "$tmp_dir/online.log"
  echo "FAIL: online contender failed for a reason other than the shared quota."
  exit 1
fi
if [[ "$blocked" -ne 1 ]]; then
  echo "FAIL: no competing database session was observed waiting on a lock."
  exit 1
fi

pos_extra="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select coalesce(sum(i.quantity),0) from public.pos_sales s join public.pos_sale_items i on i.sale_id=s.id where s.branch_id='$branch_id' and i.product_id='$product_id' and s.id<>'$baseline_sale_id' and s.customer_reference='quota-race-pos-contender' and s.payment_status<>'voided';")"
online_extra="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select coalesce(sum(r.quantity),0) from public.order_reservations r where r.branch_id='$branch_id' and r.product_id='$product_id' and r.service_date='$race_date' and r.status in ('active','held_for_verification','consumed');")"
pos_baseline="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select coalesce(sum(i.quantity),0) from public.pos_sales s join public.pos_sale_items i on i.sale_id=s.id where s.id='$baseline_sale_id' and s.payment_status<>'voided';")"
total_used=$((pos_baseline + pos_extra + online_extra))

if [[ "$pos_baseline" != "99" || "$total_used" != "100" || $((pos_extra + online_extra)) -ne 1 ]]; then
  echo "FAIL: shared quota reconciliation mismatch: baseline_pos=$pos_baseline contender_pos=$pos_extra online_reservations=$online_extra total=$total_used"
  exit 1
fi

echo "PASS: POS and public online checkout raced on one branch/SKU/service date; exactly one 1-unit contender committed."
echo "PASS: reconciled usage is exactly 100/100 (baseline POS=$pos_baseline, contender POS=$pos_extra, online reservations=$online_extra)."
