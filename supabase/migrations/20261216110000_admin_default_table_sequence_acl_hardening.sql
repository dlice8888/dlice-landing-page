-- Admin & Access Control: prevent future public-schema tables and sequences
-- created by postgres-owned migrations from inheriting broad client ACLs.
--
-- Forward-only consolidation of equivalent source migrations from PR #215
-- (20261205130000) and PR #285 (20261212210000). This does not rewrite
-- migration history and does not change privileges on existing relations.
-- service_role defaults are intentionally preserved.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM PUBLIC, anon, authenticated;
