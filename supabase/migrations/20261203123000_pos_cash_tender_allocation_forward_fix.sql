-- Restore the cash tender ledger write on the current POS idempotent sale RPC.
-- This is a forward, narrowly scoped patch: do not replay the older full RPC body,
-- which could overwrite later POS, recipe, stock, or KDS changes.
do $migration$
declare
 v_def text;
 v_old text;
 v_new text;
begin
 v_def := pg_get_functiondef(
  'public.erp_create_pos_sale_idempotent(uuid,uuid,jsonb,text,bigint,text,text,uuid,text)'::regprocedure
 );

 if position('insert into public.pos_sale_tenders' in lower(v_def)) > 0 then
  return;
 end if;

 v_old := $anchor$    update public.pos_shifts set expected_cash_idr=expected_cash_idr +
      ((select total_idr from public.pos_sales where id=(result->>'sale_id')::uuid) - (result->>'total_idr')::bigint)
    where id=p_shift_id;
    -- Record the final post-modifier cash amount exactly once in the tender ledger.
    insert into public.pos_sale_tenders(sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by)
    select s.id,s.branch_id,1,'cash',s.total_idr,p_actor_user_id
    from public.pos_sales s where s.id=(result->>'sale_id')::uuid and s.branch_id=p_branch_id;$anchor$;

 v_new := $replacement$    update public.pos_shifts set expected_cash_idr=expected_cash_idr +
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
    on conflict (sale_id,tender_sequence) do nothing;$replacement$;

 if position(v_old in v_def)=0 then
  raise exception 'pos_cash_tender_allocation_rpc_anchor_missing';
 end if;

 v_def := replace(v_def,v_old,v_new);
 execute v_def;
end
$migration$;
