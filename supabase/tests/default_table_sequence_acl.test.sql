BEGIN;
SELECT plan(2);

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_default_acl d
  JOIN pg_namespace n ON n.oid = d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  WHERE n.nspname = 'public'
    AND d.defaclrole = 'postgres'::regrole
    AND d.defaclobjtype = 'r'
    AND a.grantee IN (0, 'anon'::regrole, 'authenticated'::regrole)
), 'postgres default privileges do not grant table privileges to PUBLIC, anon or authenticated');

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_default_acl d
  JOIN pg_namespace n ON n.oid = d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  WHERE n.nspname = 'public'
    AND d.defaclrole = 'postgres'::regrole
    AND d.defaclobjtype = 'S'
    AND a.grantee IN (0, 'anon'::regrole, 'authenticated'::regrole)
), 'postgres default privileges do not grant sequence privileges to PUBLIC, anon or authenticated');

SELECT * FROM finish();
ROLLBACK;
