import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const migration = readFileSync(
  new URL('../../supabase/migrations/20261220145758_finance_pos_journal_tenant_attribution.sql', import.meta.url),
  'utf8',
);

test('POS payment journals derive tenant from the sale branch', () => {
  assert.match(migration, /new\.source_type\s*=\s*'pos_sale_payment'/i);
  assert.match(migration, /s\.id\s*=\s*new\.source_id/i);
  assert.match(migration, /s\.branch_id\s*=\s*new\.branch_id/i);
  assert.match(migration, /new\.tenant_id\s*:=\s*v_source_tenant_id/i);
});

test('POS settlement journals derive tenant from the settlement source', () => {
  assert.match(migration, /'pos_manual_settlement',\s*'pos_midtrans_settlement'/i);
  assert.match(migration, /ps\.id\s*=\s*new\.source_id/i);
  assert.match(migration, /POS_SETTLEMENT_JOURNAL_BRANCH_TENANT_MISMATCH/);
});

test('POS journal tenant mismatches fail closed and legacy rows are not backfilled', () => {
  assert.match(migration, /POS_JOURNAL_TENANT_SOURCE_MISMATCH/);
  assert.match(migration, /before insert or update of tenant_id, branch_id, source_type, source_id/i);
  assert.doesNotMatch(migration, /update\s+public\.finance_journal_entries\s+set\s+tenant_id/i);
});

test('trigger helper is not directly executable by API roles', () => {
  assert.match(migration, /revoke all on function public\.finance_enforce_pos_journal_tenant_attribution\(\) from public/i);
  assert.match(migration, /from anon/i);
  assert.match(migration, /from authenticated/i);
  assert.match(migration, /from service_role/i);
});
