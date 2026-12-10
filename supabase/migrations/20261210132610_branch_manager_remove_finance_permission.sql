-- Remove Finance authority from the Branch Manager job-description baseline.
-- Finance remains exclusively assigned through the Finance Controller job position.
begin;

do $$
declare
  v_count integer;
  v_permissions jsonb;
begin
  select count(*) into v_count
  from public.job_positions
  where code = 'branch_manager'
    and is_active is true;

  if v_count <> 1 then
    raise exception 'expected exactly one active branch_manager job position; found %', v_count;
  end if;

  select default_permissions into v_permissions
  from public.job_positions
  where code = 'branch_manager'
    and is_active is true;

  if jsonb_typeof(v_permissions) is distinct from 'array' then
    raise exception 'branch_manager default_permissions must be a JSON array';
  end if;
end;
$$;

update public.job_positions
set default_permissions = coalesce(default_permissions, '[]'::jsonb) - 'finance'
where code = 'branch_manager'
  and is_active is true
  and default_permissions ? 'finance';

do $$
begin
  if exists (
    select 1
    from public.job_positions
    where code = 'branch_manager'
      and is_active is true
      and default_permissions ? 'finance'
  ) then
    raise exception 'Branch Manager must not retain Finance permission';
  end if;
end;
$$;

commit;
