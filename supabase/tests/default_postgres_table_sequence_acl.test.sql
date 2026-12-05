begin;
select plan(4);

select ok(
  not exists (
    select 1
    from pg_default_acl d
    join pg_namespace n on n.oid=d.defaclnamespace
    cross join lateral aclexplode(d.defaclacl) a
    where n.nspname='public'
      and d.defaclrole='postgres'::regrole
      and d.defaclobjtype='r'
      and a.grantee in (0,'anon'::regrole,'authenticated'::regrole)
  ),
  'postgres default table privileges do not grant direct access to client roles'
);

select ok(
  not exists (
    select 1
    from pg_default_acl d
    join pg_namespace n on n.oid=d.defaclnamespace
    cross join lateral aclexplode(d.defaclacl) a
    where n.nspname='public'
      and d.defaclrole='postgres'::regrole
      and d.defaclobjtype='S'
      and a.grantee in (0,'anon'::regrole,'authenticated'::regrole)
  ),
  'postgres default sequence privileges do not grant direct access to client roles'
);

select ok(
  exists (
    select 1
    from pg_default_acl d
    join pg_namespace n on n.oid=d.defaclnamespace
    cross join lateral aclexplode(d.defaclacl) a
    where n.nspname='public'
      and d.defaclrole='postgres'::regrole
      and d.defaclobjtype='r'
      and a.grantee='service_role'::regrole
  ),
  'postgres default table privileges preserve the service_role grant'
);

select ok(
  exists (
    select 1
    from pg_default_acl d
    join pg_namespace n on n.oid=d.defaclnamespace
    cross join lateral aclexplode(d.defaclacl) a
    where n.nspname='public'
      and d.defaclrole='postgres'::regrole
      and d.defaclobjtype='S'
      and a.grantee='service_role'::regrole
  ),
  'postgres default sequence privileges preserve the service_role grant'
);

select * from finish();
rollback;
