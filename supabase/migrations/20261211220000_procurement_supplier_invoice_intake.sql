begin;

alter table public.procurement_supplier_invoices
  add column if not exists attachment_sha256 text,
  add column if not exists attachment_mime_type text,
  add column if not exists attachment_size_bytes bigint;

alter table public.procurement_supplier_invoices
  add constraint procurement_supplier_invoice_attachment_sha256_check
    check (attachment_sha256 is null or attachment_sha256 ~ '^[0-9a-f]{64}$'),
  add constraint procurement_supplier_invoice_attachment_mime_check
    check (attachment_mime_type is null or attachment_mime_type in
      ('application/pdf','image/jpeg','image/png','image/webp')),
  add constraint procurement_supplier_invoice_attachment_size_check
    check (attachment_size_bytes is null or attachment_size_bytes between 1 and 5242880);

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values (
  'dlice-supplier-invoice-proofs',
  'dlice-supplier-invoice-proofs',
  false,
  5242880,
  array['application/pdf','image/jpeg','image/png','image/webp']
)
on conflict(id) do update
set name=excluded.name,
    public=false,
    file_size_limit=excluded.file_size_limit,
    allowed_mime_types=excluded.allowed_mime_types;

create or replace function public.procurement_receive_supplier_invoice(
  p_tenant_id uuid,
  p_branch_id uuid,
  p_purchase_order_id uuid,
  p_supplier_id uuid,
  p_supplier_invoice_number text,
  p_invoice_date date,
  p_due_date date,
  p_subtotal_idr bigint,
  p_tax_idr bigint,
  p_attachment_object_path text,
  p_attachment_sha256 text,
  p_attachment_mime_type text,
  p_attachment_size_bytes bigint,
  p_idempotency_key text,
  p_actor_user_id uuid
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_invoice public.procurement_supplier_invoices%rowtype;
  v_membership public.tenant_memberships%rowtype;
  v_expected_path text;
  v_extension text;
begin
  if p_tenant_id is null or p_branch_id is null or p_purchase_order_id is null
     or p_supplier_id is null or p_actor_user_id is null
     or p_supplier_invoice_number is null
     or length(btrim(p_supplier_invoice_number)) not between 1 and 120
     or p_invoice_date is null
     or (p_due_date is not null and p_due_date<p_invoice_date)
     or p_subtotal_idr is null or p_subtotal_idr<0
     or p_tax_idr is null or p_tax_idr<0
     or p_subtotal_idr>9223372036854775807-p_tax_idr
     or p_idempotency_key is null
     or p_idempotency_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or p_attachment_sha256 is null or p_attachment_sha256 !~ '^[0-9a-f]{64}$'
     or p_attachment_size_bytes is null or p_attachment_size_bytes not between 1 and 5242880
     or p_attachment_mime_type is null
     or p_attachment_mime_type not in ('application/pdf','image/jpeg','image/png','image/webp') then
    raise exception using errcode='22023', message='SUPPLIER_INVOICE_INVALID_INPUT';
  end if;

  if p_attachment_mime_type='application/pdf' then v_extension:='pdf';
  elsif p_attachment_mime_type='image/jpeg' then v_extension:='jpg';
  elsif p_attachment_mime_type='image/png' then v_extension:='png';
  else v_extension:='webp';
  end if;
  v_expected_path:=format(
    'tenants/%s/branches/%s/invoice-proofs/%s-%s.%s',
    p_tenant_id,p_branch_id,p_idempotency_key,p_attachment_sha256,v_extension
  );
  if p_attachment_object_path is distinct from v_expected_path then
    raise exception using errcode='22023', message='SUPPLIER_INVOICE_ATTACHMENT_PATH_INVALID';
  end if;
  if not exists (
    select 1 from storage.buckets b
    where b.id='dlice-supplier-invoice-proofs'
      and b.public=false
      and b.file_size_limit=5242880
      and b.allowed_mime_types @> array[p_attachment_mime_type]
  ) then
    raise exception using errcode='23514', message='SUPPLIER_INVOICE_PROOF_BUCKET_PRIVATE_REQUIRED';
  end if;
  if not exists (
    select 1 from storage.objects o
    where o.bucket_id='dlice-supplier-invoice-proofs'
      and o.name=p_attachment_object_path
      and o.archived_at is null
      and o.is_delete_marker=false
      and lower(coalesce(o.metadata->>'mimetype',''))=lower(p_attachment_mime_type)
      and nullif(o.metadata->>'size','')::bigint=p_attachment_size_bytes
  ) then
    raise exception using errcode='23503', message='SUPPLIER_INVOICE_ATTACHMENT_OBJECT_METADATA_MISMATCH';
  end if;
  if not exists (
    select 1 from public.branches b
    where b.id=p_branch_id and b.tenant_id=p_tenant_id and b.status='active'
  ) then
    raise exception using errcode='42501', message='SUPPLIER_INVOICE_BRANCH_SCOPE_DENIED';
  end if;

  select * into v_membership
  from public.tenant_memberships tm
  where tm.tenant_id=p_tenant_id and tm.user_id=p_actor_user_id and tm.status='active'
    and (tm.permissions @> '["procurement"]'::jsonb or tm.permissions @> '["*"]'::jsonb);
  if not found then
    raise exception using errcode='42501', message='SUPPLIER_INVOICE_PROCUREMENT_PERMISSION_REQUIRED';
  end if;
  if v_membership.role not in ('tenant_owner','tenant_admin') and not exists (
    select 1 from public.branch_assignments ba
    where ba.branch_id=p_branch_id and ba.user_id=p_actor_user_id
      and ba.employment_status='active'
      and ba.starts_on<=current_date
      and (ba.ends_on is null or ba.ends_on>=current_date)
  ) then
    raise exception using errcode='42501', message='SUPPLIER_INVOICE_BRANCH_ASSIGNMENT_REQUIRED';
  end if;
  if not exists (
    select 1 from public.suppliers s
    join public.supplier_tenant_links l on l.supplier_id=s.id
    where s.id=p_supplier_id and s.is_active
      and l.tenant_id=p_tenant_id and l.status='active'
  ) then
    raise exception using errcode='42501', message='SUPPLIER_INVOICE_ACTIVE_SUPPLIER_LINK_REQUIRED';
  end if;
  if not exists (
    select 1 from public.purchase_orders po
    where po.id=p_purchase_order_id and po.branch_id=p_branch_id
      and po.supplier_id=p_supplier_id
      and po.status in ('ordered','partially_received','received')
  ) then
    raise exception using errcode='23514', message='SUPPLIER_INVOICE_ELIGIBLE_PURCHASE_ORDER_REQUIRED';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_tenant_id::text||':'||p_idempotency_key,0));
  select * into v_invoice
  from public.procurement_supplier_invoices i
  where i.tenant_id=p_tenant_id and i.idempotency_key=p_idempotency_key;
  if found then
    if v_invoice.branch_id is distinct from p_branch_id
       or v_invoice.purchase_order_id is distinct from p_purchase_order_id
       or v_invoice.supplier_id is distinct from p_supplier_id
       or v_invoice.supplier_invoice_number is distinct from btrim(p_supplier_invoice_number)
       or v_invoice.invoice_date is distinct from p_invoice_date
       or v_invoice.due_date is distinct from p_due_date
       or v_invoice.subtotal_idr is distinct from p_subtotal_idr
       or v_invoice.tax_idr is distinct from p_tax_idr
       or v_invoice.attachment_object_path is distinct from p_attachment_object_path
       or v_invoice.attachment_sha256 is distinct from p_attachment_sha256
       or v_invoice.attachment_mime_type is distinct from p_attachment_mime_type
       or v_invoice.attachment_size_bytes is distinct from p_attachment_size_bytes
       or v_invoice.received_by is distinct from p_actor_user_id then
      raise exception using errcode='23505', message='SUPPLIER_INVOICE_IDEMPOTENCY_KEY_REUSED';
    end if;
    return jsonb_build_object(
      'invoice_id',v_invoice.id,'status',v_invoice.status,
      'supplier_invoice_number',v_invoice.supplier_invoice_number,
      'total_idr',v_invoice.total_idr,'created',false
    );
  end if;
  if exists (
    select 1 from public.procurement_supplier_invoices i
    where i.tenant_id=p_tenant_id and i.supplier_id=p_supplier_id
      and i.supplier_invoice_number=btrim(p_supplier_invoice_number)
  ) then
    raise exception using errcode='23505', message='SUPPLIER_INVOICE_NUMBER_EXISTS';
  end if;

  insert into public.procurement_supplier_invoices(
    tenant_id,branch_id,supplier_id,purchase_order_id,supplier_invoice_number,
    invoice_date,due_date,subtotal_idr,tax_idr,attachment_object_path,
    attachment_sha256,attachment_mime_type,attachment_size_bytes,
    idempotency_key,received_by
  ) values (
    p_tenant_id,p_branch_id,p_supplier_id,p_purchase_order_id,btrim(p_supplier_invoice_number),
    p_invoice_date,p_due_date,p_subtotal_idr,p_tax_idr,p_attachment_object_path,
    p_attachment_sha256,p_attachment_mime_type,p_attachment_size_bytes,
    p_idempotency_key,p_actor_user_id
  ) returning * into v_invoice;

  insert into public.admin_audit_logs(actor_user_id,action,entity_type,entity_id,metadata)
  values(
    p_actor_user_id,'procurement.supplier_invoice.received',
    'procurement_supplier_invoice',v_invoice.id::text,
    jsonb_build_object(
      'tenant_id',p_tenant_id,'branch_id',p_branch_id,
      'purchase_order_id',p_purchase_order_id,'supplier_id',p_supplier_id,
      'supplier_invoice_number',v_invoice.supplier_invoice_number,
      'total_idr',v_invoice.total_idr,'attachment_sha256',p_attachment_sha256,
      'idempotency_key',p_idempotency_key
    )
  );
  return jsonb_build_object(
    'invoice_id',v_invoice.id,'status',v_invoice.status,
    'supplier_invoice_number',v_invoice.supplier_invoice_number,
    'total_idr',v_invoice.total_idr,'created',true
  );
end;
$$;

revoke all on function public.procurement_receive_supplier_invoice(
  uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid
) from public,anon,authenticated;
grant execute on function public.procurement_receive_supplier_invoice(
  uuid,uuid,uuid,uuid,text,date,date,bigint,bigint,text,text,text,bigint,text,uuid
) to service_role;

commit;
