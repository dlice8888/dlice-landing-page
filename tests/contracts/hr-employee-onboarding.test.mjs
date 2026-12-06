import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge=readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8");
const erp=readFileSync(new URL("../../erp.html",import.meta.url),"utf8");
const migration=readFileSync(new URL("../../supabase/migrations/20261206070554_hr_employee_onboarding_atomic.sql",import.meta.url),"utf8");
const lifecycle=readFileSync(new URL("../../docs/implementation/sql/HR_EMPLOYEE_LIFECYCLE_EXTENSION_DRAFT.sql",import.meta.url),"utf8");
const hrMigration=readFileSync(new URL("../../supabase/migrations/20261128030011_20261126192458_hr_workforce_payroll_finance.sql",import.meta.url),"utf8");

test("new employee onboarding is registered behind the Platform Owner HR gate and branch authorization",()=>{
 assert.match(edge,/"erp-hr-onboard-employee"/);
 assert.match(edge,/if \(hrActions\.has\(action\)\)/);
 assert.match(edge,/if \(!isPlatformOwner\) return fail\("Modul HR sementara dibatasi/);
 assert.match(edge,/actorCanAccessBranch\(branchId\)/);
 assert.match(edge,/admin\.auth\.admin\.createUser/);
 assert.match(edge,/admin\.rpc\("hr_onboard_employee_atomic"/);
});

test("onboarding creates a confirmed Auth identity without writing Auth metadata or accepting caller permissions",()=>{
 assert.match(edge,/email_confirm:true,\s*user_metadata:\{username,display_name:displayName,hr_onboarding_idempotency_key:idempotencyKey\}/);
 assert.match(edge,/checkNewPassword\(password,origin\)/);
 assert.ok(edge.includes(String.raw`const validEmail=/^[^@\s]+@[^@\s]+\.[^@\s]+$/`));
 const onboardStart=edge.indexOf('if (action === "erp-hr-onboard-employee")');
 const onboardEnd=edge.indexOf('if (action === "erp-hr-create-employee-record")',onboardStart);
 const onboardHandler=edge.slice(onboardStart,onboardEnd);
 assert.doesNotMatch(onboardHandler,/app_metadata|raw_app_meta_data/);
 assert.doesNotMatch(onboardHandler,/p_permissions/);
});

test("ambiguous RPC transport failures preserve the Auth identity and exact idempotency key for retry",()=>{
 assert.match(edge,/PostgreSQL SQLSTATE proves the RPC statement rolled back/);
 assert.match(edge,/admin\.auth\.admin\.deleteUser\(employeeUser\.id\)/);
 assert.match(edge,/hr_find_employee_auth_identity/);
 assert.match(edge,/dipertahankan untuk retry dengan idempotency key yang sama/);
});

test("database onboarding atomically creates profile, membership, assignment, employee, hire event and audit",()=>{
 for(const marker of [
  "insert into public.admin_profiles","insert into public.tenant_memberships",
  "insert into public.branch_assignments","insert into public.hr_employee_records",
  "insert into public.hr_employee_lifecycle_events","insert into public.admin_audit_logs",
 ]) assert.ok(migration.toLowerCase().includes(marker),marker);
 assert.match(migration,/p_actor_user_id=p_employee_user_id/);
 assert.match(migration,/raw_app_meta_data->'platform_owner'='true'::jsonb/);
 assert.match(migration,/email_confirmed_at is not null/);
 assert.match(migration,/raw_user_meta_data->>'hr_onboarding_idempotency_key'/);
 assert.match(migration,/hr_find_employee_auth_identity/);
 assert.match(migration,/v_position\.is_head_office/);
 assert.match(migration,/hr_onboard_idempotency_collision/i);
 assert.match(migration,/revoke all on function public\.hr_onboard_employee_atomic[\s\S]*from public,anon,authenticated/);
});

test("HR UI exposes a branch onboarding form and does not accept arbitrary permission lists",()=>{
 assert.match(erp,/id="hrOnboardEmployeeForm"/);
 assert.match(erp,/id="hrOnboardEmail"/);
 assert.match(erp,/id="hrOnboardPassword"/);
 assert.match(erp,/id="hrOnboardPosition"/);
 assert.match(erp,/erp-hr-onboard-employee/);
 assert.match(erp,/positions\.filter\(x=>!x\.is_head_office&&x\.code!=='owner'\)/);
});

test("hire and lifecycle transitions preserve separation of duties",()=>{
 assert.match(lifecycle,/INDEPENDENT_HR_EMPLOYEE_CREATOR_REQUIRED/);
 assert.match(lifecycle,/INDEPENDENT_HR_LIFECYCLE_ACTOR_REQUIRED/);
 assert.match(hrMigration,/EMPLOYEE_SELF_REQUEST_REQUIRED/);
 assert.match(hrMigration,/INDEPENDENT_LEAVE_REVIEW_REQUIRED/);
 assert.match(hrMigration,/LEAVE_COVERAGE_NOT_CONFIRMED/);
 assert.match(hrMigration,/ONLY_COVERAGE_EMPLOYEE_CAN_CONFIRM/);
 assert.match(lifecycle,/status='approved' for update/);
 assert.match(lifecycle,/INDEPENDENT_OFFBOARDING_APPROVER_REQUIRED/);
 assert.match(lifecycle,/HR_AUTH_PROFILE_MUST_BE_REACTIVATED_FIRST/);
 assert.match(lifecycle,/update public\.tenant_memberships set status='revoked'/);
 assert.doesNotMatch(lifecycle,/update public\.admin_profiles set is_active=false/);
});
