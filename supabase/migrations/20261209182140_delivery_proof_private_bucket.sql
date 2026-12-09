-- Delivery proof objects are written only by the authenticated dlice-orders
-- Edge Function using the service-role client after branch authorization.
-- Keep the bucket private; storage.objects has no client policies by design.
insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'delivery-proof',
  'delivery-proof',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']::text[]
)
on conflict (id) do update
set
  name = excluded.name,
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;
