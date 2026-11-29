import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(
  new URL("../../supabase/migrations/20261129144343_tenant_account_type_hq_authority.sql", import.meta.url),
  "utf8",
);

test("tenant account type defaults safely to standard and is constrained", () => {
  assert.match(migration, /add column if not exists account_type text not null default 'standard'/i);
  assert.match(migration, /check \(account_type in \('standard', 'reseller'\)\)/i);
});

test("only service role can execute HQ tenant classification RPC", () => {
  assert.match(migration, /auth\.jwt\(\)\s*->>\s*'role'.*service_role/is);
  assert.match(migration, /tm\.role in \('tenant_owner','tenant_admin'\)/i);
  assert.match(migration, /ap\.role = 'owner'/i);
  assert.match(migration, /revoke all on function public\.set_tenant_account_type_atomic[\s\S]*from public, anon, authenticated/i);
  assert.match(migration, /grant execute on function public\.set_tenant_account_type_atomic[\s\S]*to service_role/i);
});

test("account type changes are idempotent, tenant-scoped and audited", () => {
  assert.match(migration, /unique \(tenant_id, idempotency_key\)/i);
  assert.match(migration, /pg_advisory_xact_lock/i);
  assert.match(migration, /tenant_account_type_events/i);
  assert.match(migration, /tenant_account_type_changed/i);
  assert.match(migration, /TENANT_ACCOUNT_TYPE_HQ_AUTHORITY_REQUIRED/i);
});

test("account type history cannot be updated or deleted", () => {
  assert.match(migration, /before update or delete on public\.tenant_account_type_events/i);
  assert.match(migration, /TENANT_ACCOUNT_TYPE_EVENT_IMMUTABLE/i);
});
