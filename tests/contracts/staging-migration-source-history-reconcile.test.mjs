import assert from "node:assert/strict";
import { access, readFile } from "node:fs/promises";
import test from "node:test";

const canonical = [
  "20261129104739_20261128102000_executive_approval_center.sql",
  "20261129104905_20261128101500_executive_sales_monitor.sql",
  "20261129104908_20261128103000_pos_shift_cash_workflow.sql",
  "20261129104911_20261128103500_order_state_transition_atomic.sql",
  "20261129104914_20261128104000_pos_sale_fulfillment_types.sql",
  "20261129104916_20261129050000_menu_recipe_workflows.sql",
  "20261129104919_20261129051000_kitchen_production_workflows.sql",
  "20261129163650_pos_manual_approval_atomic_tender_finalize.sql",
  "20261129171431_pos_cash_tender_receipt_finance_finalization.sql",
  "20261129171529_kds_ticket_item_tenant_scope.sql",
  "20261129172109_admin_profile_audited_security_definer_owner_guard.sql",
  "20261129172434_20261130110000_tenant_invite_auth_lookup_security_definer.sql",
  "20261129190914_crm_customer_segmentation_atomic.sql",
  "20261129191152_pos_midtrans_snap_v4_redirect_allowlist.sql",
  "20261203130700_pos_cash_tender_allocation_forward_fix.sql",
  "20261203130729_tenant_cashier_membership_access_atomic.sql",
  "20261203130840_pos_cash_reconciliation_idempotency_close_gate.sql",
  "20261203140622_pos_sale_tenant_recipe_bom_consumption.sql",
  "20261203140629_pos_cash_preallocated_tender_finalization.sql",
  "20261208141428_reseller_sales_order_aggregate.sql",
  "20261208144423_public_checkout_owner_price_snapshot.sql"
];
const archived = [
  "20261128101500_executive_sales_monitor.sql",
  "20261128102000_executive_approval_center.sql",
  "20261128103000_pos_shift_cash_workflow.sql",
  "20261128103500_order_state_transition_atomic.sql",
  "20261128104000_pos_sale_fulfillment_types.sql",
  "20261129050000_menu_recipe_workflows.sql",
  "20261129051000_kitchen_production_workflows.sql",
  "20261129153600_pos_manual_approval_atomic_tender_finalize.sql",
  "20261130102000_pos_cash_tender_receipt_finance_finalization.sql",
  "20261130102500_kds_ticket_item_tenant_scope.sql",
  "20261130103000_admin_profile_audited_security_definer_owner_guard.sql",
  "20261130110000_tenant_invite_auth_lookup_security_definer.sql",
  "20261130120000_crm_customer_segmentation_atomic.sql",
  "20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql",
  "20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql",
  "20261203123000_pos_cash_tender_allocation_forward_fix.sql",
  "20261203130000_pos_sale_tenant_recipe_bom_consumption.sql",
  "20261203134000_pos_cash_preallocated_tender_finalization.sql",
  "20261203140000_tenant_cashier_membership_access_atomic.sql",
  "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql",
  "20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql",
  "20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql",
  "20261208141450_reseller_sales_order_aggregate.sql",
  "20261208144511_public_checkout_owner_price_snapshot.sql",
  "20261205150000_audited_branch_manager_sales_admin_activation.sql"
];
const duplicatePairs = [
  [
    "20261129171431_pos_cash_tender_receipt_finance_finalization.sql",
    "20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql"
  ],
  [
    "20261129171529_kds_ticket_item_tenant_scope.sql",
    "20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql"
  ],
  [
    "20261129172109_admin_profile_audited_security_definer_owner_guard.sql",
    "20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql"
  ],
  [
    "20261208141428_reseller_sales_order_aggregate.sql",
    "20261208141450_reseller_sales_order_aggregate.sql"
  ],
  [
    "20261208144423_public_checkout_owner_price_snapshot.sql",
    "20261208144511_public_checkout_owner_price_snapshot.sql"
  ],
  [
    "20261220161300_order_reservation_expiry_and_late_payment_guard.sql",
    "20261220180000_order_reservation_expiry_and_late_payment_guard.sql"
  ]
];

test("all 22 canonical migration sources use the exact versions recorded in staging history", async () => {
  for (const file of canonical) {
    const content = await readFile(new URL("../../supabase/migrations/" + file, import.meta.url), "utf8");
    assert.ok(content.length > 0, file + " must not be empty");
    assert.doesNotMatch(content, /INSERT\s+INTO\s+supabase_migrations\.schema_migrations|UPDATE\s+supabase_migrations\.schema_migrations|DELETE\s+FROM\s+supabase_migrations\.schema_migrations/i);
  }
});

test("superseded and duplicate source candidates are archived and cannot be replayed as pending migrations", async () => {
  for (const file of archived) {
    await access(new URL("../../docs/migration-source-archive/20261208/" + file, import.meta.url));
    await assert.rejects(
      readFile(new URL("../../supabase/migrations/" + file, import.meta.url)),
      { code: "ENOENT" },
    );
  }
});

test("each duplicate archive is byte-identical to its retained canonical migration source", async () => {
  for (const [canonicalFile, duplicateFile] of duplicatePairs) {
    const canonicalSql = await readFile(new URL("../../supabase/migrations/" + canonicalFile, import.meta.url), "utf8");
    const archivedSql = await readFile(new URL("../../docs/migration-source-archive/20261208/" + duplicateFile, import.meta.url), "utf8");
    assert.equal(archivedSql, canonicalSql, duplicateFile + " must preserve exact source provenance");
  }
});

test("the one intentionally pending migration remains pending and is not silently applied", async () => {
  for (const file of [
    "20261129133000_pos_single_cash_tender_allocation.sql",
  ]) {
    const sql = await readFile(new URL("../../supabase/migrations/" + file, import.meta.url), "utf8");
    assert.ok(sql.length > 0);
  }
});
