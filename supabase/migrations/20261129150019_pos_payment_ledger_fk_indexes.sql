create index if not exists pos_provider_events_sale_received_idx on public.pos_provider_events(sale_id,received_at desc);
create index if not exists pos_manual_payment_submissions_branch_created_idx on public.pos_manual_payment_submissions(branch_id,created_at desc);
create index if not exists pos_manual_payment_submissions_sale_created_idx on public.pos_manual_payment_submissions(sale_id,created_at desc);
create index if not exists pos_manual_payment_decisions_branch_created_idx on public.pos_manual_payment_decisions(branch_id,created_at desc);
