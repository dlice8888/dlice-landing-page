do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_submit_manual_payment_atomic(uuid,uuid,uuid,uuid,text,bigint,text,text,text)'::regprocedure) into v_def;
 v_old := $old$if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then$old$;
 v_new := $new$if split_part(p_proof_storage_path,'/',1)<>p_tenant_id::text
  or split_part(p_proof_storage_path,'/',2)<>p_branch_id::text then
  raise exception using errcode='42501',message='POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID';
 end if;
 if not exists(select 1 from storage.objects o where o.bucket_id='dlice-payment-proofs'
   and o.name=btrim(p_proof_storage_path) and o.archived_at is null and o.is_delete_marker=false) then
  raise exception using errcode='P0002',message='POS_MANUAL_PAYMENT_PROOF_NOT_FOUND';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then$new$;
 if position(v_old in v_def)=0 then raise exception 'MANUAL_PAYMENT_PROOF_CHECK_INSERTION_POINT_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;