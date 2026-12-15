-- Prevent future public-schema tables and sequences created by postgres-owned
-- migrations from inheriting broad direct client privileges.
-- Existing object grants are intentionally unchanged; their RLS policies remain
-- the current access boundary and are reviewed separately.
begin;

alter default privileges for role postgres in schema public
  revoke all on tables from public, anon, authenticated;

alter default privileges for role postgres in schema public
  revoke all on sequences from public, anon, authenticated;

commit;
