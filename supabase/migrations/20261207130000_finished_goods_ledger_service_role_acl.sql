-- Tighten Finished Goods movement ledger privileges after production-floor rollout.
-- The immutable trigger is defense in depth; the service role must not hold UPDATE/DELETE grants.
begin;

revoke all on table public.finished_goods_movements
  from public, anon, authenticated, service_role;
grant select, insert on table public.finished_goods_movements to service_role;

commit;
