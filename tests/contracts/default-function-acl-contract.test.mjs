import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
const migration=await readFile("supabase/migrations/20261119182606_revoke_default_public_function_execute.sql","utf8");
const sqlTest=await readFile("supabase/tests/default_function_execute_acl.test.sql","utf8");
const workflow=await readFile(".github/workflows/dlice-master-staging-acceptance.yml","utf8");
const replay=await readFile("scripts/qa/disposable-migration-replay.sh","utf8");
test("default function privileges deny public client EXECUTE for the application migration owner",()=>{
 assert.match(migration,/ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public[\s\S]*?REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated/);
 assert.match(migration,/REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated/);
 assert.match(migration,/GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role/);
 for(const fn of ["erp_guard_journal_period","erp_guard_refund_amount","set_updated_at"])assert.ok(migration.includes(`REVOKE EXECUTE ON FUNCTION public.${fn}() FROM PUBLIC, anon, authenticated;`),fn);
});
test("database ACL assertions are included in the master disposable replay",()=>{
 for(const term of ["has_function_privilege('anon'","has_function_privilege('authenticated'","has_function_privilege('service_role'"])assert.ok(sqlTest.includes(term));
 assert.match(workflow,/disposable-migration-replay:/);
 assert.match(workflow,/scripts\/qa\/disposable-migration-replay\.sh/);
 assert.match(replay,/supabase test db/);
 assert.match(replay,/supabase\/tests/);
});
