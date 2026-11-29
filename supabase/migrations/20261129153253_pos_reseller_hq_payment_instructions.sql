create table if not exists public.reseller_payment_instructions (
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete restrict,
 version integer not null check(version>0),
 bank_name text not null check(length(btrim(bank_name)) between 2 and 120),
 account_holder text not null check(length(btrim(account_holder)) between 2 and 120),
 account_number_masked text not null check(length(btrim(account_number_masked)) between 4 and 32),
 bank_account_secret_id uuid not null references vault.secrets(id) on delete restrict,
 qris_storage_path text not null check(length(btrim(qris_storage_path)) between 1 and 500),
 effective_from timestamptz not null default now(),
 effective_until timestamptz,
 idempotency_key text not null check(length(btrim(idempotency_key)) between 8 and 120),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(tenant_id,version),
 unique(tenant_id,idempotency_key),
 check(effective_until is null or effective_until>effective_from)
);
create index if not exists reseller_payment_instructions_tenant_effective_idx
 on public.reseller_payment_instructions(tenant_id,effective_from desc,version desc);
create index if not exists reseller_payment_instructions_creator_idx
 on public.reseller_payment_instructions(created_by,created_at desc);
alter table public.reseller_payment_instructions enable row level security;
drop policy if exists reseller_payment_instructions_deny_direct_client_access on public.reseller_payment_instructions;
create policy reseller_payment_instructions_deny_direct_client_access on public.reseller_payment_instructions
 for all to anon,authenticated using(false) with check(false);
revoke all on public.reseller_payment_instructions from public,anon,authenticated;
grant all on public.reseller_payment_instructions to service_role;
drop trigger if exists reseller_payment_instructions_immutable on public.reseller_payment_instructions;
create trigger reseller_payment_instructions_immutable before update or delete on public.reseller_payment_instructions
 for each row execute function public.prevent_pos_manual_payment_ledger_mutation();

create or replace function public.pos_set_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_actor_user_id uuid,p_bank_name text,p_account_holder text,p_account_number_masked text,
 p_bank_account_secret_id uuid,p_qris_storage_path text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_version integer;v_id uuid;v_account_type text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not exists(select 1 from public.admin_profiles ap where ap.user_id=p_actor_user_id and ap.is_active=true and ap.role='owner') then
  raise exception using errcode='42501',message='POS_PLATFORM_OWNER_REQUIRED';
 end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 if p_bank_name is null or length(btrim(p_bank_name)) not between 2 and 120
  or p_account_holder is null or length(btrim(p_account_holder)) not between 2 and 120
  or p_account_number_masked is null or length(btrim(p_account_number_masked)) not between 4 and 32
  or p_bank_account_secret_id is null or p_qris_storage_path is null
  or split_part(p_qris_storage_path,'/',1)<>p_tenant_id::text
  or p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 8 and 120 then
  raise exception using errcode='22023',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_INVALID';
 end if;
 if not exists(select 1 from vault.decrypted_secrets where id=p_bank_account_secret_id and length(decrypted_secret)>0) then
  raise exception using errcode='P0002',message='POS_BANK_ACCOUNT_VAULT_SECRET_NOT_FOUND';
 end if;
 if not exists(select 1 from storage.objects where bucket_id='dlice-payment-assets' and name=btrim(p_qris_storage_path) and archived_at is null and is_delete_marker=false) then
  raise exception using errcode='P0002',message='POS_QRIS_ASSET_NOT_FOUND';
 end if;
 if exists(select 1 from public.reseller_payment_instructions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key) then
  select id,version into v_id,v_version from public.reseller_payment_instructions where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
  return jsonb_build_object('instructionId',v_id,'tenantId',p_tenant_id,'version',v_version,'idempotentReplay',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':payment-instructions',0));
 select coalesce(max(version),0)+1 into v_version from public.reseller_payment_instructions where tenant_id=p_tenant_id;
 insert into public.reseller_payment_instructions(tenant_id,version,bank_name,account_holder,account_number_masked,
  bank_account_secret_id,qris_storage_path,idempotency_key,created_by)
 values(p_tenant_id,v_version,btrim(p_bank_name),btrim(p_account_holder),btrim(p_account_number_masked),
  p_bank_account_secret_id,btrim(p_qris_storage_path),btrim(p_idempotency_key),p_actor_user_id)
 returning id into v_id;
 insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
 values(p_actor_user_id,'reseller_payment_instructions_published','reseller_payment_instructions',v_id::text,
  jsonb_build_object('tenant_id',p_tenant_id,'version',v_version,'bank_name',btrim(p_bank_name),
   'account_number_masked',btrim(p_account_number_masked),'qris_storage_path',btrim(p_qris_storage_path)));
 return jsonb_build_object('instructionId',v_id,'tenantId',p_tenant_id,'version',v_version,'idempotentReplay',false);
end $$;
revoke all on function public.pos_set_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pos_set_reseller_payment_instructions_atomic(uuid,uuid,text,text,text,uuid,text,text) to service_role;

create or replace function public.pos_get_reseller_payment_instructions_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_account_type text;v_instruction public.reseller_payment_instructions%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 select * into v_instruction from public.reseller_payment_instructions
 where tenant_id=p_tenant_id and effective_from<=now() and (effective_until is null or effective_until>now())
 order by version desc limit 1;
 if not found then raise exception using errcode='P0002',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_NOT_CONFIGURED';end if;
 return jsonb_build_object('tenantId',p_tenant_id,'branchId',p_branch_id,'version',v_instruction.version,
  'bankName',v_instruction.bank_name,'accountHolder',v_instruction.account_holder,
  'accountNumberMasked',v_instruction.account_number_masked,'bankAccountSecretId',v_instruction.bank_account_secret_id,
  'qrisStoragePath',v_instruction.qris_storage_path);
end $$;
revoke all on function public.pos_get_reseller_payment_instructions_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.pos_get_reseller_payment_instructions_atomic(uuid,uuid,uuid) to service_role;

create or replace function public.pos_get_reseller_bank_account_number_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid
) returns text
language plpgsql security definer set search_path=''
as $$
declare v_instruction public.reseller_payment_instructions%rowtype;v_account_type text;v_secret text;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';end if;
 select account_type into v_account_type from public.tenants where id=p_tenant_id;
 if v_account_type is distinct from 'reseller' then raise exception using errcode='42501',message='POS_PAYMENT_INSTRUCTIONS_RESELLER_ONLY';end if;
 select * into v_instruction from public.reseller_payment_instructions
 where tenant_id=p_tenant_id and effective_from<=now() and (effective_until is null or effective_until>now())
 order by version desc limit 1;
 if not found then raise exception using errcode='P0002',message='POS_RESELLER_PAYMENT_INSTRUCTIONS_NOT_CONFIGURED';end if;
 select decrypted_secret into v_secret from vault.decrypted_secrets where id=v_instruction.bank_account_secret_id;
 if v_secret is null or length(v_secret)=0 then raise exception using errcode='P0002',message='POS_BANK_ACCOUNT_SECRET_UNAVAILABLE';end if;
 return v_secret;
end $$;
revoke all on function public.pos_get_reseller_bank_account_number_atomic(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.pos_get_reseller_bank_account_number_atomic(uuid,uuid,uuid) to service_role;
