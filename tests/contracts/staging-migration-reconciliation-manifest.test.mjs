import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const manifest = readFileSync(
  new URL("../../docs/audits/STAGING_MIGRATION_RECONCILIATION_20261130.md", import.meta.url),
  "utf8",
);

function tableRows(section, nextHeading) {
  const start = manifest.indexOf(section);
  assert.notEqual(start, -1, `missing section: ${section}`);
  const end = nextHeading ? manifest.indexOf(nextHeading, start + section.length) : manifest.length;
  assert.notEqual(end, -1, `missing next heading: ${nextHeading}`);
  return manifest.slice(start, end).split("\n").filter((line) => /^\| `\d{14}` \|/.test(line));
}

test("migration reconciliation manifest records all source and staging versions", () => {
  const sourceRows = tableRows("## Source migration matrix", "## Staging history matrix");
  const stagingRows = tableRows("## Staging history matrix", "## Disposable replay acceptance");
  assert.equal(sourceRows.length, 110);
  assert.equal(stagingRows.length, 111);
  assert.equal(new Set(sourceRows.map((line) => line.match(/^\| `(\d{14})`/)[1])).size, 110);
  assert.equal(new Set(stagingRows.map((line) => line.match(/^\| `(\d{14})`/)[1])).size, 111);
});

test("the two staging-only migrations remain explicit blockers", () => {
  assert.match(manifest, /\| `20261129104922` \| `20261129100000_order_management_workflows` \| \*\*UNRECOVERED\*\*/);
  assert.match(manifest, /\| `20261129104925` \| `20261129153000_refund_request_atomic` \| \*\*UNRECOVERED\*\*/);
  assert.match(manifest, /No staging migration is eligible to run yet/);
});

test("alias candidates are not represented as proven equivalence", () => {
  assert.match(manifest, /ALIAS_CANDIDATE_UNVERIFIED/);
  assert.match(manifest, /Name-derived alias is a candidate only/);
  assert.match(manifest, /Timestamp equality is an identity match only/);
});
