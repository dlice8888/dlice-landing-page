import {
  hasTenantScopedHeadOfficePermission,
  isPlatformOwnerIdentity,
  isTenantSensitiveAction,
  shouldBlockTenantSensitiveAction,
  resolveTenantScopedBranchIds,
  resolveTenantScopedPermissions,
  resolveTenantPermissionsForTenant,
} from "./tenant-permissions.ts";

Deno.test("Head Office permission requires an active membership and assignment in the target tenant", () => {
  const allowed = hasTenantScopedHeadOfficePermission(
    [{ tenant_id: "tenant-a", status: "active", permissions: ["inventory"] }],
    [{ tenant_id: "tenant-a", is_head_office: true, default_permissions: ["inventory"] }],
    "tenant-a",
    "inventory",
  );
  if (!allowed) throw new Error("Expected matching tenant membership and Head Office assignment to grant access");

  const crossTenantAssignment = hasTenantScopedHeadOfficePermission(
    [{ tenant_id: "tenant-a", status: "active", permissions: ["inventory"] }],
    [{ tenant_id: "tenant-b", is_head_office: true, default_permissions: ["inventory"] }],
    "tenant-a",
    "inventory",
  );
  if (crossTenantAssignment) throw new Error("A Head Office assignment in another tenant must not grant access");
});

Deno.test("inactive membership or non-Head Office assignment cannot approve tenant transfers", () => {
  const inactiveMember = hasTenantScopedHeadOfficePermission(
    [{ tenant_id: "tenant-a", status: "inactive", permissions: ["inventory"] }],
    [{ tenant_id: "tenant-a", is_head_office: true, default_permissions: ["inventory"] }],
    "tenant-a",
    "inventory",
  );
  const nonHeadOffice = hasTenantScopedHeadOfficePermission(
    [{ tenant_id: "tenant-a", status: "active", permissions: ["inventory"] }],
    [{ tenant_id: "tenant-a", is_head_office: false, default_permissions: ["inventory"] }],
    "tenant-a",
    "inventory",
  );
  if (inactiveMember || nonHeadOffice) throw new Error("Approval must require active membership and a Head Office assignment");
});

Deno.test("tenant grants are intersected, never unioned across tenants", () => {
  const permissions = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "active", permissions: ["orders", "inventory", "pos"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["orders", "reports"] },
  ]);
  if (permissions.join(",") !== "orders") {
    throw new Error(`Expected only shared grant 'orders', got: ${permissions.join(",")}`);
  }
});

Deno.test("explicit tenant permission resolution ignores grants from other tenants", () => {
  const permissions = resolveTenantPermissionsForTenant(
    [
      { tenant_id: "tenant-a", status: "active", permissions: ["orders", "inventory"] },
      { tenant_id: "tenant-b", status: "active", permissions: ["orders", "reports", "finance"] },
    ],
    "tenant-a",
  );
  if (permissions.join(",") !== "inventory,orders") {
    throw new Error(`Expected tenant-a grants only, got: ${permissions.join(",")}`);
  }
});

Deno.test("explicit tenant permission resolution intersects duplicate active memberships", () => {
  const permissions = resolveTenantPermissionsForTenant(
    [
      { tenant_id: "tenant-a", status: "active", permissions: ["orders", "inventory"] },
      { tenant_id: "tenant-a", status: "active", permissions: ["orders", "reports"] },
      { tenant_id: "tenant-b", status: "active", permissions: ["finance"] },
    ],
    "tenant-a",
  );
  if (permissions.join(",") !== "orders") {
    throw new Error(`Expected the tenant-a intersection, got: ${permissions.join(",")}`);
  }
});

Deno.test("explicit tenant permission resolution fails closed for missing, inactive, or blank tenant context", () => {
  const memberships = [
    { tenant_id: "tenant-a", status: "inactive", permissions: ["*"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["orders"] },
  ];
  if (resolveTenantPermissionsForTenant(memberships, "tenant-a").length !== 0) {
    throw new Error("Inactive membership must not grant tenant-a permissions");
  }
  if (resolveTenantPermissionsForTenant(memberships, "tenant-c").length !== 0) {
    throw new Error("Missing tenant membership must return no permissions");
  }
  if (resolveTenantPermissionsForTenant(memberships, " ").length !== 0) {
    throw new Error("Blank tenant context must fail closed");
  }
});

Deno.test("global-profile-only grants are not accepted without memberships", () => {
  const permissions = resolveTenantScopedPermissions([]);
  if (permissions.length !== 0) {
    throw new Error("Expected no permissions without an active tenant membership");
  }
});

Deno.test("malformed or missing membership permissions fail closed", () => {
  const permissions = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "active", permissions: ["inventory"] },
    { tenant_id: "tenant-b", status: "active", permissions: null },
  ]);
  if (permissions.length !== 0) {
    throw new Error("Expected empty permissions when one membership has no explicit grants");
  }
});

Deno.test("wildcard in one membership does not widen another membership", () => {
  const permissions = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "active", permissions: ["*"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["orders"] },
  ]);
  if (permissions.join(",") !== "orders") {
    throw new Error(`Expected only 'orders', got: ${permissions.join(",")}`);
  }
});

Deno.test("wildcard-only memberships never become global permissions in the legacy unscoped resolver", () => {
  const multipleWildcardMemberships = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "active", permissions: ["*"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["*"] },
  ]);
  const singleWildcardMembership = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "active", permissions: ["*"] },
  ]);
  if (multipleWildcardMemberships.length !== 0 || singleWildcardMembership.length !== 0) {
    throw new Error("Wildcard-only memberships must fail closed without explicit tenant context");
  }
});

Deno.test("explicit tenant resolver retains wildcard only inside its requested tenant", () => {
  const permissions = resolveTenantPermissionsForTenant([
    { tenant_id: "tenant-a", status: "active", permissions: ["*"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["orders"] },
  ], "tenant-a");
  if (permissions.join(",") !== "*") {
    throw new Error("An explicit tenant-scoped wildcard must remain scoped to the requested tenant");
  }
});

Deno.test("inactive memberships cannot contribute permissions", () => {
  const permissions = resolveTenantScopedPermissions([
    { tenant_id: "tenant-a", status: "inactive", permissions: ["*"] },
    { tenant_id: "tenant-b", status: "active", permissions: ["orders"] },
  ]);
  if (permissions.join(",") !== "orders") {
    throw new Error(`Expected only active membership grants, got: ${permissions.join(",")}`);
  }
});

Deno.test("only individually scoped P01-P09 and PO acceptance actions are available before release", () => {
  const protectedActions = [
    "admin-list-orders",
    "admin-set-permissions",
    "erp-create-pos-sale",
    "erp-list-finance",
    "erp-accept-tenant-invite",
    "erp-stock-movement",
    "erp-save-inventory",
    "erp-create-purchase-order",
    "erp-receive-purchase-order",
  ];
  if (protectedActions.some((action) => !isTenantSensitiveAction(action))) {
    throw new Error("Uncertified admin/ERP routes must remain tenant-sensitive");
  }
  const scopedAcceptanceActions = [
    "erp-list-tenant-memberships",
    "erp-list-branches",
    "erp-list-inventory",
    "erp-list-shifts",
    "erp-list-assignments",
    "erp-create-stock-transfer",
    "erp-create-purchase-requisition",
    "erp-transition-purchase-requisition",
    "erp-list-purchase-orders",
    "erp-list-purchase-order-approval-policies",
    "erp-create-purchase-order-approval-policy",
    "erp-approve-purchase-order-approval-policy",
    "erp-update-purchase-order",
  ];
  if (scopedAcceptanceActions.some((action) => isTenantSensitiveAction(action))) {
    throw new Error("Only certified P01-P09 and PO acceptance actions may pass the pre-release gate");
  }
  const exemptActions = ["admin-login", "admin-session-info", "track-order"];
  if (exemptActions.some((action) => isTenantSensitiveAction(action))) {
    throw new Error("Authentication bootstrap, session introspection and customer tracking are not admin/ERP routes");
  }
});

Deno.test("tenant owners receive only their own tenant branches", () => {
  const ids = resolveTenantScopedBranchIds(
    [
      { tenant_id: "tenant-a", role: "tenant_owner", status: "active" },
      { tenant_id: "tenant-b", role: "member", status: "active" },
    ],
    [{ branch_id: "branch-b-1" }],
    [
      { id: "branch-a-1", tenant_id: "tenant-a" },
      { id: "branch-a-2", tenant_id: "tenant-a" },
      { id: "branch-b-1", tenant_id: "tenant-b" },
      { id: "branch-c-1", tenant_id: "tenant-c" },
    ],
  );
  if (ids.join(",") !== "branch-a-1,branch-a-2,branch-b-1") {
    throw new Error(`Unexpected tenant branch scope: ${ids.join(",")}`);
  }
});

Deno.test("ordinary tenant members receive only explicitly assigned branches inside active tenants", () => {
  const ids = resolveTenantScopedBranchIds(
    [
      { tenant_id: "tenant-a", role: "member", status: "active" },
      { tenant_id: "tenant-b", role: "member", status: "inactive" },
    ],
    [
      { branch_id: "branch-a-1" },
      { branch_id: "branch-b-1" },
      { branch_id: "branch-c-1" },
    ],
    [
      { id: "branch-a-1", tenant_id: "tenant-a" },
      { id: "branch-b-1", tenant_id: "tenant-b" },
      { id: "branch-c-1", tenant_id: "tenant-c" },
      { id: "branch-a-2", tenant_id: "tenant-a" },
    ],
  );
  if (ids.join(",") !== "branch-a-1") {
    throw new Error(`Cross-tenant or unassigned branch leaked: ${ids.join(",")}`);
  }
});

Deno.test("missing tenant membership or malformed branch scope fails closed", () => {
  const ids = resolveTenantScopedBranchIds(
    [{ tenant_id: "tenant-a", role: "member", status: "inactive" }],
    [{ branch_id: "branch-a-1" }],
    [{ id: "branch-a-1", tenant_id: "tenant-a" }],
  );
  if (ids.length !== 0) throw new Error("Inactive membership must produce an empty branch scope");
});

Deno.test("Platform Owner bypass requires active owner profile, exact UUID allowlist, and boolean app_metadata claim", () => {
  const valid = { userId: "owner-1", profileRole: "owner", profileIsActive: true, appMetadata: { platform_owner: true }, allowlistedUserIds: new Set(["owner-1"]) };
  if (!isPlatformOwnerIdentity(valid)) throw new Error("Expected a fully verified Platform Owner identity");
  const denied = [
    { ...valid, profileRole: "sales_admin" },
    { ...valid, profileIsActive: false },
    { ...valid, allowlistedUserIds: new Set(["another-user"]) },
    { ...valid, appMetadata: { platform_owner: false } },
    { ...valid, appMetadata: { platform_owner: "true" } },
    { ...valid, appMetadata: {} },
  ];
  if (denied.some((identity) => isPlatformOwnerIdentity(identity))) throw new Error("A missing or invalid Owner trust condition must fail closed");
});


Deno.test("Platform Owner allowlist accepts both readonly arrays and readonly sets", () => {
  const base = { userId: "owner-1", profileRole: "owner", profileIsActive: true, appMetadata: { platform_owner: true } };
  const arrayAllowed = isPlatformOwnerIdentity({ ...base, allowlistedUserIds: ["owner-1"] as const });
  const setAllowed = isPlatformOwnerIdentity({ ...base, allowlistedUserIds: new Set<string>(["owner-1"]) as ReadonlySet<string> });
  const arrayDenied = isPlatformOwnerIdentity({ ...base, allowlistedUserIds: ["owner-2"] as const });
  if (!arrayAllowed || !setAllowed || arrayDenied) {
    throw new Error("Readonly allowlist inputs must preserve exact-match semantics");
  }
});


Deno.test("global tenant release never bypasses per-action tenant-scope certification", () => {
  const uncertifiedActions = [
    "admin-list-products",
    "admin-save-product",
    "admin-list-orders",
    "erp-create-pos-sale",
    "erp-list-fiscal-periods",
    "erp-list-audit-logs",
    "erp-hr-list-employees",
    "erp-franchise-list-agreements",
    "erp-bi-list-snapshots",
  ];
  if (uncertifiedActions.some((action) => !shouldBlockTenantSensitiveAction(action, false))) {
    throw new Error("Uncertified admin/ERP actions must remain blocked for tenant users");
  }
  if (uncertifiedActions.some((action) => shouldBlockTenantSensitiveAction(action, true))) {
    throw new Error("A verified Platform Owner must retain the controlled bypass");
  }

  const certifiedAcceptanceActions = [
    "erp-list-tenant-memberships",
    "erp-list-branches",
    "erp-list-inventory",
    "erp-list-assignments",
    "erp-create-stock-transfer",
    "erp-create-purchase-requisition",
    "erp-transition-purchase-requisition",
    "erp-list-purchase-orders",
    "erp-list-purchase-order-approval-policies",
    "erp-create-purchase-order-approval-policy",
    "erp-approve-purchase-order-approval-policy",
    "erp-update-purchase-order",
    "admin-login",
    "admin-session-info",
  ];
  if (certifiedAcceptanceActions.some((action) => shouldBlockTenantSensitiveAction(action, false))) {
    throw new Error("The narrow acceptance and authentication surface must remain available");
  }
});
