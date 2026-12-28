import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const edge = await readFile(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");
const tenantPermissions = await readFile(new URL("../../supabase/functions/dlice-orders/tenant-permissions.ts", import.meta.url), "utf8");
const acceptance = tenantPermissions.match(/const TENANT_SCOPED_ACCEPTANCE_ACTIONS = new Set\(\[([\s\S]*?)\]\);/)?.[1] ?? "";
const migration = await readFile(new URL("../../supabase/migrations/20261203130729_tenant_cashier_membership_access_atomic.sql", import.meta.url), "utf8");
const verificationMigration = await readFile(new URL("../../supabase/migrations/20261221142819_cashier_access_invoker_auth_admin_confirmation.sql", import.meta.url), "utf8");
const pgTap = await readFile(new URL("../../supabase/tests/tenant_cashier_membership_access.test.sql", import.meta.url), "utf8");
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");
const workflow = await readFile(new URL("../../.github/workflows/dlice-master-staging-acceptance.yml", import.meta.url), "utf8");
const stagingScript = await readFile(new URL("../staging/cashier-access-positive.mjs", import.meta.url), "utf8");

const routeStart=edge.indexOf('if (action === "erp-set-tenant-cashier-access")');
const routeEnd=edge.indexOf('if (action === "erp-save-assignment")',routeStart);
const route=edge.slice(routeStart,routeEnd);

test("cashier membership transition remains blocked until individually tenant-certified",()=>{
  assert.ok(edge.includes("shouldBlockTenantSensitiveAction(action, isPlatformOwner)"));
 assert.match(tenantPermissions,/return !isPlatformOwner && isTenantSensitiveAction\(action\)/);
 assert.match(tenantPermissions,/return action\.startsWith\("admin-"\) \|\| action\.startsWith\("erp-"\)/);
 assert.doesNotMatch(acceptance,/"erp-set-tenant-cashier-access"/);
 assert.match(route,/if\s*\(!isOwner\)/);
 assert.match(route,/dlice_set_tenant_cashier_access_atomic/);
});

test("database transition requires confirmed Auth identity and active accepted membership",()=>{
 assert.match(migration,/confirmed_at/);
 assert.match(migration,/active_tenant_membership_required/);
 assert.match(migration,/platform_owner_required/);
});

test("database transition enforces exactly one active Cashier/POS assignment",()=>{
 assert.match(migration,/cashier_assignment_not_exclusive_or_invalid/);
 assert.match(migration,/job_code<>'cashier'/);
 assert.match(migration,/v_job_permissions is distinct from '\["pos"\]'::jsonb/);
});

test("membership and global profile permissions are atomically narrowed to POS",()=>{
 assert.match(migration,/role='cashier',permissions='\["pos"\]'::jsonb/);
 assert.match(migration,/dlice_update_admin_profile_role_audited/);
 assert.match(migration,/dlice_update_admin_permissions_audited/);
 assert.match(pgTap,/tenant membership permissions are restricted to POS/);
 assert.match(pgTap,/global profile permissions are restricted to POS/);
});

test("Owner UI exposes the cashier access action and avoids duplicate invites for already active members",()=>{
 assert.match(ui,/id="applyCashierAccess"/);
 assert.match(ui,/erp-set-tenant-cashier-access/);
 assert.match(ui,/tidak perlu diundang ulang/);
});

test("staging cashier acceptance is manual, confirmed, and restricted to the staging environment",()=>{
 assert.match(workflow,/workflow_dispatch/);
 assert.match(workflow,/confirm_staging_access_verification/);
 assert.match(workflow,/environment: staging/);
 assert.match(workflow,/refs\/heads\/staging/);
 assert.match(workflow,/STAGING_SUPABASE_SERVICE_ROLE_KEY/);
 assert.match(workflow,/STAGING_OWNER_USER_ID/);
 assert.match(workflow,/STAGING_CASHIER_USER_ID/);
 assert.match(workflow,/CONFIRM_STAGING_ACCESS_VERIFICATION/);
 assert.doesNotMatch(workflow,/historical-cash-tender-backfill/);
 assert.match(stagingScript,/tokenForExistingUser/);
 assert.match(stagingScript,/admin-list-staff/);
 assert.match(stagingScript,/same_tenant_unassigned/);
 assert.doesNotMatch(stagingScript,/QA-DLICE-A|QA-TENANT-B|DLC-B001|erp-save-assignment|deactivate_assignment|activate_cashier_assignment/);
 assert.match(stagingScript,/STAGING_CASHIER_USER_ID/);
 assert.match(stagingScript,/STAGING_OWNER_USER_ID/);
 assert.doesNotMatch(workflow,/historical-cash-tender-backfill/);
});

test("Owner Cashier attestation precedes read-only verification and POS E6 remains separately mutation-gated", async () => {
 const attestation = await readFile(new URL("../staging/owner-cashier-access-attestation.mjs", import.meta.url), "utf8");
 assert.match(workflow,/owner-cashier-access-attestation:[\s\S]*?inputs\.confirm_cashier_access_attestation == true[\s\S]*?inputs\.confirm_staging_mutations == true[\s\S]*?migration-reconciliation\.outputs\.e6_ready == 'true'/);
 assert.match(workflow,/cashier-access-verification:[\s\S]*?needs:[\s\S]*?- owner-cashier-access-attestation[\s\S]*?needs\.owner-cashier-access-attestation\.result == 'success'/);
 const posE6 = workflow.slice(workflow.indexOf("  cashier-pos-e6:"), workflow.indexOf("  procurement-positive-e2e:"));
 assert.match(posE6,/inputs\.confirm_staging_pos_mutations == true/);
 assert.match(posE6,/inputs\.confirm_staging_mutations == true/);
 assert.doesNotMatch(posE6,/Record Platform Owner Cashier\/POS access approval/);
 assert.match(attestation,/CONFIRM_STAGING_MUTATIONS/);
 assert.match(attestation,/cashier-owner-attestation-evidence\.json/);
 assert.match(attestation,/verified,true/);
});

test("idempotent Owner Cashier re-attestation writes a verification-only audit event",()=>{
 assert.match(verificationMigration,/tenant_membership_cashier_access_verified/);
 assert.match(verificationMigration,/verification_only',true/);
 assert.match(verificationMigration,/'verified',true/);
 assert.match(pgTap,/idempotent Owner re-attestation writes a distinct verification audit event/);
 assert.match(pgTap,/verification event records the already-correct state without claiming a permission change/);
});
