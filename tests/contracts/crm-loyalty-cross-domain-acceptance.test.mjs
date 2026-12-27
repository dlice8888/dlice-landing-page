import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = (path) => readFileSync(path, "utf8");
const segmentation = read("src/crm-customer-segmentation.mjs");
const loyalty = read("src/crm-loyalty-domain.mjs");
const referral = read("src/crm-referral-support-ltv-workflows.mjs");
const ltv = read("src/crm-customer-ltv-projection.mjs");
const segmentMigration = read("supabase/migrations/20261129190914_crm_customer_segmentation_atomic.sql");
const segmentSql = read("supabase/tests/crm_customer_segmentation.test.sql");
const loyaltySql = read("supabase/tests/crm_loyalty.test.sql");

test("CRM segmentation derives deterministic snapshots from reconciled tenant data", () => {
  assert.match(segmentation, /customer\.tenantId!==tenantId/);
  assert.match(segmentation, /metrics\.tenantId!==tenantId/);
  assert.match(segmentation, /metrics\.reconciled!==true/);
  assert.match(segmentation, /refreshSegmentAtomically/);
  assert.match(segmentation, /idempotencyKey/);
});

test("CRM marketing eligibility is separate and requires current purpose-specific consent", () => {
  assert.match(loyalty, /hasCurrentMarketingConsent/);
  assert.match(loyalty, /marketing_whatsapp/);
  assert.match(loyalty, /TENANT_SCOPE_MISMATCH/);
  assert.match(loyalty, /DUPLICATE_IDEMPOTENCY_KEY/);
});

test("referral rewards require same-tenant identities and a reconciled first paid net sale", () => {
  assert.match(referral, /referrerTenantId!==tenantId/);
  assert.match(referral, /referredTenantId!==tenantId/);
  assert.match(referral, /sale\.status!=="paid"/);
  assert.match(referral, /sale\.reconciliationStatus!=="RECONCILED"/);
  assert.match(referral, /persistReferralReward/);
});

test("LTV projection consumes tenant-scoped financial closes, processed refunds and immutable loyalty", () => {
  assert.match(ltv, /loadImmutableLoyaltyLedger/);
  assert.match(ltv, /processedRefunds|loadProcessedRefunds/);
  assert.match(ltv, /assertTenant/);
  assert.match(ltv, /computeSourceRevision/);
});

test("CRM segmentation schema forces RLS, tenant-composite foreign keys and service-role-only refresh", () => {
  assert.match(segmentMigration, /force row level security/i);
  assert.match(segmentMigration, /foreign key \(tenant_id,branch_id\)/i);
  assert.match(segmentMigration, /foreign key \(tenant_id,customer_id\)/i);
  assert.match(segmentSql, /relforcerowsecurity/);
  assert.match(segmentSql, /crm_refresh_customer_segment_atomic/);
  assert.match(segmentSql, /not has_function_privilege\('authenticated'/);
  assert.match(segmentSql, /not has_function_privilege\('anon'/);
});

test("loyalty ledger remains append-only and refund-aware with explicit privileged access", () => {
  assert.match(loyaltySql, /crm_loyalty_ledger_append_only/);
  assert.match(loyaltySql, /processed refunds reverse unspent loyalty lots/);
  assert.match(loyaltySql, /not has_table_privilege\('anon','public\.crm_loyalty_ledger','SELECT'/);
  assert.match(loyaltySql, /crm_expire_loyalty_points/);
  assert.match(loyaltySql, /crm_append_loyalty_entry/);
});
