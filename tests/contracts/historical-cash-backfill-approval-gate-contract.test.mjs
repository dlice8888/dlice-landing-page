import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const masterPath = ".github/workflows/dlice-master-staging-acceptance.yml";

test("historical cash backfill is not coupled to Cashier access or POS acceptance", async () => {
  const workflow = await readFile(new URL("../../" + masterPath, import.meta.url), "utf8");
  const cashier = workflow.slice(workflow.indexOf("  cashier-access-verification:"), workflow.indexOf("  cashier-pos-e6:"));
  const pos = workflow.slice(workflow.indexOf("  cashier-pos-e6:"), workflow.indexOf("  owner-import:"));
  for (const block of [cashier, pos]) {
    assert.doesNotMatch(block, /historical-cash-tender-backfill/);
    assert.doesNotMatch(block, /historical cash tender backfill/i);
  }
});

test("retired backfill is archived until Finance Controller approval and OPEN-period checks are implemented", async () => {
  const archive = await readFile(new URL("../../docs/legacy-staging-artifacts/2026-12-09-historical-cash-tender-backfill.mjs", import.meta.url), "utf8");
  const readme = await readFile(new URL("../../docs/legacy-staging-artifacts/README.md", import.meta.url), "utf8");
  assert.match(archive, /ARCHIVED 2026-12-09/);
  assert.match(archive, /DO NOT EXECUTE/);
  assert.match(readme, /Finance Controller approval/);
  assert.match(readme, /fiscal period is OPEN/i);
  await assert.rejects(readFile(new URL("../staging/historical-cash-tender-backfill.mjs", import.meta.url)));
});
