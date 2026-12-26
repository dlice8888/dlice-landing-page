import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(".github/workflows/dlice-master-staging-acceptance.yml", "utf8");

test("Procurement and Supplier preserve original branch and path filters in the master workflow", () => {
  assert.ok(workflow.includes("feat/staging-purchase-requisitions-20261023"));
  assert.ok(workflow.includes('BASE_REF: ${{ github.base_ref }}'));
  for (const pathFragment of [
    "tests/staging/procurement-requisition-contract",
    "tests/staging/procurement-receiving-positive",
    "tests/contracts/procurement-receiving-contract",
    "supabase/migrations/20261023160257_purchase_requisitions",
    "supabase/migrations/20261023160440_purchase_requisition_conversion_index",
    "supabase/functions/dlice-orders/index",
    "erp",
    ".github/workflows/(procurement-requisition-contract",
    ".github/workflows/(procurement-requisition-contract|procurement-receiving-contract|procurement-supplier|dlice-master-staging-acceptance)",
    ".github/workflows/(procurement-requisition-contract|procurement-receiving-contract|procurement-supplier|dlice-master-staging-acceptance)",
    ".github/workflows/(procurement-requisition-contract|procurement-receiving-contract|procurement-supplier|dlice-master-staging-acceptance)",
  ]) assert.ok(workflow.includes(pathFragment), "missing procurement path filter: " + pathFragment);
});

test("Procurement requisition and receiving remain separate checked Node contract jobs", () => {
  assert.ok(workflow.includes("procurement-requisition-contract:"));
  assert.ok(workflow.includes("procurement-receiving-contract:"));
  assert.ok(workflow.includes("uses: ./.github/actions/node-contract"));
  assert.ok(workflow.includes("node tests/staging/procurement-requisition-contract.mjs"));
  assert.ok(workflow.includes("node tests/contracts/procurement-receiving-contract.mjs"));
});

test("single stable procurement gate fails closed unless both contracts pass", () => {
  assert.match(workflow, /procurement-contract:\s*\n\s+name: contract/);
  assert.match(workflow, /needs: \[legacy-contract-path-filter, procurement-requisition-contract, procurement-receiving-contract\]/);
  assert.match(workflow, /needs\.procurement-requisition-contract\.result/);
  assert.match(workflow, /needs\.procurement-receiving-contract\.result/);
  assert.match(workflow, /if \[\[ .* != "success" \|\| .* != "success" \]\]/);
  assert.match(workflow, /concurrency:[\s\S]*?cancel-in-progress: false/);
  assert.match(workflow, /permissions:\s*\n\s+contents: read/);
});
