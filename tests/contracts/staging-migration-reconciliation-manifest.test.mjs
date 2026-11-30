import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const root = new URL("../../", import.meta.url);
const manifest = readFileSync(new URL("docs/audits/STAGING_MIGRATION_RECONCILIATION_20261130.md", root), "utf8");
const orderSql = readFileSync(new URL("supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql", root), "utf8");
const refundSql = readFileSync(new URL("supabase/migrations/20261129104925_20261129153000_refund_request_atomic.sql", root), "utf8");
const executiveSql = readFileSync(new URL("supabase/migrations/20261128102000_executive_approval_center.sql", root), "utf8");
const transitionSql = readFileSync(new URL("supabase/migrations/20261128103500_order_state_transition_atomic.sql", root), "utf8");
const menuRecipeSql = readFileSync(new URL("supabase/migrations/20261129050000_menu_recipe_workflows.sql", root), "utf8");
const hqManualSql = readFileSync(new URL("supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql", root), "utf8");

function tableRows(section, nextHeading) {
  const start = manifest.indexOf(section);
  assert.notEqual(start, -1, "missing section: " + section);
  const end = nextHeading ? manifest.indexOf(nextHeading, start + section.length) : manifest.length;
  assert.notEqual(end, -1, "missing next heading: " + nextHeading);
  return manifest.slice(start, end).split("\n").filter((line) =>
    line.startsWith("| ") &&
    line.charAt(2) === String.fromCharCode(96) &&
    /^\d{14}$/.test(line.slice(3, 17))
  );
}

test("manifest enumerates every current source and staging migration version", () => {
  const sourceRows = tableRows("## Source migration matrix", "## Staging history matrix");
  const stagingRows = tableRows("## Staging history matrix", "## Exact SQL statement verification for the 17 alias history rows");
  assert.equal(sourceRows.length, 112);
  assert.equal(stagingRows.length, 111);
  assert.equal(new Set(sourceRows.map((line) => line.slice(3, 17))).size, 112);
  assert.equal(new Set(stagingRows.map((line) => line.slice(3, 17))).size, 111);
});

test("all staging alias history statements match their source files exactly", () => {
  const sourceRows = tableRows("## Source migration matrix", "## Staging history matrix");
  const stagingRows = tableRows("## Staging history matrix", "## Exact SQL statement verification for the 17 alias history rows");
  const hashRows = tableRows("## Exact SQL statement verification for the 17 alias history rows", "## Historical recovery validation");
  assert.equal(sourceRows.filter((line) => line.includes("ALIAS_VERIFIED_EXACT_SQL_MATCH")).length, 14);
  assert.equal(stagingRows.filter((line) => line.includes("ALIAS_VERIFIED_EXACT_SQL_MATCH")).length, 17);
  assert.equal(hashRows.length, 17);
  assert.doesNotMatch(manifest, /ALIAS_CANDIDATE_UNVERIFIED/);
  assert.match(manifest, /All \*\*17\/17\*\* comparisons are exact/);
  assert.match(manifest, /Source-only migrations not present in staging history: \*\*4\*\*/);
  assert.match(manifest, /Unmatched staging-only history versions: \*\*0\*\*/);
});

test("recovered applied SQL retains the historical workflow guards and missing RPCs", () => {
  assert.match(manifest, /20261129104922.*EXACT SQL MATCH/s);
  assert.match(manifest, /20261129104925.*EXACT SQL MATCH/s);
  const orderLower = orderSql.toLowerCase();
  for (const name of ["list_unified_order_queue", "cancel_order_with_compensations", "quote_order_availability", "reserve_order_branch"]) {
    assert.ok(orderLower.includes("function public." + name), "missing Order Management RPC: " + name);
  }
  const refundLower = refundSql.toLowerCase();
  assert.ok(refundLower.includes("create or replace function public.erp_create_refund_request_atomic"));
  assert.ok(refundLower.includes("refund_records_request_idempotency_idx"));
  assert.ok(refundLower.includes("revoke all on function public.erp_create_refund_request_atomic"));
  assert.ok(refundLower.includes("grant execute on function public.erp_create_refund_request_atomic"));
  assert.match(refundSql, /^begin;/i);
  assert.match(refundSql, /commit;\s*$/i);
  assert.ok(executiveSql.toLowerCase().includes("insert into public.executive_approval_policies"));
  assert.ok(transitionSql.includes("v_paid_total bigint"));
  assert.ok(transitionSql.includes("ORDER_PAID_PAYMENT_TOTAL_REQUIRED"));
  assert.ok(menuRecipeSql.toLowerCase().includes("function public.map_tenant_inventory_item"));
  assert.ok(menuRecipeSql.toLowerCase().includes("function public.map_tenant_recipe_scope"));
  assert.match(hqManualSql, /drop function public\.pos_create_payment_intent_atomic\(uuid,uuid,uuid,uuid,text,text,text\)/i);
  assert.match(hqManualSql, /drop function public\.pos_attach_midtrans_snap_atomic\(uuid,uuid,uuid,uuid,uuid,text,text,text\)/i);
});

test("source-only migrations remain gated pending staging approval", () => {
  assert.match(manifest, /No staging migration is eligible to apply/);
  assert.match(manifest, /20261129133000_pos_single_cash_tender_allocation/);
  assert.match(manifest, /20261130121101_pos_hq_manual_payment_cross_tenant/);
  assert.match(manifest, /20261130121102_harden_owner_branch_assignment_json_boolean/);
  assert.match(manifest, /20261130121103_pos_cash_tender_single_atomic_finalize/);
});
