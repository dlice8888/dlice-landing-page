import test from "node:test";
import assert from "node:assert/strict";
import {
  copyFileSync,
  mkdtempSync,
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const root = process.cwd();
const auditSource = resolve(root, "scripts/staging/workflow-consolidation-audit.mjs");
const workflowSource = resolve(root, ".github/workflows/dlice-master-staging-acceptance.yml");

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), "dlice-workflow-audit-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  mkdirSync(join(dir, "scripts/staging"), { recursive: true });
  mkdirSync(join(dir, ".github/workflows"), { recursive: true });
  copyFileSync(auditSource, join(dir, "scripts/staging/workflow-consolidation-audit.mjs"));
  copyFileSync(workflowSource, join(dir, ".github/workflows/dlice-master-staging-acceptance.yml"));
  return dir;
}

function runAudit(dir) {
  const output = join(dir, "github-output.txt");
  const result = spawnSync(
    process.execPath,
    ["scripts/staging/workflow-consolidation-audit.mjs"],
    { cwd: dir, encoding: "utf8", env: { ...process.env, GITHUB_OUTPUT: output } },
  );
  return {
    ...result,
    output: readFileSync(output, "utf8"),
  };
}

test("single canonical master workflow passes the consolidation audit", (t) => {
  const dir = fixture(t);
  const result = runAudit(dir);
  assert.equal(result.status, 0, result.stderr || result.stdout);
  assert.match(result.stdout, /WORKFLOW CONSOLIDATION PASS/);
  assert.match(result.output, /complete=true/);
});

test("more than one workflow YAML fails closed and reports incomplete output", (t) => {
  const dir = fixture(t);
  writeFileSync(join(dir, ".github/workflows/legacy.yml"), "name: legacy\\n");
  const result = runAudit(dir);
  assert.equal(result.status, 1, "multiple workflow files must fail CI");
  assert.match(result.stderr, /Expected exactly one workflow YAML/);
  assert.match(result.output, /complete=false/);
});

test("a reusable workflow YAML reference fails closed", (t) => {
  const dir = fixture(t);
  const path = join(dir, ".github/workflows/dlice-master-staging-acceptance.yml");
  const source = readFileSync(path, "utf8");
  writeFileSync(path, source + "\\n# forbidden legacy call\\nuses: ./.github/workflows/legacy.yml\\n");
  const result = runAudit(dir);
  assert.equal(result.status, 1, "legacy workflow references must fail CI");
  assert.match(result.stderr, /reusable workflow YAML reference remains/);
  assert.match(result.output, /complete=false/);
});
