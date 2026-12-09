begin;

select plan(4);

select ok(
  exists (
    select 1
    from storage.buckets
    where id = 'delivery-proof'
      and name = 'delivery-proof'
  ),
  'delivery proof bucket exists with the canonical identifier'
);

select is(
  (select public from storage.buckets where id = 'delivery-proof'),
  false,
  'delivery proof bucket is private'
);

select is(
  (select file_size_limit from storage.buckets where id = 'delivery-proof'),
  5242880::bigint,
  'delivery proof bucket enforces the five MiB upload limit'
);

select ok(
  (
    select allowed_mime_types @> array['image/jpeg', 'image/png', 'image/webp']::text[]
    from storage.buckets
    where id = 'delivery-proof'
  ),
  'delivery proof bucket allows only the handler-supported image formats'
);

select * from finish();

rollback;
