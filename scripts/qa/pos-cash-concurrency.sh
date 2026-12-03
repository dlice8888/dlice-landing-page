#!/usr/bin/env bash
set -euo pipefail

: "${LOCAL_DB_URL:?LOCAL_DB_URL must point to the disposable local Supabase database}"

tenant_id="b3000000-0000-4000-8000-000000000001"
actor_id="b3000000-0000-4000-8000-000000000010"
branch_id="b3000000-0000-4000-8000-000000000101"
shift_id="b3000000-0000-4000-8000-000000000301"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into public.tenants(id,slug,legal_name,status,plan_code,settings,account_type)
values ('$tenant_id','pos-cash-concurrency-test','POS Cash Concurrency Test','active','starter','{}','standard');
insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values ('$actor_id','authenticated','authenticated','pos-cash-concurrency@invalid.example','{}','{}',now(),now());
insert into public.admin_profiles(user_id,role,display_name,is_active,permissions)
values ('$actor_id','owner','POS concurrency actor',true,'["*"]');
insert into public.tenant_memberships(tenant_id,user_id,role,permissions,status)
values ('$tenant_id','$actor_id','tenant_owner','["*"]','active');
insert into public.branches(id,tenant_id,code,name,status,pos_shift_variance_threshold_idr)
values ('$branch_id','$tenant_id','POS-CASH-CONCURRENCY','POS Cash Concurrency','active',5000);
insert into public.pos_shifts(id,branch_id,opened_by,opening_cash_idr,expected_cash_idr,status)
values ('$shift_id','$branch_id','$actor_id',1000,1000,'open');
select public.pos_reconcile_cash_drawer_atomic(
 '$tenant_id','$branch_id','$actor_id','$shift_id',1000,'concurrent close baseline'
);
commit;
SQL

snapshot_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select count(*) from public.pos_cash_reconciliation_snapshots where shift_id='$shift_id';")"
if [[ "$snapshot_count" != "1" ]]; then
  echo "FAIL: concurrency fixture must have exactly one reconciliation snapshot; found $snapshot_count"
  exit 1
fi

cat > "$tmp_dir/close-a.sql" <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select id from public.pos_shifts where id='$shift_id' for update;
select pg_sleep(5);
select public.pos_close_shift_atomic(
 '$tenant_id','$branch_id','$actor_id','$shift_id',1000,'concurrent close A'
);
commit;
SQL

cat > "$tmp_dir/close-b.sql" <<SQL
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.pos_close_shift_atomic(
 '$tenant_id','$branch_id','$actor_id','$shift_id',1000,'concurrent close B'
);
commit;
SQL

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q -f "$tmp_dir/close-a.sql" >"$tmp_dir/close-a.log" 2>&1 &
close_a_pid=$!
sleep 0.25

set +e
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q -f "$tmp_dir/close-b.sql" >"$tmp_dir/close-b.log" 2>&1 &
close_b_pid=$!
set -e

blocked=0
for attempt in $(seq 1 40); do
  waiting="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
    "select count(*) from pg_stat_activity where wait_event_type='Lock' and query ilike '%pos_close_shift_atomic%';")"
  if [[ "$waiting" -gt 0 ]]; then
    blocked=1
    break
  fi
  sleep 0.1
done

set +e
wait "$close_a_pid"
close_a_status=$?
wait "$close_b_pid"
close_b_status=$?
set -e

if [[ "$blocked" -ne 1 ]]; then
  cat "$tmp_dir/close-a.log" "$tmp_dir/close-b.log"
  echo "FAIL: competing close did not wait on the first session's shift lock."
  exit 1
fi
if [[ "$close_a_status" -ne 0 ]]; then
  cat "$tmp_dir/close-a.log"
  echo "FAIL: first close did not complete successfully."
  exit 1
fi
if [[ "$close_b_status" -eq 0 ]] || ! grep -q "pos_shift_not_open" "$tmp_dir/close-b.log"; then
  cat "$tmp_dir/close-b.log"
  echo "FAIL: second concurrent close was not rejected with pos_shift_not_open."
  exit 1
fi

final_status="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select status from public.pos_shifts where id='$shift_id';")"
close_snapshot_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select count(*) from public.pos_shift_close_snapshots where shift_id='$shift_id';")"
close_audit_count="$(psql "$LOCAL_DB_URL" -X -Atq -v ON_ERROR_STOP=1 -c \
  "select count(*) from public.admin_audit_logs where action='pos_shift_closed' and entity_id='$shift_id';")"

if [[ "$final_status" != "closed" || "$close_snapshot_count" != "1" || "$close_audit_count" != "1" ]]; then
  echo "FAIL: close reconciliation mismatch: status=$final_status snapshots=$close_snapshot_count audit=$close_audit_count"
  exit 1
fi

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL
begin;
select set_config('session_replication_role','replica',true);
delete from public.pos_cash_reconciliation_snapshots where shift_id='$shift_id';
delete from public.pos_shift_close_snapshots where shift_id='$shift_id';
delete from public.admin_audit_logs where actor_user_id='$actor_id';
delete from public.pos_shifts where id='$shift_id';
delete from public.branches where id='$branch_id';
delete from public.tenant_memberships where tenant_id='$tenant_id' and user_id='$actor_id';
delete from public.admin_profiles where user_id='$actor_id';
delete from auth.users where id='$actor_id';
delete from public.tenants where id='$tenant_id';
commit;
SQL

echo "PASS: two independent PostgreSQL sessions raced to close one shift; exactly one close snapshot and one close audit event persisted."
