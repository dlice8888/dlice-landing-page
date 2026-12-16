BEGIN;
SELECT plan(4);

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_default_acl d
  JOIN pg_namespace n ON n.oid=d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  WHERE n.nspname='public'
    AND d.defaclrole='postgres'::regrole
    AND d.defaclobjtype='r'
    AND a.grantee IN (0,'anon'::regrole,'authenticated'::regrole)
), 'postgres default table privileges do not grant direct access to client roles');

SELECT ok(NOT EXISTS (
  SELECT 1
  FROM pg_default_acl d
  JOIN pg_namespace n ON n.oid=d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  WHERE n.nspname='public'
    AND d.defaclrole='postgres'::regrole
    AND d.defaclobjtype='S'
    AND a.grantee IN (0,'anon'::regrole,'authenticated'::regrole)
), 'postgres default sequence privileges do not grant direct access to client roles');

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_default_acl d
    JOIN pg_namespace n ON n.oid=d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE n.nspname='public' AND d.defaclrole='postgres'::regrole
      AND d.defaclobjtype='r' AND a.grantee='service_role'::regrole
  ),
  'postgres default table privileges preserve the service_role grant'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_default_acl d
    JOIN pg_namespace n ON n.oid=d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE n.nspname='public' AND d.defaclrole='postgres'::regrole
      AND d.defaclobjtype='S' AND a.grantee='service_role'::regrole
  ),
  'postgres default sequence privileges preserve the service_role grant'
);

SELECT * FROM finish();
ROLLBACK;
