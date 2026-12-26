import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { ERP_PREVIEW_POSITIONS } from '../../src/erp-workspace-preview.mjs';

const matrixUrl = new URL('../../docs/architecture/ERP_ACTION_PERMISSION_MATRIX_DRAFT.md', import.meta.url);
const sourceUrl = new URL('../../supabase/functions/dlice-orders/tenant-permissions.ts', import.meta.url);

test('the proposed action matrix covers every canonical HR position exactly once', async () => {
  const matrix = await readFile(matrixUrl, 'utf8');
  assert.equal(ERP_PREVIEW_POSITIONS.length, 17);
  const table = matrix.split('## Cross-cutting action controls')[0];
  const rows = table.split('\n').filter(line => line.startsWith('|') && !line.startsWith('| Canonical HR position |') && !line.startsWith('|---'));
  const positionRows = rows.filter(line => ERP_PREVIEW_POSITIONS.some(position => line.startsWith('| ' + position.label + ' |')));
  assert.equal(positionRows.length, 17, 'the position matrix must contain exactly 17 decision rows');
  for (const position of ERP_PREVIEW_POSITIONS) {
    const matching = positionRows.filter(line => line.startsWith('| ' + position.label + ' |'));
    assert.equal(matching.length, 1, position.code + ' must have one action decision row');
  }
});

test('the action matrix distinguishes all action verbs and scope dimensions', async () => {
  const matrix = await readFile(matrixUrl, 'utf8');
  for (const verb of ['| Read |', 'Create / submit', '| Update |', '| Approve |', 'Post / settle', '| Reconcile |']) {
    assert.ok(matrix.includes(verb), 'missing action dimension: ' + verb);
  }
  for (const scope of ['tenant', 'branch', 'region', 'active shift', 'warehouse', 'station']) {
    assert.ok(matrix.toLowerCase().includes(scope), 'missing scope dimension: ' + scope);
  }
  assert.match(matrix, /DESIGN DRAFT — NOT AN AUTHORIZATION POLICY/);
  assert.match(matrix, /Mandatory deny rules/);
  assert.match(matrix, /Minimum per-handler negative test matrix/);
});

test('server-side permission helpers preserve deny-by-default tenant boundaries', async () => {
  const source = await readFile(sourceUrl, 'utf8');
  assert.match(source, /membership\.status !== "active"/);
  assert.match(source, /membership\.tenant_id !== tenantId/);
  assert.match(source, /TENANT_SCOPED_ACCEPTANCE_ACTIONS/);
  assert.match(source, /return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
  assert.match(source, /membership\.status === "active" && typeof membership\.tenant_id === "string"/);
  assert.match(source, /\["tenant_owner", "tenant_admin"\]/);
  assert.match(source, /profileIsActive === true/);
  assert.match(source, /input\.appMetadata\?\.platform_owner === true/);
});

test('preview positions are never treated as production authorization grants', async () => {
  const preview = await readFile(new URL('../../src/erp-workspace-preview.mjs', import.meta.url), 'utf8');
  const matrix = await readFile(matrixUrl, 'utf8');
  assert.match(preview, /Never use this module for production authorization/);
  assert.match(matrix, /preview dropdown does not evaluate this grid/i);
  assert.match(matrix, /A preview fixture or visible navigation item is never an authorization credential/);
});
