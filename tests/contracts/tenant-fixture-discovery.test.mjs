import test from "node:test";
import assert from "node:assert/strict";
import { resolveTenantFixtures } from "../fixtures/tenant-fixture-discovery.mjs";

const base = {
  userA: "user-a",
  userB: "user-b",
  membershipsA: [{ user_id: "user-a", tenant_id: "tenant-a", role: "branch_manager", status: "active", permissions: ["inventory"], admin_profiles: { role: "sales_admin" } }],
  membershipsB: [{ user_id: "user-b", tenant_id: "tenant-b", role: "branch_manager", status: "active", permissions: ["inventory"], admin_profiles: { role: "sales_admin" } }],
  branchesA: [{ id: "branch-a", code: "A", tenant_id: "tenant-a", status: "active" }],
  branchesB: [{ id: "branch-b", code: "B", tenant_id: "tenant-b", status: "active" }],
  branchCodeA: "A",
  branchCodeB: "B",
};

test("discovers two distinct active tenant and branch fixtures", () => {
  const result = resolveTenantFixtures(base);
  assert.equal(result.passed, true);
  assert.equal(result.tenantIdsDistinct, true);
  assert.equal(result.branchIdsDistinct, true);
  assert.equal(result.membershipAIsCorrect, true);
  assert.equal(result.membershipBIsCorrect, true);
});

test("fails closed when a user has a membership in the other tenant", () => {
  const result = resolveTenantFixtures({
    ...base,
    membershipsA: [...base.membershipsA, { user_id: "user-a", tenant_id: "tenant-b", role: "branch_manager", status: "active" }],
  });
  assert.equal(result.passed, false);
  assert.equal(result.membershipAIsCorrect, false);
});

test("fails closed for duplicate branch-code matches or inactive branches", () => {
  const duplicate = resolveTenantFixtures({
    ...base,
    branchesA: [...base.branchesA, { id: "branch-a2", code: "A", tenant_id: "tenant-a", status: "active" }],
  });
  assert.equal(duplicate.passed, false);
  const inactive = resolveTenantFixtures({
    ...base,
    branchesA: [{ ...base.branchesA[0], status: "inactive" }],
  });
  assert.equal(inactive.passed, false);
});
