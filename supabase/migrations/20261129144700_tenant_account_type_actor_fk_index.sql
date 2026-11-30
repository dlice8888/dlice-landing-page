create index if not exists tenant_account_type_events_actor_created_idx on public.tenant_account_type_events (actor_user_id, created_at desc);
