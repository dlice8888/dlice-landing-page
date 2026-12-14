-- Admin/Access/Security: prevent client roles from inheriting broad ACLs
-- on newly-created public tables and sequences.
--
-- This migration intentionally changes DEFAULT privileges only. It does not
-- revoke privileges on existing relations; existing object grants are reviewed
-- and managed separately.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM PUBLIC, anon, authenticated;
