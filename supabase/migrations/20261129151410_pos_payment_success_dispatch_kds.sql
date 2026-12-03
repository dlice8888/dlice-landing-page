drop trigger if exists pos_sales_payment_success_kds_dispatch on public.pos_sales;
create trigger pos_sales_payment_success_kds_dispatch
after update of payment_status on public.pos_sales
for each row
when (old.payment_status is distinct from new.payment_status and new.payment_status='paid')
execute function public.dlice_dispatch_kitchen_ticket();
