import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("ERP integration UI displays configuration presence only", () => {
  const start = html.indexOf("async function loadIntegrations()");
  const end = html.indexOf("async function loadBackupRuns()", start);
  assert.ok(start >= 0 && end > start, "integration renderer must be isolated");
  const block = html.slice(start, end);
  assert.match(block, /x\.has_config\?'Konfigurasi tersimpan; detail sensitif hanya diproses server\.'/);
  assert.doesNotMatch(block, /x\.secret_reference/);
  assert.doesNotMatch(block, /JSON\.stringify\(x\.config\|\|\{\}\)/);
});
