do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_decide_refund_atomic(uuid,uuid,uuid,uuid,text,text,integer)'::regprocedure) into v_def;
 v_old := $old$if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then$old$;
 v_new := $new$if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 perform set_config('request.jwt.claim.role','service_role',true);
 if p_expected_version is null or p_expected_version<1 then raise exception using errcode='22023',message='POS_REFUND_EXPECTED_VERSION_REQUIRED';end if;
 if p_decision is null or p_decision not in ('approve','reject','approved','rejected') or p_reason is null or length(btrim(p_reason)) not between 8 and 500 then$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_DECISION_AUTH_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;

do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.pos_request_refund_atomic(uuid,uuid,uuid,uuid,text,bigint,text,jsonb)'::regprocedure) into v_def;
 v_old := $old$ v_approval_id uuid; v_existing public.refund_records%rowtype;$old$;
 v_new := $new$ v_approval_id uuid; v_approval_version integer; v_existing public.refund_records%rowtype;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_APPROVAL_VERSION_DECL_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select id into v_approval_id from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);$old$;
 v_new := $new$select id,version into v_approval_id,v_approval_version from public.executive_approval_requests where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_existing.id order by created_at desc limit 1;
  return jsonb_build_object('refundId',v_existing.id,'approvalId',v_approval_id,'approvalVersion',v_approval_version,'tenantId',p_tenant_id,'branchId',p_branch_id,'status',v_existing.status,'idempotentReplay',true);$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_REPLAY_VERSION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$select id into v_approval_id from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;$old$;
 v_new := $new$select id,version into v_approval_id,v_approval_version from public.executive_approval_requests
  where tenant_id=p_tenant_id and entity_type='refund_record' and entity_id=v_refund.id order by created_at desc limit 1;$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_NEW_VERSION_PATCH_NOT_FOUND';end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old := $old$return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);$old$;
 v_new := $new$return jsonb_build_object('refundId',v_refund.id,'approvalId',v_approval_id,'approvalVersion',v_approval_version,'tenantId',p_tenant_id,'branchId',p_branch_id,'status','requested','idempotentReplay',false);$new$;
 if position(v_old in v_def)=0 then raise exception 'POS_REFUND_RETURN_VERSION_PATCH_NOT_FOUND';end if;
 execute replace(v_def,v_old,v_new);
end $$;
