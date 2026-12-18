#!/usr/bin/env bash
set -euo pipefail

: "${LOCAL_DB_URL:?LOCAL_DB_URL must point to the disposable local Supabase database}"
: "${REPLACEMENT_MIGRATION_FILE:=/tmp/20261203140629_pos_cash_preallocated_tender_finalization.sql}"

REFUND_FN="public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)"
TENDER_FN="public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)"

# Dependency, refund semantics, ACL and RLS checks against the exact replayed schema.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<'SQL'
do $check$
declare
  v_refund text;
  v_tender text;
  v_refund_oid regprocedure := 'public.pos_transition_order_state_atomic(uuid,uuid,uuid,uuid,text,text,integer,text,text,text,text)'::regprocedure;
  v_tender_oid regprocedure := 'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure;
begin
  if to_regclass('public.orders') is null
     or to_regclass('public.payment_records') is null
     or to_regclass('public.refund_records') is null
     or to_regclass('public.order_state_transition_events') is null
     or to_regclass('public.pos_sale_tenders') is null
     or to_regclass('public.pos_tender_idempotency_requests') is null
     or to_regprocedure('public.pos_actor_can_access_branch(uuid,uuid,uuid)') is null then
    raise exception 'PR36_REPLACE_DEPENDENCY_MISSING';
  end if;

  v_refund := lower(pg_get_functiondef(v_refund_oid));
  if position('public.payment_records' in v_refund)=0
     or position('sum(p.amount_idr)' in v_refund)=0
     or position('p.status in (''paid'',''refunded'')' in v_refund)=0
     or position('public.refund_records' in v_refund)=0
     or position('sum(r.amount_idr)' in v_refund)=0
     or position('product_subtotal_idr' in v_refund)>0 then
    raise exception 'PR36_REFUND_CALCULATION_REPLACEMENT_ASSERTION_FAILED';
  end if;

  if (select prosecdef from pg_proc where oid=v_refund_oid) then
    raise exception 'PR36_REFUND_FUNCTION_MUST_REMAIN_SECURITY_INVOKER';
  end if;
  if has_function_privilege('anon',v_refund_oid,'EXECUTE')
     or has_function_privilege('authenticated',v_refund_oid,'EXECUTE')
     or not has_function_privilege('service_role',v_refund_oid,'EXECUTE') then
    raise exception 'PR36_REFUND_FUNCTION_ACL_INVALID';
  end if;

  if not exists (
    select 1 from pg_class c
    where c.oid='public.order_state_transition_events'::regclass
      and c.relrowsecurity and c.relforcerowsecurity
  ) then
    raise exception 'PR36_ORDER_STATE_EVENT_RLS_NOT_FORCED';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='order_state_transition_events'
      and policyname='service_role_only' and 'service_role'=any(roles)
  ) then
    raise exception 'PR36_ORDER_STATE_SERVICE_POLICY_MISSING';
  end if;
  if has_table_privilege('anon','public.order_state_transition_events','SELECT')
     or has_table_privilege('authenticated','public.order_state_transition_events','SELECT')
     or not has_table_privilege('service_role','public.order_state_transition_events','SELECT') then
    raise exception 'PR36_ORDER_STATE_EVENT_TABLE_ACL_INVALID';
  end if;

  v_tender := pg_get_functiondef(v_tender_oid);
  if position('POS_TENDER_PREALLOCATED_MISMATCH' in v_tender)=0
     or position('pos_tender_idempotency_requests' in lower(v_tender))=0 then
    raise exception 'PR36_TENDER_REPLACEMENT_NOT_APPLIED';
  end if;
  if has_function_privilege('anon',v_tender_oid,'EXECUTE')
     or has_function_privilege('authenticated',v_tender_oid,'EXECUTE') then
    raise exception 'PR36_TENDER_FUNCTION_CLIENT_EXECUTE_GRANT';
  end if;
end
$check$;
SQL

# Reconstruct the pre-replacement function body in the disposable DB, then run
# the exact receiver migration inside an outer transaction with a deliberate
# post-migration failure. The receiver has no COMMIT: the outer transaction
# must roll back the function patch. This distinguishes it from the source
# occurrence, whose explicit COMMIT would escape the caller's rollback.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<'SQL'
do $restore$
declare
  v_definition text;
  v_old text := $old$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total+p_amount_idr<>v_sale.total_idr then raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';end if;
 select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
 insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
 values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
 returning id into v_tender_id;
$old$;
  v_new text := $new$
 select coalesce(sum(amount_idr),0) into v_total from public.pos_sale_tenders where sale_id=p_sale_id;
 if v_total=0 then
  select coalesce(max(tender_sequence),0)+1 into v_sequence from public.pos_sale_tenders where sale_id=p_sale_id;
  insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,reference,created_by)
  values(p_sale_id,p_branch_id,v_sequence,p_payment_method,p_amount_idr,left(coalesce(p_reference,v_submission.external_reference),120),p_actor_user_id)
  returning id into v_tender_id;
 elsif p_payment_method='cash'
   and v_total=v_sale.total_idr
   and (select count(*) from public.pos_sale_tenders where sale_id=p_sale_id)=1
   and not exists(select 1 from public.pos_tender_idempotency_requests where sale_id=p_sale_id)
 then
  select t.id into v_tender_id
  from public.pos_sale_tenders t
  where t.sale_id=p_sale_id
    and t.branch_id=p_branch_id
    and t.tender_sequence=1
    and t.payment_method='cash'
    and t.amount_idr=p_amount_idr
    and t.created_by=p_actor_user_id
    and t.reference is null
  order by t.tender_sequence
  limit 1
  for update;
  if v_tender_id is null then
   raise exception using errcode='23514',message='POS_TENDER_PREALLOCATED_MISMATCH';
  end if;
 else
  raise exception using errcode='23514',message='POS_TENDER_TOTAL_MISMATCH';
 end if;
$new$;
begin
  v_definition := pg_get_functiondef(
    'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
  );
  if position(v_new in v_definition)=0 then
    raise exception 'PR36_ROLLBACK_FIXTURE_NEW_ANCHOR_MISSING';
  end if;
  execute replace(v_definition,v_new,v_old);
end
$restore$;
SQL

if psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 --single-transaction \
  -f "$REPLACEMENT_MIGRATION_FILE" -c "select 1/0;" >/tmp/pr36-replace-rollback.log 2>&1; then
  echo "FAIL: forced post-migration error unexpectedly committed."
  cat /tmp/pr36-replace-rollback.log
  exit 1
fi

if psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -Atq -c "
  select case
    when position('POS_TENDER_PREALLOCATED_MISMATCH' in pg_get_functiondef(
      'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
    ))=0 then 'PASS' else 'FAIL' end;
" | grep -qx PASS; then
  echo "PASS: receiver migration patch rolled back after the forced post-migration failure."
else
  echo "FAIL: receiver migration patch survived the forced rollback."
  cat /tmp/pr36-replace-rollback.log
  exit 1
fi

# Restore the expected exact-head receiver state after the rollback probe.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 --single-transaction -f "$REPLACEMENT_MIGRATION_FILE"
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -Atq -c "
  select case
    when position('POS_TENDER_PREALLOCATED_MISMATCH' in pg_get_functiondef(
      'public.pos_record_tender_atomic(uuid,uuid,uuid,uuid,text,text,bigint,text,uuid,uuid,text)'::regprocedure
    ))>0 then 'PASS' else 'FAIL' end;
" | grep -qx PASS

echo "PASS: PR36 refund semantics, dependencies, ACL/RLS and receiver transaction rollback."
