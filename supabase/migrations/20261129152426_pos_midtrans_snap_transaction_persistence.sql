alter table public.pos_payment_intents
 add column if not exists snap_token text,
 add column if not exists redirect_url text,
 add column if not exists provider_response_hash text,
 add column if not exists snap_created_at timestamptz;
alter table public.pos_payment_intents
 drop constraint if exists pos_payment_intents_provider_response_hash_check;
alter table public.pos_payment_intents
 add constraint pos_payment_intents_provider_response_hash_check
 check(provider_response_hash is null or provider_response_hash ~ '^[0-9a-f]{64}$');

create or replace function public.pos_attach_midtrans_snap_atomic(
 p_tenant_id uuid,p_branch_id uuid,p_actor_user_id uuid,p_sale_id uuid,p_intent_id uuid,
 p_snap_token text,p_redirect_url text,p_provider_response_hash text
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_intent public.pos_payment_intents%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='POS_SERVICE_ROLE_REQUIRED';end if;
 if p_snap_token is null or length(btrim(p_snap_token)) not between 8 and 500
  or p_redirect_url is null or p_redirect_url not like 'https://app.sandbox.midtrans.com/snap/v2/vtweb/%'
  or p_provider_response_hash is null or p_provider_response_hash !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='MIDTRANS_SNAP_RESPONSE_INVALID';
 end if;
 if not public.pos_actor_can_access_branch(p_actor_user_id,p_tenant_id,p_branch_id) then
  raise exception using errcode='42501',message='POS_BRANCH_SCOPE_DENIED';
 end if;
 select * into v_intent from public.pos_payment_intents
 where id=p_intent_id and tenant_id=p_tenant_id and branch_id=p_branch_id and sale_id=p_sale_id
  and provider_id='midtrans' for update;
 if not found or v_intent.status<>'pending' then raise exception using errcode='P0002',message='POS_PENDING_MIDTRANS_INTENT_NOT_FOUND';end if;
 if v_intent.snap_token is not null then
  return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
   'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',true);
 end if;
 update public.pos_payment_intents set snap_token=btrim(p_snap_token),redirect_url=p_redirect_url,
  provider_response_hash=p_provider_response_hash,snap_created_at=now(),updated_at=now()
 where id=v_intent.id returning * into v_intent;
 return jsonb_build_object('intentId',v_intent.id,'providerOrderId',v_intent.provider_order_id,
  'snapToken',v_intent.snap_token,'redirectUrl',v_intent.redirect_url,'idempotentReplay',false);
end $$;
revoke all on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.pos_attach_midtrans_snap_atomic(uuid,uuid,uuid,uuid,uuid,text,text,text) to service_role;
