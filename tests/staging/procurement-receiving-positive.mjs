#!/usr/bin/env node
/**
 * Manual positive-path staging E2E for PO -> approval -> receipt -> stock ledger.
 * It writes only to the active branch assigned to STAGING_BRANCH_MANAGER and
 * an active QA flour item already present in that branch inventory.
 * Records are retained for audit and carry an AUTOMATED QA note; never point
 * these variables at production.
 */
import assert from "node:assert/strict";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { revokeLocalSession, tokenForExistingUser } from "../runtime/staging-passwordless-auth.mjs";

const required = [
  "STAGING_SUPABASE_URL",
  "STAGING_SUPABASE_PUBLIC_KEY",
  "STAGING_SUPABASE_SERVICE_ROLE_KEY",
  "STAGING_OWNER_USER_ID",
  "STAGING_BRANCH_MANAGER_USER_ID",
  "STAGING_FINANCE_USER_ID",
  "STAGING_QA_FINANCE_CONTROLLER_EMAIL",
  "STAGING_QA_FINANCE_CONTROLLER_PASSWORD",
];
const missing = required.filter((key) => !process.env[key]);
if (missing.length) {
  console.error("BLOCKED: missing required staging variables:", missing.join(", "));
  process.exit(2);
}

const base = process.env.STAGING_SUPABASE_URL.replace(/\/$/, "");
const edge = new URL(`${base}/functions/v1/dlice-orders`);
const expected = "https://higoadrzxnhzbbwhdbmh.supabase.co";
if (base !== expected || edge.origin !== expected || edge.pathname !== "/functions/v1/dlice-orders") {
  console.error("REFUSED: positive-path test is restricted to the known D'Lice staging project.");
  process.exit(2);
}

let branchId = "";
let tenantId = "";
let inventoryItemId = "";
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY;
const quantity = 7;
const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
const receiptNumber = `QA-RCV-${suffix}`;
const note = `AUTOMATED QA E2E; procurement receiving; ${suffix}`;
const anon = process.env.STAGING_SUPABASE_PUBLIC_KEY;

async function readRows(table, filters) {
  const url = new URL(`${base}/rest/v1/${table}`);
  for (const [key, value] of Object.entries(filters)) url.searchParams.set(key, String(value));
  const response = await fetch(url, {
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      accept: "application/json",
    },
  });
  const rows = await response.json().catch(() => null);
  if (!response.ok || !Array.isArray(rows)) {
    throw new Error(`STAGING_AUTH_BLOCKED: read-only identity preflight failed for ${table} (HTTP ${response.status}).`);
  }
  return rows;
}

async function resolveAssignedProcurementFixture() {
  const managerId = process.env.STAGING_BRANCH_MANAGER_USER_ID;
  const financeId = process.env.STAGING_FINANCE_USER_ID;
  const today = new Date().toISOString().slice(0, 10);
  const managerAssignments = await readRows("branch_assignments", {
    select: "branch_id,job_position_id,employment_status,starts_on,ends_on",
    user_id: `eq.${managerId}`,
    employment_status: "eq.active",
  });
  const activeManagerAssignments = managerAssignments.filter((row) =>
    row.starts_on <= today && (!row.ends_on || row.ends_on >= today)
  );
  const managerPositionIds = [...new Set(activeManagerAssignments.map((row) => row.job_position_id))];
  if (!managerPositionIds.length) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_BRANCH_MANAGER has no current active branch assignment.");
  }
  const managerPositions = await readRows("job_positions", {
    select: "id,code,is_active",
    id: `in.(${managerPositionIds.join(",")})`,
    is_active: "eq.true",
  });
  const branchManagerPositionIds = new Set(managerPositions.filter((row) => row.code === "branch_manager").map((row) => row.id));
  const managerMemberships = await readRows("tenant_memberships", {
    select: "tenant_id,role,permissions,status",
    user_id: `eq.${managerId}`,
    status: "eq.active",
  });
  const managerBranches = [...new Set(activeManagerAssignments
    .filter((row) => branchManagerPositionIds.has(row.job_position_id))
    .map((row) => row.branch_id))];
  const branches = managerBranches.length ? await readRows("branches", {
    select: "id,tenant_id,status",
    id: `in.(${managerBranches.join(",")})`,
    status: "eq.active",
  }) : [];
  const branch = branches.find((candidate) => managerMemberships.some((membership) =>
    membership.tenant_id === candidate.tenant_id &&
    membership.role === "branch_manager" &&
    Array.isArray(membership.permissions) &&
    membership.permissions.includes("procurement")
  ));
  if (!branch) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_BRANCH_MANAGER lacks an active Branch Manager membership, assigned active branch, or procurement permission in the same tenant.");
  }

  const financeAssignments = await readRows("branch_assignments", {
    select: "branch_id,job_position_id,employment_status,starts_on,ends_on,branches!inner(tenant_id,code,status)",
    user_id: `eq.${financeId}`,
    employment_status: "eq.active",
  });
  const activeFinanceAssignments = financeAssignments.filter((row) =>
    row.starts_on <= today && (!row.ends_on || row.ends_on >= today)
  );
  const financePositionIds = [...new Set(activeFinanceAssignments.map((row) => row.job_position_id))];
  if (!financePositionIds.length) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_FINANCE has no current active Finance Controller assignment.");
  }
  const financePositions = await readRows("job_positions", {
    select: "id,code,is_active,is_head_office,default_permissions",
    id: `in.(${financePositionIds.join(",")})`,
    is_active: "eq.true",
  });
  const financeControllerPositionIds = new Set(financePositions
    .filter((row) => row.code === "finance_controller" && row.is_head_office === true &&
      Array.isArray(row.default_permissions) && row.default_permissions.includes("finance"))
    .map((row) => row.id));
  const financeHqAssignments = activeFinanceAssignments.filter((row) =>
    financeControllerPositionIds.has(row.job_position_id) &&
    row.branches?.tenant_id === branch.tenant_id &&
    row.branches?.code === "DLC-HQ" &&
    row.branches?.status === "active"
  );
  if (financeHqAssignments.length !== 1) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_FINANCE must have exactly one active Finance Controller assignment at the active DLC-HQ branch of the procurement tenant.");
  }
  const financeMemberships = await readRows("tenant_memberships", {
    select: "tenant_id,role,permissions,status",
    user_id: `eq.${financeId}`,
    status: "eq.active",
  });
  if (!financeMemberships.some((membership) =>
    membership.tenant_id === branch.tenant_id &&
    membership.role === "finance" &&
    membership.status === "active" &&
    Array.isArray(membership.permissions) &&
    membership.permissions.includes("finance")
  )) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_FINANCE requires active Finance membership and permission in the procurement tenant.");
  }
  const financeProfiles = await readRows("admin_profiles", {
    select: "user_id,role,permissions,is_active",
    user_id: `eq.${financeId}`,
  });
  if (financeProfiles.length !== 1 || financeProfiles[0].role !== "branch_worker" ||
      financeProfiles[0].is_active !== true || !Array.isArray(financeProfiles[0].permissions) ||
      !financeProfiles[0].permissions.includes("finance")) {
    throw new Error("STAGING_AUTH_BLOCKED: STAGING_FINANCE profile must be an active branch_worker with Finance capability.");
  }

  const branchInventory = await readRows("branch_inventory", {
    select: "inventory_item_id",
    branch_id: `eq.${branch.id}`,
  });
  const inventoryIds = [...new Set(branchInventory.map((row) => row.inventory_item_id))];
  if (!inventoryIds.length) {
    throw new Error("STAGING_AUTH_BLOCKED: assigned branch has no inventory rows for the QA procurement test.");
  }
  const qaItems = await readRows("inventory_items", {
    select: "id,sku,is_active,category",
    id: `in.(${inventoryIds.join(",")})`,
    sku: "eq.QA-DLICE-FLOUR",
    is_active: "eq.true",
  });
  const item = qaItems[0];
  if (!item) {
    throw new Error("STAGING_AUTH_BLOCKED: assigned branch has no active QA-DLICE-FLOUR inventory item.");
  }
  const poAmount = 7 * 150;
  const policies = await readRows("procurement_purchase_order_approval_policies", {
    select: "id,tenant_id,branch_id,category_id,min_amount_idr,max_amount_idr,required_role,required_approvals,status,effective_from,effective_to",
    tenant_id: `eq.${branch.tenant_id}`,
    status: "eq.approved",
  });
  const now = Date.now();
  const eligiblePolicies = policies.filter((policy) =>
    (!policy.branch_id || policy.branch_id === branch.id) &&
    (policy.category_id === "*" || policy.category_id === item.category) &&
    Number(policy.min_amount_idr) <= poAmount &&
    (policy.max_amount_idr == null || Number(policy.max_amount_idr) >= poAmount) &&
    policy.required_role === "finance" &&
    Number(policy.required_approvals) === 1 &&
    Date.parse(policy.effective_from) <= now &&
    (!policy.effective_to || Date.parse(policy.effective_to) >= now)
  );
  if (!eligiblePolicies.length) {
    throw new Error("STAGING_AUTH_BLOCKED: no active approved Finance PO policy covers this QA branch, ingredients category, and Rp1,050 test PO; no business records were written.");
  }
  const warehouses = await readRows("warehouses", {
    select: "id,tenant_id,branch_id,is_active,is_default",
    tenant_id: `eq.${branch.tenant_id}`, branch_id: `eq.${branch.id}`,
    is_active: "eq.true", is_default: "eq.true",
  });
  if (warehouses.length !== 1) throw new Error("STAGING_AUTH_BLOCKED: exactly one active default warehouse is required.");
  const bins = await readRows("warehouse_bins", {
    select: "id,warehouse_id,tenant_id,branch_id,is_active,is_default,bin_type",
    warehouse_id: `eq.${warehouses[0].id}`, is_active: "eq.true", is_default: "eq.true",
  });
  if (bins.length !== 1 || bins[0].bin_type !== "receiving") throw new Error("STAGING_AUTH_BLOCKED: exactly one active default receiving bin is required.");
  return { branchId: branch.id, tenantId: branch.tenant_id, inventoryItemId: item.id };
}

async function call(action, payload, token) {
  const response = await fetch(edge, {
    method: "POST",
    headers: {
      apikey: anon,
      authorization: `Bearer ${token}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ action, ...payload }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(`${action} failed with HTTP ${response.status}: ${String(body.error || "no error detail")}`);
  }
  return body;
}

async function authIdentity(token) {
  const response = await fetch(`${base}/auth/v1/user`, {
    headers: { apikey: anon, authorization: `Bearer ${token}` },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(`STAGING_AUTH_BLOCKED: Auth identity verification failed (HTTP ${response.status}).`);
  return body;
}

async function expectStatus(action, payload, token, expectedStatus) {
  const response = await fetch(edge, {
    method: "POST",
    headers: { apikey: anon, authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
  const body = await response.json().catch(() => ({}));
  assert.equal(response.status, expectedStatus, `${action} must return HTTP ${expectedStatus}`);
  return body;
}

let ownerToken = "";
let managerToken = "";
let financeToken = "";

async function main() {
  try {
    const ownerUserId = process.env.STAGING_OWNER_USER_ID;
    if (!ownerUserId) throw new Error("STAGING_AUTH_BLOCKED: STAGING_OWNER_USER_ID is required.");
    const ownerProfiles = await readRows("admin_profiles", {
      select: "user_id,role,is_active",
      user_id: `eq.${ownerUserId}`,
    });
    if (ownerProfiles.length !== 1 || ownerProfiles[0].role !== "owner" || ownerProfiles[0].is_active !== true) {
      throw new Error("STAGING_AUTH_BLOCKED: STAGING_OWNER_USER_ID must resolve to one active Owner profile.");
    }
    const ownerSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: ownerUserId,
    });
    ownerToken = ownerSession.accessToken;
    const managerSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_BRANCH_MANAGER_USER_ID,
    });
    managerToken = managerSession.accessToken;
    const financeSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_FINANCE_USER_ID,
      email: process.env.STAGING_QA_FINANCE_CONTROLLER_EMAIL,
      password: process.env.STAGING_QA_FINANCE_CONTROLLER_PASSWORD,
    });
    financeToken = financeSession.accessToken;
    const [ownerAuth, managerAuth, financeAuth] = await Promise.all([
      authIdentity(ownerToken), authIdentity(managerToken), authIdentity(financeToken),
    ]);
    if (ownerAuth.id !== ownerUserId || ownerAuth.app_metadata?.platform_owner !== true) {
      throw new Error("STAGING_AUTH_BLOCKED: STAGING_OWNER must be the allowlisted Owner with boolean platform_owner=true.");
    }
    if (managerAuth.id !== process.env.STAGING_BRANCH_MANAGER_USER_ID || managerAuth.app_metadata?.platform_owner === true) {
      throw new Error("STAGING_AUTH_BLOCKED: STAGING_BRANCH_MANAGER must be a distinct non-Owner Auth identity.");
    }
    if (financeAuth.id !== process.env.STAGING_FINANCE_USER_ID || financeAuth.app_metadata?.platform_owner === true) {
      throw new Error("STAGING_AUTH_BLOCKED: STAGING_FINANCE must be a distinct non-Owner Auth identity.");
    }
    if (process.env.STAGING_FINANCE_USER_ID === process.env.STAGING_BRANCH_MANAGER_USER_ID ||
        process.env.STAGING_FINANCE_USER_ID === ownerUserId ||
        process.env.STAGING_BRANCH_MANAGER_USER_ID === ownerUserId) {
      throw new Error("Finance approver must be distinct from requester and platform Owner.");
    }

    const fixture = await resolveAssignedProcurementFixture();
    branchId = fixture.branchId;
    tenantId = fixture.tenantId;
    inventoryItemId = fixture.inventoryItemId;
  } catch (error) {
    throw new Error(`STAGING_AUTH_BLOCKED: ${String(error?.message || error).slice(0, 400)}`);
  }
  // The Branch Manager identity must prove its assigned active branch before any write.
  const before = await call("erp-list-inventory", { branch_id: branchId }, managerToken);
  await call("erp-list-purchase-orders", { branch_id: branchId }, financeToken);
  const previousLegacyOnHand = Number(before.balances.find((x) => x.inventory_item_id === inventoryItemId)?.on_hand ?? 0);
  const ledgerBefore = await readRows("inventory_stock_ledger", {
    select: "id,stock_bucket,quantity_delta_base", tenant_id: `eq.${tenantId}`,
    branch_id: `eq.${branchId}`, inventory_item_id: `eq.${inventoryItemId}`,
  });
  const previousV2Available = ledgerBefore.filter((r) => r.stock_bucket === "available").reduce((s,r) => s + Number(r.quantity_delta_base), 0);

  const createdReq = await call("erp-create-purchase-requisition", {
    branch_id: branchId,
    purpose: `AUTOMATED QA procurement requisition ${suffix}`,
    needed_by: new Date().toISOString().slice(0, 10),
    notes: note,
    items: [{ inventory_item_id: inventoryItemId, quantity, estimated_unit_cost_idr: 150 }],
  }, managerToken);
  const requisition = createdReq.requisition;
  assert.ok(requisition?.id, "Purchase requisition must be created");
  assert.equal(requisition.status, "draft");
  assert.equal(Number(requisition.estimated_total_idr), quantity * 150);
  assert.equal(createdReq.items?.length, 1);
  assert.equal(Number(createdReq.items[0].quantity), quantity);
  console.log("PASS P2P-01 branch manager creates requisition");

  const submitted = await call("erp-transition-purchase-requisition", {
    id: requisition.id, status: "submitted",
  }, managerToken);
  assert.equal(submitted.requisition?.status, "submitted");
  console.log("PASS P2P-02 requester submits requisition");

  await expectStatus("erp-transition-purchase-requisition", {
    id: requisition.id, status: "approved",
  }, managerToken, 403);
  console.log("PASS P2P-03 non-Owner cannot approve requisition");

  const approved = await call("erp-transition-purchase-requisition", {
    id: requisition.id, status: "approved",
  }, ownerToken);
  assert.equal(approved.requisition?.status, "approved");
  assert.ok(approved.requisition?.approved_by);
  console.log("PASS P2P-04 Owner approval and separation of duties");

  const converted = await call("erp-transition-purchase-requisition", {
    id: requisition.id, status: "converted",
  }, ownerToken);
  assert.equal(converted.requisition?.status, "converted");
  assert.ok(converted.requisition?.converted_purchase_order_id);
  const po = converted.purchase_order;
  assert.ok(po?.id, "Approved requisition must generate a purchase order");
  assert.equal(po.status, "draft");
  assert.equal(Number(po.subtotal_idr), quantity * 150);
  const reqReconciled = await call("erp-reconcile-purchase-requisition", { id: requisition.id }, ownerToken);
  assert.equal(reqReconciled.requisition?.id, requisition.id);
  assert.equal(reqReconciled.requisition?.status, "converted");
  assert.equal(reqReconciled.purchase_order?.id, po.id);
  assert.equal(reqReconciled.purchase_order_items?.length, 1);
  assert.equal(reqReconciled.purchase_order_items[0].inventory_item_id, inventoryItemId);
  assert.equal(Number(reqReconciled.purchase_order_items[0].quantity), quantity);
  assert.equal(Number(reqReconciled.purchase_order_items[0].line_total_idr), quantity * 150);
  const reqAudits = reqReconciled.audit_events || [];
  const reqAuditActions = reqAudits.map((event) => event.action);
  for (const action of [
    "erp_purchase_requisition_created",
    "erp_purchase_requisition_submitted",
    "erp_purchase_requisition_approved",
    "erp_purchase_requisition_converted_to_po",
  ]) assert.ok(reqAuditActions.includes(action), `Missing requisition audit event: ${action}`);
  assert.equal(reqAudits.length, 4, "Requisition must have one audit event per lifecycle transition");
  assert.ok(reqAudits.every((event) => event.entity_type === "purchase_requisition" && event.entity_id === requisition.id));
  assert.equal(reqAudits.find((event) => event.action === "erp_purchase_requisition_converted_to_po")?.metadata?.purchase_order_id, po.id);
  console.log("PASS P2P-05R requisition -> PO lines -> lifecycle audit reconciliation");
  console.log("PASS P2P-05 approved requisition converts to draft PO");

  const beforePoTransition = await call("erp-list-purchase-orders", { branch_id: branchId }, managerToken);
  const currentPo = beforePoTransition.purchase_orders.find((entry) => entry.id === po.id);
  assert.ok(currentPo, "Generated PO must be available to its assigned requester");
  let version = Number(currentPo.version);
  assert.ok(Number.isSafeInteger(version) && version > 0, "Generated PO must expose its current version");
  const submittedPo = await call("erp-update-purchase-order", {
    id: po.id, status: "submitted", expected_version: version,
    idempotency_key: `p2p-${suffix}-submit`,
  }, managerToken);
  assert.equal(submittedPo.transition?.status, "submitted");
  version += 1;
  const approvedPo = await call("erp-update-purchase-order", {
    id: po.id, status: "approved", expected_version: version,
    idempotency_key: `p2p-${suffix}-finance-approve`, reason: `QA Finance approval ${suffix}`,
  }, financeToken);
  assert.equal(approvedPo.transition?.status, "approved",
    "QA policy must permit this separate Finance identity to complete approval");
  version += 1;
  const issuedPo = await call("erp-update-purchase-order", {
    id: po.id, status: "ordered", expected_version: version,
    idempotency_key: `p2p-${suffix}-issue`,
  }, managerToken);
  assert.equal(issuedPo.transition?.status, "ordered");
  console.log("PASS P2P-06 generated PO submit -> independent Finance approval -> issue");

  const listed = await call("erp-list-purchase-orders", { branch_id: branchId }, ownerToken);
  const listedPo = listed.purchase_orders.find((x) => x.id === po.id);
  assert.ok(listedPo, "PO must be visible in branch-scoped list");
  const line = (listedPo.purchase_order_items || []).find((x) => x.inventory_item_id === inventoryItemId);
  assert.ok(line?.id, "PO list must expose purchase_order_item_id for receiving");
  assert.equal(Number(line.quantity), quantity, "PO line quantity must match the requested amount");
  console.log("PASS P2P-03 PO list exposes receipt-ready line IDs");

  const receiptPayload = {
    purchase_order_id: po.id, receipt_number: receiptNumber,
    supplier_delivery_reference: `QA-DELIVERY-${suffix}`, notes: note,
    items: [{ purchase_order_item_id: line.id, quantity_received: quantity }],
  };
  const received = await call("erp-receive-purchase-order", receiptPayload, managerToken);
  assert.equal(received.purchase_order_status, "received", "PO must become fully received");
  assert.equal(received.lines_received, 1, "Exactly one receipt line must post");
  assert.ok(received.receipt_id, "Receipt ID must be returned for independent reconciliation");
  assert.equal(received.replayed, false);
  const replay = await call("erp-receive-purchase-order", receiptPayload, managerToken);
  assert.equal(replay.receipt_id, received.receipt_id);
  assert.equal(replay.replayed, true, "Receipt retry must be idempotent");
  console.log("PASS P2P-04 GRN posts via Branch Manager; P2P-04I retry is idempotent");

  const reconciled = await call("erp-reconcile-purchase-receipt", {
    receipt_id: received.receipt_id,
    purchase_order_id: po.id,
  }, ownerToken);
  assert.equal(reconciled.receipt?.id, received.receipt_id, "Reconciled receipt ID must match response");
  assert.equal(reconciled.receipt?.receipt_number, receiptNumber, "Receipt number must match test input");
  assert.equal(reconciled.receipt?.purchase_order_id, po.id, "Receipt must reference this PO");
  assert.equal(reconciled.receipt?.status, "posted", "Receipt must be posted");
  assert.equal(reconciled.receipt_items?.length, 1, "Exactly one receipt item must exist");
  const receiptLine = reconciled.receipt_items[0];
  assert.equal(receiptLine.receipt_id, received.receipt_id);
  assert.equal(receiptLine.inventory_item_id, inventoryItemId, "Receipt line must match the active QA flour item");
  assert.equal(Number(receiptLine.quantity_received), quantity, "Receipt line quantity must match expected quantity");
  const movements = reconciled.stock_movements || [];
  assert.equal(movements.length, 0, "Inventory v2 receiving must not write a legacy stock movement");
  const ledgerEntries = reconciled.inventory_ledger_entries || [];
  assert.equal(ledgerEntries.length, 1, "Exactly one Inventory v2 ledger entry must match this receipt");
  assert.equal(receiptLine.inventory_ledger_id, ledgerEntries[0].id);
  assert.equal(ledgerEntries[0].tenant_id, tenantId);
  assert.equal(ledgerEntries[0].branch_id, branchId);
  assert.equal(ledgerEntries[0].inventory_item_id, inventoryItemId);
  assert.equal(ledgerEntries[0].stock_bucket, "available");
  assert.equal(ledgerEntries[0].movement_type, "receipt");
  assert.equal(Number(ledgerEntries[0].quantity_delta_base), quantity);
  assert.equal(ledgerEntries[0].reference_type, "purchase_receipt_item");
  assert.equal(ledgerEntries[0].reference_id, receiptLine.id);
  assert.ok(receiptLine.warehouse_id && receiptLine.bin_id);
  assert.ok(ledgerEntries[0].idempotency_key.includes(receiptLine.id));
  const audits = reconciled.audit_events || [];
  assert.equal(audits.length, 1, "Exactly one receipt-posted audit event must exist");
  assert.equal(audits[0].action, "erp_purchase_receipt_posted");
  assert.equal(audits[0].entity_type, "purchase_receipt");
  assert.equal(audits[0].entity_id, received.receipt_id);
  assert.equal(audits[0].metadata?.receipt_number, receiptNumber);
  assert.equal(audits[0].metadata?.purchase_order_id, po.id);
  assert.equal(Number(audits[0].metadata?.lines), 1);
  console.log("PASS P2P-04R receipt -> Inventory v2 ledger -> audit reconciliation");

  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/procurement-reconciliation.json", JSON.stringify({
    schema_version: 1,
    result: "passed",
    generated_at: new Date().toISOString(),
    environment: "staging",
    branch_id: branchId,
    inventory_item_id: inventoryItemId,
    purchase_requisition_id: requisition.id,
    purchase_requisition_number: requisition.requisition_number,
    requisition_audit_events: reqAudits.map((a) => ({ id: a.id, action: a.action, entity_type: a.entity_type, entity_id: a.entity_id, metadata: a.metadata })),
    purchase_order_id: po.id,
    purchase_order_number: po.po_number,
    receipt_id: received.receipt_id,
    receipt_number: receiptNumber,
    expected_quantity: quantity,
    previous_legacy_on_hand: previousLegacyOnHand,
    previous_inventory_v2_available: previousV2Available,
    receipt_line: { id: receiptLine.id, inventory_item_id: receiptLine.inventory_item_id, quantity_received: Number(receiptLine.quantity_received), warehouse_id: receiptLine.warehouse_id, bin_id: receiptLine.bin_id, inventory_ledger_id: receiptLine.inventory_ledger_id },
    legacy_stock_movements: movements,
    inventory_ledger_entries: ledgerEntries.map((e) => ({ id:e.id,branch_id:e.branch_id,warehouse_id:e.warehouse_id,bin_id:e.bin_id,inventory_item_id:e.inventory_item_id,stock_bucket:e.stock_bucket,movement_type:e.movement_type,quantity_delta_base:Number(e.quantity_delta_base),base_unit:e.base_unit,reference_type:e.reference_type,reference_id:e.reference_id,idempotency_key:e.idempotency_key })),
    audit_events: audits.map((a) => ({ id: a.id, action: a.action, entity_type: a.entity_type, entity_id: a.entity_id, metadata: a.metadata })),
    assertions: {
      requisition_lifecycle_audit_reconciled: true,
      requisition_converts_to_matching_po: true,
      receipt_matches_po: true,
      receipt_line_matches_expected_item_and_quantity: true,
      inventory_v2_ledger_matches_receipt: true,
      legacy_stock_movement_not_written: true,
      receipt_retry_is_idempotent: true,
      audit_event_matches_receipt: true,
    },
  }, null, 2) + "\n", { mode: 0o600 });

  const after = await call("erp-list-inventory", { branch_id: branchId }, managerToken);
  const currentLegacyOnHand = Number(after.balances.find((x) => x.inventory_item_id === inventoryItemId)?.on_hand ?? 0);
  assert.ok(Math.abs(currentLegacyOnHand - previousLegacyOnHand) < 0.0001, "Legacy branch_inventory must remain unchanged");
  const ledgerAfter = await readRows("inventory_stock_ledger", {
    select: "id,stock_bucket,quantity_delta_base", tenant_id: `eq.${tenantId}`,
    branch_id: `eq.${branchId}`, inventory_item_id: `eq.${inventoryItemId}`,
  });
  const currentV2Available = ledgerAfter.filter((r) => r.stock_bucket === "available").reduce((s,r) => s + Number(r.quantity_delta_base), 0);
  assert.ok(Math.abs((currentV2Available - previousV2Available) - quantity) < 0.0001, "Inventory v2 available delta must equal receipt quantity");
  assert.equal(ledgerAfter.length - ledgerBefore.length, 1, "Exactly one Inventory v2 ledger row must be added");
  console.log("PASS P2P-05 Inventory v2 balance increases by receipt quantity; legacy balance unchanged");
  console.log(`PASS P2P E2E complete; PO ${po.po_number}; receipt ${receiptNumber}; assigned QA branch only.`);
}

main().catch(async (error) => {
  const blocked = String(error?.message || "").startsWith("STAGING_AUTH_BLOCKED:");
  console.error(blocked ? error.message : "FAIL P2P positive-path E2E:", blocked ? "" : error.message);
  process.exitCode = 1;
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/procurement-reconciliation.json", JSON.stringify({
    schema_version: 1,
    result: blocked ? "blocked" : "failed",
    generated_at: new Date().toISOString(),
    environment: "staging",
    stage: blocked ? "authentication" : "business_flow",
    error: blocked ? String(error.message) : String(error?.stack || error),
  }, null, 2), { mode: 0o600 });
}).finally(async () => {
  const cleanupErrors = [];
  for (const token of [...new Set([ownerToken, managerToken, financeToken].filter(Boolean))]) {
    try {
      const revoked = await revokeLocalSession({ baseUrl: base, publicKey: anon, accessToken: token });
      if (!revoked) cleanupErrors.push("temporary Auth session revocation was not confirmed");
    } catch {
      cleanupErrors.push("temporary Auth session revocation failed");
    }
  }
  if (cleanupErrors.length) {
    process.exitCode = 1;
    await mkdir("artifacts", { recursive: true });
    let artifact = {};
    try { artifact = JSON.parse(await readFile("artifacts/procurement-reconciliation.json", "utf8")); } catch {}
    artifact.result = "failed";
    artifact.cleanup_errors = cleanupErrors;
    await writeFile("artifacts/procurement-reconciliation.json", JSON.stringify(artifact, null, 2) + "\n", { mode: 0o600 });
  }
});
