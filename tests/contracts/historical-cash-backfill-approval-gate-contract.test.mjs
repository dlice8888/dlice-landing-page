import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const activeWorkflows = [
  ".github/workflows/staging-cashier-access-acceptance.yml",
  ".github/workflows/staging-cashier-pos-e6.yml",
  ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
];

test("historical cash backfill is not coupled to cashier access or POS acceptance", async () => {
  for (const path of activeWorkflows) {
    const workflow = await readFile(new URL("../../" + path.replace(/^\.\//, ""), import.meta.url), "utf8");
    assert.doesNotMatch(workflow, /historical-cash-tender-backfill/);
    assert.doesNotMatch(workflow, /historical cash tender backfill/i);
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
