-- Cover every foreign key introduced or relied on by the Finished Goods ledger path.
-- These indexes keep tenant/branch deletes, joins, and row-lock checks bounded as volume grows.
begin;

create index if not exists finished_goods_movements_branch_id_idx
  on public.finished_goods_movements(branch_id);
create index if not exists finished_goods_movements_product_id_idx
  on public.finished_goods_movements(product_id);
create index if not exists finished_goods_movements_sale_id_idx
  on public.finished_goods_movements(sale_id);

create index if not exists finished_goods_reservations_batch_id_idx
  on public.finished_goods_reservations(batch_id);
create index if not exists finished_goods_reservations_branch_id_idx
  on public.finished_goods_reservations(branch_id);
create index if not exists finished_goods_reservations_output_id_idx
  on public.finished_goods_reservations(output_id);
create index if not exists finished_goods_reservations_product_id_idx
  on public.finished_goods_reservations(product_id);
create index if not exists finished_goods_reservations_sale_id_idx
  on public.finished_goods_reservations(sale_id);

create index if not exists production_batch_outputs_branch_batch_idx
  on public.production_batch_outputs(branch_id,batch_id);
create index if not exists production_batch_outputs_product_id_idx
  on public.production_batch_outputs(product_id);
create index if not exists production_batch_outputs_tenant_product_idx
  on public.production_batch_outputs(tenant_id,product_id);

create index if not exists tenant_finished_goods_policies_product_id_idx
  on public.tenant_finished_goods_policies(product_id);
create index if not exists tenant_finished_goods_policies_updated_by_idx
  on public.tenant_finished_goods_policies(updated_by);

-- RLS deny policies remain defense in depth, but secret recipe and raw-consumption
-- tables must not be directly exposed through the Data API to anon/authenticated.
revoke all on table
  public.recipes,
  public.recipe_ingredients,
  public.recipe_substitutions,
  public.production_batches,
  public.production_consumptions
from public, anon, authenticated;

commit;
