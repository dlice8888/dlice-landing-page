#!/usr/bin/env node
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const api = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const ui = readFileSync("erp.html", "utf8");

const actionStart = api.indexOf('if (action === "owner-command-center")');
assert.notEqual(actionStart, -1, "Owner Command Center action must exist");
const actionEnd = api.indexOf('if (action === "admin-list-staff")', actionStart);
assert.notEqual(actionEnd, -1, "Owner Command Center action must end before the next action");
const action = api.slice(actionStart, actionEnd);

assert.match(action, /if\s*\(!isPlatformOwner\)\s*return fail\([^;]+403/, "Endpoint must reject non-Platform-Owner callers");
assert.match(action, /admin_profiles.*select\(/s, "Endpoint must read operational account profiles");
for (const table of ["tenant_memberships", "branch_assignments", "job_positions", "tenants", "branches"]) {
  assert.match(action, new RegExp('admin\\.from\\("' + table + '"\\)\\.select\\('), `Endpoint must read ${table}`);
}
assert.doesNotMatch(action, /\.(insert|update|upsert|delete)\s*\(/, "Monitoring endpoint must remain read-only");
assert.match(action, /return json\(/, "Endpoint must return the monitoring read model");
assert.match(action, /admin_profiles!branch_assignments_user_id_fkey\(/, "Assignment owner profile relation must disambiguate user_id from assigned_by foreign keys");

assert.match(ui, /\['ownerMonitor','Pemantauan Jobdesk','branches'\]/, "Owner navigation entry must exist");
assert.match(ui, /id="ownerMonitorView"/, "Owner monitoring view must exist");
assert.match(ui, /call\("owner-command-center"\)/, "UI must call the dedicated read-only endpoint");
assert.match(ui, /data-owner-workspace=/, "UI must expose workspace inspection shortcuts");
assert.match(ui, /Belum terverifikasi/, "Unverified domains must not be reported as complete");
assert.match(ui, /const ownerDomains=\[/, "18-domain evidence matrix must exist");
const domainBlock = ui.match(/const ownerDomains=\[([\s\S]*?)\n\];/);
assert.ok(domainBlock, "Domain matrix definition must be parseable");
assert.equal((domainBlock[1].match(/^\[/gm) || []).length, 18, "Exactly 18 owner domains must be represented");
assert.match(ui, /esc\(\(m\.tenants\?\.legal_name/, "Tenant labels must be HTML-escaped");
assert.match(ui, /esc\(\(x\.branches\?\.code/, "Branch and job labels must be HTML-escaped");
console.log("PASS Owner Command Center contract: owner-only read, no mutations, account/workspace UI, 18 domains, and escaped labels.");
