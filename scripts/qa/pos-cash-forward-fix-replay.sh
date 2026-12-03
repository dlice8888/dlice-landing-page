#!/usr/bin/env bash
set -euo pipefail

: "${LOCAL_DB_URL:?LOCAL_DB_URL must point to the disposable local Supabase database}"
: "${FORWARD_MIGRATION_FILE:=/tmp/20261203123000_pos_cash_tender_allocation_forward_fix.sql}"

# Recreate the precise live-staging drift in the disposable DB: the existing
# cash branch updates shift expected cash but is missing its tender-ledger insert.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -q <<'SQL'
do $fixture$
declare
  v_def text;
  v_old text;
  v_new text;
begin
  v_def := pg_get_functiondef(
    'public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure
  );
  v_old := $anchor$  if p_payment_method='cash' then
    update public.pos_shifts set expected_cash_idr=expected_cash_idr +
      ((select total_idr from public.pos_sales where id=(result->>'sale_id')::uuid) - (result->>'total_idr')::bigint)
    where id=p_shift_id;
  end if;$anchor$;
  v_new := $replacement$  if p_payment_method='cash' then
    update public.pos_shifts set expected_cash_idr=expected_cash_idr +
      ((select total_idr from public.pos_sales where id=(result->>'sale_id')::uuid) - (result->>'total_idr')::bigint)
    where id=p_shift_id;

    -- The cash tender must reflect the final post-modifier sale total.
    -- The sale idempotency lock prevents duplicate sale execution; the unique
    -- (sale_id, tender_sequence) key is the final database-level duplicate guard.
    insert into public.pos_sale_tenders(
      sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by
    )
    select s.id,s.branch_id,1,'cash',s.total_idr,p_actor_user_id
    from public.pos_sales s
    where s.id=(result->>'sale_id')::uuid and s.branch_id=p_branch_id
    on conflict (sale_id,tender_sequence) do nothing;
  end if;$replacement$;

  if position(v_new in v_def)=0 then
    raise exception 'forward_fix_fixture_expected_tender_block_missing';
  end if;
  v_def := replace(v_def,v_new,v_old);
  execute v_def;
end
$fixture$;
SQL

# Apply the forward fix again to the intentionally drifted disposable function.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -f "$FORWARD_MIGRATION_FILE"

# Fail if the forward patch did not restore the tender ledger write.
psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 -Atq -c "
  select case
    when position('insert into public.pos_sale_tenders' in lower(pg_get_functiondef(
      'public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure
    ))) > 0 then 'PASS'
    else 'FAIL'
  end;
" | grep -qx PASS

echo "PASS: forward cash-tender migration repaired a disposable live-staging-equivalent function drift."
