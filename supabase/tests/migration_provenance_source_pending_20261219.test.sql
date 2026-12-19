BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(2);

SELECT ok(
  EXISTS (
    SELECT 1 FROM supabase_migrations.schema_migrations
    WHERE version = '20261219192000'
  ),
  'disposable replay applies POS Owner price policy snapshot migration'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM supabase_migrations.schema_migrations
    WHERE version = '20261219193000'
  ),
  'disposable replay applies reseller Owner catalog mapping migration'
);

SELECT * FROM finish();
ROLLBACK;
