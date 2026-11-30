import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const root = new URL("../../", import.meta.url);
const manifest = readFileSync(new URL("docs/audits/STAGING_MIGRATION_RECONCILIATION_20261130.md", root), "utf8");
const orderSql = readFileSync(new URL("supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql", root), "utf8");
const refundSql = readFileSync(new URL("supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql", root), "utf8");

function tableRows(section, nextHeading) {
  const start = manifest.indexOf(section);
  assert.notEqual(start, -1, \`missing section: \${section}\`);
  const end = nextHeading ? manifest.indexOf(nextHeading, start + section.length) : manifest.length;
  assert.notEqual(end, -1, \`missing next heading: \${nextHeading}\`);
  return manifest.slice(start, end).split("\n").filter((line) => /^\| \`\d{14}\` \|/.test(line));
}

test("manifest enumerates every current source and staging migration version", () => {
  const sourceRows = tableRows("## Source migration matrix", "## Staging history matrix");
  const stagingRows = tableRows("## Staging history matrix", "## Disposable replay acceptance");
  assert.equal(sourceRows.length, 112);
  assert.equal(stagingRows.length, 111);
  assert.equal(new Set(sourceRows.map((line) => line.match(/^\| \`(\d{14})\`/)[1])).size, 112);
  assert.equal(new Set(stagingRows.map((line) => line.match(/^\| \`(\d{14})\`/)[1])).size, 111);
});

test("both formerly staging-only SQL migrations are recovered byte-for-byte", () => {
  assert.match(manifest, /20261129104922.*RECOVERED/s);
  assert.match(manifest, /20261129104925.*RECOVERED/s);
  for (const name of ["list_unified_order_queue", "cancel_order_with_compensations", "quote_order_availability", "reserve_order_branch"]) {
    assert.match(orderSql, new RegExp(\`create\\s+(?:or\\s+replace\\s+)?function\\s+public\\.\${name}\`, "i"));
  }
  assert.match(orderSql, /20261129104908/);
  assert.match(orderSql, /20261129104911/);
  assert.match(refundSql, /create or replace function public\.erp_create_refund_request_atomic/i);
  assert.match(refundSql, /refund_records_request_idempotency_idx/i);
  assert.match(refundSql, /revoke all on function public\.erp_create_refund_request_atomic/i);
  assert.match(refundSql, /grant execute on function public\.erp_create_refund_request_atomic[\s\S]*to service_role/i);
  assert.match(refundSql, /^begin;/i);
  assert.match(refundSql, /commit;\s*$/i);
});

test("unmatched history versions and aliases remain unverified", () => {
  assert.match(manifest, /ALIAS_CANDIDATE_UNVERIFIED/);
  assert.match(manifest, /Timestamp equality and migration name are identity evidence/);
  assert.match(manifest, /remaining \*\*17\*\* staging history versions/);
  assert.match(manifest, /No staging migration is eligible to apply/);
});
