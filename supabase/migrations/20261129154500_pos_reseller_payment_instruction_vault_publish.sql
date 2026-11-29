create or replace function public.pos_publish_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_bank_name text,p_account_holder text,p_account_number text,
 p_qris_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_secret_id uuid;v_masked text;v_existing public.reseller_payment_instructions%rowtype;v_secret_name text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner') then
  raise exception using errcode='42501',message='POS_PLATFORM_OWNER_REQUIRED';
 end if;
 if p_account_number is null or p_account_number !~ '^[0-9]{8,24}$' then
  raise exception using errcode='22023',message='POS_BANK_ACCOUNT_NUMBER_INVALID';
 end if;
 select * into v_existing from public.reseller_payment_instructions
  where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
 if found then return jsonb_build_object('instructionId',v_existing.id,'tenantId',p_tenant_id,'version',v_existing.version,'idempotentReplay',true);end if;
 v_secret_name:='reseller-bank-account-'||p_tenant_id::text||'-'||substr(encode(extensions.digest(p_idempotency_key,'sha256'),'hex'),1,16);
 v_secret_id:=vault.create_secret(p_account_number,v_secret_name,'HQ-managed Reseller bank account number for tenant '||p_tenant_id::text,null);
 v_masked:=repeat('•',greatest(length(p_account_number)-4,0))||right(p_account_number,4);
 return public.pos_set_reseller_payment_instructions_atomic(p_tenant_id,p_actor_user_id,p_bank_name,p_account_holder,
  v_masked,v_secret_id,p_qris_storage_path,p_idempotency_key);
end $$;
revoke all on function public.pos_publish_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_publish_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,text,text) to service_role;
