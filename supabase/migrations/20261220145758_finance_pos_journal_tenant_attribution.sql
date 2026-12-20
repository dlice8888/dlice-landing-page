-- Attribute new POS payment and settlement journal entries to their source tenant.
-- Historical journal rows are intentionally untouched; remediation requires a separately
-- approved, source-validated adjustment process.
create or replace function public.finance_enforce_pos_journal_tenant_attribution()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_source_tenant_id uuid;
begin
  if new.source_type = 'pos_sale_payment' then
    select b.tenant_id
      into v_source_tenant_id
    from public.pos_sales s
    join public.branches b on b.id = s.branch_id
    where s.id = new.source_id
      and s.branch_id = new.branch_id;

    if not found or v_source_tenant_id is null then
      raise exception using errcode = '23514',
        message = 'POS_PAYMENT_JOURNAL_SOURCE_TENANT_NOT_FOUND';
    end if;
  elsif new.source_type in ('pos_manual_settlement', 'pos_midtrans_settlement') then
    select ps.tenant_id
      into v_source_tenant_id
    from public.payment_settlements ps
    where ps.id = new.source_id;

    if not found or v_source_tenant_id is null then
      raise exception using errcode = '23514',
        message = 'POS_SETTLEMENT_JOURNAL_SOURCE_TENANT_NOT_FOUND';
    end if;

    if new.branch_id is not null and not exists (
      select 1
      from public.branches b
      where b.id = new.branch_id
        and b.tenant_id = v_source_tenant_id
    ) then
      raise exception using errcode = '23514',
        message = 'POS_SETTLEMENT_JOURNAL_BRANCH_TENANT_MISMATCH';
    end if;
  else
    return new;
  end if;

  if new.tenant_id is not null and new.tenant_id is distinct from v_source_tenant_id then
    raise exception using errcode = '23514',
      message = 'POS_JOURNAL_TENANT_SOURCE_MISMATCH';
  end if;

  new.tenant_id := v_source_tenant_id;
  return new;
end;
$function$;

revoke all on function public.finance_enforce_pos_journal_tenant_attribution() from public;
revoke all on function public.finance_enforce_pos_journal_tenant_attribution() from anon;
revoke all on function public.finance_enforce_pos_journal_tenant_attribution() from authenticated;
revoke all on function public.finance_enforce_pos_journal_tenant_attribution() from service_role;

drop trigger if exists finance_pos_journal_tenant_attribution
  on public.finance_journal_entries;

create trigger finance_pos_journal_tenant_attribution
before insert or update of tenant_id, branch_id, source_type, source_id
on public.finance_journal_entries
for each row
execute function public.finance_enforce_pos_journal_tenant_attribution();
