import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const migration = readFileSync(new URL("../../supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql", import.meta.url), "utf8");
const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const ui = readFileSync(new URL("../../erp.html", import.meta.url), "utf8");
const tenantPermissions = readFileSync(new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url), "utf8");
const ownerAssignmentMigration = readFileSync(new URL("../../supabase/migrations/20261130121102_harden_owner_branch_assignment_json_boolean.sql", import.meta.url), "utf8");
const cashTenderMigration = readFileSync(new URL("../../supabase/migrations/20261130121103_pos_cash_tender_single_atomic_finalize.sql", import.meta.url), "utf8");
const initialCashTenderMigration = readFileSync(new URL("../../supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql", import.meta.url), "utf8");

function functionBody(name) {
  const start = migration.indexOf(`CREATE OR REPLACE FUNCTION public.${name}`);
  assert.notEqual(start, -1, `missing function ${name}`);
  const end = migration.indexOf("$function$;", start);
  assert.notEqual(end, -1, `unterminated function ${name}`);
  return migration.slice(start, end + "$function$;".length);
}

test("Standard and Reseller POS checkout share the HQ manual payment policy", () => {
  const create = functionBody("pos_create_order_with_fulfillment_atomic");
  const submit = functionBody("pos_submit_manual_payment_atomic");
  const tender = functionBody("pos_record_tender_atomic");
  const reconcile = functionBody("pos_reconcile_settlement_atomic");
  assert.match(create, /p_payment_method not in \('cash','bank_transfer','qris'\)/);
  assert.doesNotMatch(create, /POS_MANUAL_PAYMENT_RESELLER_ONLY|v_account_type/);
  assert.doesNotMatch(submit, /POS_MANUAL_PAYMENT_RESELLER_ONLY|v_account_type/);
  assert.doesNotMatch(tender, /POS_MANUAL_PAYMENT_RESELLER_ONLY|v_account_type/);
  assert.doesNotMatch(reconcile, /POS_MANUAL_SETTLEMENT_RESELLER_ONLY|v_account_type/);
  for (const body of [create, submit, tender, reconcile]) {
    assert.match(body, /POS_SERVICE_ROLE_REQUIRED/);
  }
  assert.match(submit, /POS_MANUAL_PAYMENT_PROOF_SCOPE_INVALID/);
  assert.match(submit, /POS_MANUAL_PAYMENT_AMOUNT_MISMATCH/);
  assert.match(tender, /POS_MANUAL_PAYMENT_APPROVAL_INVALID/);
  assert.match(reconcile, /POS_SETTLEMENT_SALE_AMOUNT_OR_METHOD_OR_TENANT_MISMATCH/);
  assert.match(reconcile, /for update of s for share of b/);
});

test("cash tender is allocated exactly once throughout the four-migration sequence", () => {
  assert.doesNotMatch(initialCashTenderMigration, /insert\\s+into\\s+public\\.pos_sale_tenders/i);
  assert.match(initialCashTenderMigration, /pos_record_tender_atomic/);
  assert.match(initialCashTenderMigration, /expected_cash_idr=expected_cash_idr\\s*\\+/);
  assert.doesNotMatch(cashTenderMigration, /insert\\s+into\\s+public\\.pos_sale_tenders/i);
  assert.match(cashTenderMigration, /pos_record_tender_atomic/);
});

test("HQ payment instructions must be active global bank or QRIS configuration", () => {
  const trigger = functionBody("enforce_pos_tenant_payment_policy");
  assert.match(trigger, /new\.payment_method not in \('cash','bank_transfer','qris'\)/);
  assert.match(trigger, /POS_HQ_BANK_TRANSFER_NOT_CONFIGURED/);
  assert.match(trigger, /POS_HQ_QRIS_NOT_CONFIGURED/);
  assert.match(trigger, /payment_settings/);
  assert.match(trigger, /dlice-payment-assets/);
  assert.doesNotMatch(trigger, /midtrans|reseller/i);
});

test("Platform Owner and head-office Finance can approve cross-tenant, with self-approval blocked", () => {
  const decide = functionBody("pos_decide_manual_payment_atomic");
  const reconcile = functionBody("pos_reconcile_settlement_atomic");
  for (const body of [decide, reconcile]) {
    assert.match(body, /raw_app_meta_data->'platform_owner'='true'::jsonb/);
    assert.match(body, /jp\.is_head_office is true/);
    assert.match(body, /jp\.is_active is true/);
    assert.match(body, /jp\.default_permissions @> '\["finance"\]'::jsonb/);
    assert.match(body, /ap\.permissions \? 'finance'/);
    assert.match(body, /ba\.starts_on<=current_date/);
    assert.match(body, /ba\.ends_on is null or ba\.ends_on>=current_date/);
  }
  assert.match(decide, /POS_MANUAL_PAYMENT_SELF_APPROVAL_DENIED/);
  assert.match(decide, /POS_MANUAL_PAYMENT_ALREADY_DECIDED/);
  assert.match(decide, /pos_record_tender_atomic/);
  assert.match(decide, /POS_MANUAL_PAYMENT_APPROVAL_FINALIZATION_FAILED/);
  assert.match(edge, /hasHQPermission\("finance"\)/);
  assert.match(edge, /job_positions\(is_head_office,is_active,default_permissions\)/);
  assert.match(edge, /job_positions\?\.is_active === true/);
  assert.match(edge, /\.lte\("starts_on", todayDate\(\)\)/);
  assert.match(edge, /ends_on\.is\.null,ends_on\.gte/);
  assert.match(edge, /if\(!isPlatformOwner&&!hqFinance\)return fail\("Hanya Platform Owner atau HQ Finance aktif/);
  assert.doesNotMatch(decide, /branchAccess|hasPerm\("finance"\)/);
  assert.doesNotMatch(decide, /executive_approval_actor_role/);
  assert.doesNotMatch(reconcile, /tenant_memberships/);
});

test("new Midtrans POS intent and Snap RPCs are removed while historic event evidence is retained", () => {
  assert.match(migration, /drop function public\.pos_create_payment_intent_atomic/);
  assert.match(migration, /drop function public\.pos_attach_midtrans_snap_atomic/);
  assert.doesNotMatch(migration, /drop table[^;]*(pos_payment_intents|pos_provider_events)/i);
  assert.doesNotMatch(migration, /drop function public\.pos_apply_provider_event_atomic/);
  const reconcile = functionBody("pos_reconcile_settlement_atomic");
  assert.match(reconcile, /v_settlement\.payment_method='midtrans'/);
  assert.match(reconcile, /POS_SETTLEMENT_SALE_HAS_NO_VERIFIED_MIDTRANS_EVENT/);
});

test("HQ job-position assignment mutation requires active Owner with JSON boolean metadata", () => {
  assert.match(ownerAssignmentMigration, /ap\.is_active IS TRUE/);
  assert.match(ownerAssignmentMigration, /raw_app_meta_data->'platform_owner' = 'true'::jsonb/);
  assert.doesNotMatch(ownerAssignmentMigration, /raw_app_meta_data->>'platform_owner'/);
  assert.match(ownerAssignmentMigration, /auth\.jwt\(\).*service_role/s);
  assert.match(ownerAssignmentMigration, /REVOKE ALL ON FUNCTION public\.dlice_save_branch_assignment_audited/);
  assert.match(ownerAssignmentMigration, /GRANT EXECUTE ON FUNCTION public\.dlice_save_branch_assignment_audited.*TO service_role/s);
});

test("Global POS proof review is restricted to Platform Owner or active HQ Finance", () => {
  const listStart = edge.indexOf('if (action === "erp-list-pos-manual-payments")');
  const decideStart = edge.indexOf('if (action === "erp-decide-pos-manual-payment")');
  assert.ok(listStart > 0 && decideStart > listStart);
  const list = edge.slice(listStart, decideStart);
  const decideEnd = edge.indexOf('if (action === "erp-list-kitchen-tickets")', decideStart);
  const decide = edge.slice(decideStart, decideEnd);
  assert.match(list, /const hqFinance=await hasHQPermission\("finance"\)/);
  assert.match(list, /if\(!isPlatformOwner&&!hqFinance\)/);
  assert.doesNotMatch(list, /hasPerm\("finance"\)|branchIdsForActor|branchAccess/);
  assert.match(decide, /const hqFinance=await hasHQPermission\("finance"\)/);
  assert.match(decide, /if\(!isPlatformOwner&&!hqFinance\)/);
  assert.doesNotMatch(decide, /hasPerm\("finance"\)|branchAccess/);
  assert.match(edge, /admin_profiles.*select\("is_active,permissions"\)/s);
  assert.match(edge, /profile\.permissions\.includes\(permission\)/);
  const hqHelperStart = edge.indexOf("const hasHQPermission =");
  const hqHelperEnd = edge.indexOf("const hasHQPermissionForTenant", hqHelperStart);
  assert.doesNotMatch(edge.slice(hqHelperStart, hqHelperEnd), /profile\.permissions\.includes\("\*"\)/);
  assert.match(tenantPermissions, /"erp-list-pos-manual-payments"/);
  assert.match(tenantPermissions, /"erp-decide-pos-manual-payment"/);
  for (const action of ["erp-list-hq-finance-tenants", "erp-list-settlements", "erp-create-settlement", "erp-match-settlement"]) {
    assert.ok(tenantPermissions.includes('"'+action+'"'), action+" must use the explicit HQ gate");
    assert.ok(edge.includes('"'+action+'"'), action+" must be present in the Edge adapter");
  }
  assert.match(edge, /!HQ_GLOBAL_FINANCE_ACTIONS\.has\(action\)/);
});

test("HQ Finance POS settlement API and UI are tenant-scoped and call atomic POS reconciliation", () => {
  const tenantsStart = edge.indexOf('if (action === "erp-list-hq-finance-tenants")');
  const listStart = edge.indexOf('if (action === "erp-list-settlements")');
  const createStart = edge.indexOf('if (action === "erp-create-settlement")');
  const matchStart = edge.indexOf('if (action === "erp-match-settlement")');
  const nextAction = edge.indexOf('if (action === "erp-list-refunds")', matchStart);
  assert.ok(tenantsStart > 0 && listStart > tenantsStart && createStart > listStart && matchStart > createStart && nextAction > matchStart);
  const tenantList = edge.slice(tenantsStart, listStart);
  const list = edge.slice(listStart, createStart);
  const create = edge.slice(createStart, matchStart);
  const match = edge.slice(matchStart, nextAction);
  assert.match(tenantList, /hasFinanceHQ\(\)/);
  assert.match(tenantList, /from\("tenants"\).*account_type/);
  assert.match(list, /hasFinanceHQ\(\)/);
  assert.match(list, /select\("id,tenant_id,settlement_code/);
  assert.match(create, /tenantId=safeText\(body\.tenant_id/);
  assert.match(create, /p_tenant_id:tenantId/);
  assert.match(create, /rpc\("pos_create_settlement_atomic"/);
  assert.doesNotMatch(create, /from\("payment_settlements"\)\.insert/);
  assert.match(create, /received===null/);
  assert.match(create, /\["active","trial"\]/);
  assert.match(match, /select\("id,tenant_id,payment_method,status"\)/);
  assert.match(match, /p_tenant_id:settlement\.tenant_id/);
  assert.match(match, /rpc\("pos_reconcile_settlement_atomic"/);
  assert.doesNotMatch(match, /rpc\("erp_match_payment_settlement"/);
  assert.match(edge, /const hasFinanceHQ = async \(\): Promise<boolean> => hasHQPermission\("finance"\)/);
  assert.match(ui, /id="settlementTenant"/);
  assert.match(ui, /id="settlementReceived" type="number" min="0" step="1" required/);
  assert.match(ui, /call\('erp-list-hq-finance-tenants'\)/);
  assert.match(ui, /tenant_id:\$\('settlementTenant'\)\.value/);
  assert.match(ui, /pos_sale_id/);
});

test("cash tender is allocated once by the order finalizer, never by both sale and order RPCs", () => {
  const cashSale = cashTenderMigration.slice(
    cashTenderMigration.indexOf("CREATE OR REPLACE FUNCTION public.erp_create_pos_sale_idempotent"),
    cashTenderMigration.indexOf("$function$;", cashTenderMigration.indexOf("CREATE OR REPLACE FUNCTION public.erp_create_pos_sale_idempotent")) + "$function$;".length,
  );
  const order = functionBody("pos_create_order_with_fulfillment_atomic");
  assert.doesNotMatch(cashSale, /insert into public\.pos_sale_tenders/i);
  assert.match(cashSale, /expected_cash_idr/);
  assert.match(order, /pos_record_tender_atomic/);
  assert.match(order, /p_payment_method='cash'/);
});

test("HQ settlement creation is atomic, tenant-bound, net-calculated and audited", () => {
  const create = functionBody("pos_create_settlement_atomic");
  assert.match(create, /POS_SERVICE_ROLE_REQUIRED/);
  assert.match(create, /p_payment_method NOT IN \('bank_transfer','qris'\)/);
  assert.match(create, /p_gross_amount_idr-p_fee_amount_idr/);
  assert.match(create, /p_received_amount_idr IS NULL/);
  assert.match(create, /POS_SETTLEMENT_HQ_AUTHORITY_REQUIRED/);
  assert.match(create, /ap\.permissions \? 'finance'/);
  assert.match(create, /ba\.starts_on<=current_date/);
  assert.match(create, /hq_pos_settlement_created/);
  assert.match(create, /payment_settlements\(/);
});
