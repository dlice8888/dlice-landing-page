-- Reseller H-2 cutoff guard. This is a fail-closed database primitive for the
-- authoritative reseller sales-order creation RPC to invoke in its transaction.
-- It does not create orders or authorize release of reseller ordering by itself.

create or replace function public.dlice_assert_reseller_order_cutoff(
  p_fulfillment_date date,
  p_timezone text,
  p_placed_at timestamptz default statement_timestamp()
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = pg_catalog, public
as $$
declare
  v_timezone text := nullif(btrim(p_timezone), '');
  v_placed_local timestamp without time zone;
  v_cutoff_date date;
begin
  if p_fulfillment_date is null then
    raise exception using errcode = '22004', message = 'RESELLER_ORDER_FULFILLMENT_DATE_REQUIRED';
  end if;
  if p_placed_at is null then
    raise exception using errcode = '22004', message = 'RESELLER_ORDER_TIMESTAMP_REQUIRED';
  end if;
  if v_timezone is null then
    raise exception using errcode = '22023', message = 'RESELLER_ORDER_TIMEZONE_REQUIRED';
  end if;
  begin
    v_placed_local := p_placed_at at time zone v_timezone;
  exception when invalid_parameter_value then
    raise exception using errcode = '22023', message = 'RESELLER_ORDER_TIMEZONE_INVALID';
  end;
  v_cutoff_date := p_fulfillment_date - 2;
  if v_placed_local::date >= v_cutoff_date then
    raise exception using
      errcode = 'P0001',
      message = 'RESELLER_ORDER_H2_CUTOFF_PASSED',
      detail = jsonb_build_object(
        'fulfillment_date', p_fulfillment_date,
        'cutoff_local', v_cutoff_date::text || 'T00:00:00',
        'placed_local', to_char(v_placed_local, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'timezone', v_timezone
      )::text;
  end if;
  return jsonb_build_object(
    'eligible', true,
    'fulfillment_date', p_fulfillment_date,
    'cutoff_date', v_cutoff_date,
    'cutoff_time', '00:00:00',
    'timezone', v_timezone,
    'placed_local', to_char(v_placed_local, 'YYYY-MM-DD"T"HH24:MI:SS')
  );
end;
$$;

revoke all on function public.dlice_assert_reseller_order_cutoff(date, text, timestamptz) from public, anon, authenticated;
grant execute on function public.dlice_assert_reseller_order_cutoff(date, text, timestamptz) to service_role;

comment on function public.dlice_assert_reseller_order_cutoff(date, text, timestamptz) is
  'Fail-closed H-2 reseller order cutoff guard. Must be called inside the authoritative reseller order creation transaction using database time and tenant business timezone.';
