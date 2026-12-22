import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/procurement-supplier.yml", "utf8");

test("Procurement and Supplier contracts preserve both original trigger path sets", () => {
  assert.match(workflow, /push:\s*\n\s+branches: \[staging, feat\/staging-purchase-requisitions-20261023\]/);
  assert.match(workflow, /pull_request:\s*\n\s+branches: \[staging\]/);
  for (const path of [
    "tests/staging/procurement-requisition-contract.mjs",
    "tests/staging/procurement-receiving-positive.mjs",
    "tests/contracts/procurement-receiving-contract.mjs",
    "supabase/migrations/20261023160257_purchase_requisitions.sql",
    "supabase/migrations/20261023160440_purchase_requisition_conversion_index.sql",
    "supabase/functions/dlice-orders/index.ts",
    "erp.html",
    ".github/workflows/procurement-requisition-contract.yml",
    ".github/workflows/procurement-receiving-contract.yml",
    ".github/workflows/procurement-supplier.yml",
  ]) assert.ok(workflow.includes(path), "missing procurement path filter: " + path);
});

test("Procurement requisition and receiving run as separate reusable contract jobs", () => {
  assert.match(workflow, /requisition-contract:\s*\n\s+uses: \.\/\.github\/workflows\/reusable-node-contract\.yml/);
  assert.match(workflow, /check_name: procurement-requisition-contract/);
  assert.match(workflow, /node tests\/staging\/procurement-requisition-contract\.mjs/);
  assert.match(workflow, /receiving-contract:\s*\n\s+uses: \.\/\.github\/workflows\/reusable-node-contract\.yml/);
  assert.match(workflow, /check_name: procurement-receiving-contract/);
  assert.match(workflow, /node tests\/contracts\/procurement-receiving-contract\.mjs/);
});

test("single stable contract gate fails closed unless both procurement contracts pass", () => {
  assert.match(workflow, /contract:\s*\n\s+needs: \[requisition-contract, receiving-contract\]/);
  assert.match(workflow, /needs\.requisition-contract\.result/);
  assert.match(workflow, /needs\.receiving-contract\.result/);
  assert.match(workflow, /if \[\[ .* != "success" \|\| .* != "success" \]\]/);
  assert.match(workflow, /group: procurement-supplier-contracts/);
  assert.match(workflow, /cancel-in-progress: false/);
  assert.match(workflow, /permissions:\s*\n\s+contents: read/);
});
