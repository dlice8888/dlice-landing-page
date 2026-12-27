import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");

function route(name, nextMarker) {
  const start = edge.indexOf(`if(action==="${name}")`);
  assert.ok(start >= 0, name + " route exists");
  const end = edge.indexOf(nextMarker, start + 1);
  assert.ok(end > start, name + " route boundary exists");
  return edge.slice(start, end);
}

test("Task Inbox is read-only, permission-gated and restricted to assigned branches", () => {
  assert.match(edge, /"erp-list-branch-tasks": "branches"/);
  const block = route("erp-list-branch-tasks", 'if(action==="erp-list-order-notifications")');
  assert.match(block, /hasPerm\("branches"\)/);
  assert.match(block, /branchIdsForActor\(\)/);
  assert.match(block, /assignedBranchIds\.includes\(requestedBranch\)/);
  assert.match(block, /admin\.from\("branch_ops_tasks"\)\.select/);
  assert.doesNotMatch(block, /\.insert\(|\.update\(|\.delete\(/);
});

test("Notification Center is read-only, permission-gated and restricted to assigned branches", () => {
  assert.match(edge, /"erp-list-order-notifications": "orders"/);
  const block = route("erp-list-order-notifications", "const hasFinanceHQ = async");
  assert.match(block, /hasPerm\("orders"\)/);
  assert.match(block, /branchIdsForActor\(\)/);
  assert.match(block, /assignedBranchIds\.includes\(requestedBranch\)/);
  assert.match(block, /admin\.from\("order_notification_outbox"\)\.select/);
  assert.doesNotMatch(block, /\.insert\(|\.update\(|\.delete\(/);
});

test("Executive workspace renders read-only task and notification panels", () => {
  assert.match(ui, /id="taskInboxList"/);
  assert.match(ui, /id="notificationCenterList"/);
  assert.match(ui, /id="refreshTaskInbox"/);
  assert.match(ui, /id="refreshNotificationCenter"/);
  assert.match(ui, /call\('erp-list-branch-tasks'/);
  assert.match(ui, /call\('erp-list-order-notifications'/);
});

test("notification errors and assignee identifiers are redacted from the Executive UI", () => {
  const block = route("erp-list-order-notifications", "const hasFinanceHQ = async");
  assert.match(block, /has_error:Boolean\(last_error\)/);
  assert.doesNotMatch(block, /return json\(\{notifications:data/);
  assert.doesNotMatch(ui, /esc\(x\.last_error/);
  assert.doesNotMatch(ui, /esc\(x\.assignee_user_id/);
  assert.match(ui, /x\.has_error\?/);
});
