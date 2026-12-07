#!/usr/bin/env node
/**
 * Manual positive-path staging E2E for PO -> approval -> receipt -> stock ledger.
 * It writes only to the explicitly seeded QA-DLICE-B branch and QA flour item.
 * Records are retained for audit and carry an AUTOMATED QA note; never point
 * these variables at production.
 */
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { revokeLocalSession, tokenForExistingUser } from "../runtime/staging-passwordless-auth.mjs";

const required = [
  "STAGING_SUPABASE_URL",
  "STAGING_SUPABASE_PUBLIC_KEY",
  "STAGING_SUPABASE_SERVICE_ROLE_KEY",
  "STAGING_TENANT_B_USER_ID",
  "STAGING_TENANT_B_OWNER1_USER_ID",
  "STAGING_TENANT_B_OWNER2_USER_ID",
  "STAGING_FINANCE_USER_ID",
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

const branchId = "90000000-0000-4000-8000-000000000002"; // QA-DLICE-B
const inventoryItemId = "90000000-0000-4000-8000-000000000201"; // QA-DLICE-FLOUR
const quantity = 7;
const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
const receiptNumber = `QA-RCV-${suffix}`;
const note = `AUTOMATED QA E2E; procurement receiving; ${suffix}`;
const anon = process.env.STAGING_SUPABASE_PUBLIC_KEY;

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

let ownerOneToken = "";
let ownerTwoToken = "";
let managerToken = "";
let financeToken = "";

async function main() {
  try {
    const ownerOneSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_TENANT_B_OWNER1_USER_ID,
    });
    ownerOneToken = ownerOneSession.accessToken;
    const ownerTwoSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_TENANT_B_OWNER2_USER_ID,
    });
    ownerTwoToken = ownerTwoSession.accessToken;
    const managerSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_TENANT_B_USER_ID,
    });
    managerToken = managerSession.accessToken;
    const financeSession = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: process.env.STAGING_FINANCE_USER_ID,
    });
    financeToken = financeSession.accessToken;
    const identityIds = [
      process.env.STAGING_TENANT_B_OWNER1_USER_ID,
      process.env.STAGING_TENANT_B_OWNER2_USER_ID,
      process.env.STAGING_TENANT_B_USER_ID,
      process.env.STAGING_FINANCE_USER_ID,
    ];
    if (new Set(identityIds).size !== identityIds.length) {
      throw new Error("Tenant Owner 1, Tenant Owner 2, requester and Finance must be four distinct existing Auth identities.");
    }
  } catch {
    throw new Error("STAGING_AUTH_BLOCKED: Existing Tenant B Owner 1, Tenant B Owner 2, requester and separate Finance identities could not authenticate through one-time magic links.");
  }
  // The Tenant B identity must prove its assigned QA-DLICE-B branch before any write.
  const before = await call("erp-list-inventory", { branch_id: branchId }, managerToken);
  await call("erp-list-purchase-orders", { branch_id: branchId }, financeToken);
  const previous = Number(before.balances.find((x) => x.inventory_item_id === inventoryItemId)?.on_hand ?? 0);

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
  }, ownerOneToken);
  assert.equal(approved.requisition?.status, "approved");
  assert.ok(approved.requisition?.approved_by);
  console.log("PASS P2P-04 Owner approval and separation of duties");

  const converted = await call("erp-transition-purchase-requisition", {
    id: requisition.id, status: "converted",
  }, ownerOneToken);
  assert.equal(converted.requisition?.status, "converted");
  assert.ok(converted.requisition?.converted_purchase_order_id);
  const po = converted.purchase_order;
  assert.ok(po?.id, "Approved requisition must generate a purchase order");
  assert.equal(po.status, "draft");
  assert.equal(Number(po.subtotal_idr), quantity * 150);
  const reqReconciled = await call("erp-reconcile-purchase-requisition", { id: requisition.id }, ownerOneToken);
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
  const policyKey = randomUUID();
  const policyInput = {
    branch_id: branchId,
    category_id: "food",
    min_amount_idr: 0,
    max_amount_idr: 2000000,
    priority: Math.floor(Date.now() / 1000),
    required_role: "finance",
    required_approvals: 1,
    idempotency_key: policyKey,
  };
  await expectStatus("erp-create-purchase-order-approval-policy", {
    ...policyInput,
    idempotency_key: randomUUID(),
  }, managerToken, 403);
  const policyCreated = await call("erp-create-purchase-order-approval-policy", policyInput, ownerOneToken);
  assert.equal(policyCreated.policy?.status, "draft");
  assert.equal(policyCreated.policy?.created, true);
  const approvalPolicyId = policyCreated.policy?.policy_id;
  assert.ok(approvalPolicyId, "Tenant Owner 1 must create the QA branch approval policy");
  await expectStatus("erp-approve-purchase-order-approval-policy", {
    policy_id: approvalPolicyId,
  }, ownerOneToken, 403);
  const policyApproved = await call("erp-approve-purchase-order-approval-policy", {
    policy_id: approvalPolicyId,
  }, ownerTwoToken);
  assert.equal(policyApproved.policy?.status, "approved");
  const policyList = await call("erp-list-purchase-order-approval-policies", { branch_id: branchId }, ownerTwoToken);
  const approvedPolicy = policyList.policies?.find((entry) => entry.id === approvalPolicyId);
  assert.equal(approvedPolicy?.status, "approved");
  assert.notEqual(approvedPolicy?.created_by, approvedPolicy?.approved_by,
    "Approval policy must be approved by a different Tenant Owner");
  console.log("PASS P2P-06A independent Tenant Owner policy creation and approval");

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

  const listed = await call("erp-list-purchase-orders", { branch_id: branchId }, ownerOneToken);
  const listedPo = listed.purchase_orders.find((x) => x.id === po.id);
  assert.ok(listedPo, "PO must be visible in branch-scoped list");
  const line = (listedPo.purchase_order_items || []).find((x) => x.inventory_item_id === inventoryItemId);
  assert.ok(line?.id, "PO list must expose purchase_order_item_id for receiving");
  assert.equal(Number(line.quantity), quantity, "PO line quantity must match the requested amount");
  console.log("PASS P2P-03 PO list exposes receipt-ready line IDs");

  const received = await call("erp-receive-purchase-order", {
    purchase_order_id: po.id,
    receipt_number: receiptNumber,
    supplier_delivery_reference: `QA-DELIVERY-${suffix}`,
    notes: note,
    items: [{ purchase_order_item_id: line.id, quantity_received: quantity }],
  }, ownerOneToken);
  assert.equal(received.purchase_order_status, "received", "PO must become fully received");
  assert.equal(received.lines_received, 1, "Exactly one receipt line must post");
  assert.ok(received.receipt_id, "Receipt ID must be returned for independent reconciliation");
  console.log("PASS P2P-04 GRN posts and PO reaches received");

  const reconciled = await call("erp-reconcile-purchase-receipt", {
    receipt_id: received.receipt_id,
    purchase_order_id: po.id,
  }, ownerOneToken);
  assert.equal(reconciled.receipt?.id, received.receipt_id, "Reconciled receipt ID must match response");
  assert.equal(reconciled.receipt?.receipt_number, receiptNumber, "Receipt number must match test input");
  assert.equal(reconciled.receipt?.purchase_order_id, po.id, "Receipt must reference this PO");
  assert.equal(reconciled.receipt?.status, "posted", "Receipt must be posted");
  assert.equal(reconciled.receipt_items?.length, 1, "Exactly one receipt item must exist");
  const receiptLine = reconciled.receipt_items[0];
  assert.equal(receiptLine.receipt_id, received.receipt_id);
  assert.equal(receiptLine.inventory_item_id, inventoryItemId, "Receipt line must match QA flour item");
  assert.equal(Number(receiptLine.quantity_received), quantity, "Receipt line quantity must match expected quantity");
  const movements = reconciled.stock_movements || [];
  assert.equal(movements.length, 1, "Exactly one receipt stock movement must match this receipt");
  assert.equal(movements[0].branch_id, branchId);
  assert.equal(movements[0].inventory_item_id, inventoryItemId);
  assert.equal(movements[0].movement_type, "receipt");
  assert.equal(Number(movements[0].quantity), quantity, "Stock movement quantity must match receipt line");
  assert.ok(movements[0].notes.includes(receiptNumber), "Stock movement notes must identify this receipt");
  const audits = reconciled.audit_events || [];
  assert.equal(audits.length, 1, "Exactly one receipt-posted audit event must exist");
  assert.equal(audits[0].action, "erp_purchase_receipt_posted");
  assert.equal(audits[0].entity_type, "purchase_receipt");
  assert.equal(audits[0].entity_id, received.receipt_id);
  assert.equal(audits[0].metadata?.receipt_number, receiptNumber);
  assert.equal(audits[0].metadata?.purchase_order_id, po.id);
  assert.equal(Number(audits[0].metadata?.lines), 1);
  console.log("PASS P2P-04R receipt -> stock movement -> audit reconciliation");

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
    approval_policy: { id: approvalPolicyId, status: approvedPolicy.status, created_by: approvedPolicy.created_by, approved_by: approvedPolicy.approved_by },
    receipt_id: received.receipt_id,
    receipt_number: receiptNumber,
    expected_quantity: quantity,
    previous_on_hand: previous,
    receipt_line: { id: receiptLine.id, inventory_item_id: receiptLine.inventory_item_id, quantity_received: Number(receiptLine.quantity_received) },
    stock_movements: movements.map((m) => ({ id: m.id, branch_id: m.branch_id, inventory_item_id: m.inventory_item_id, movement_type: m.movement_type, quantity: Number(m.quantity) })),
    audit_events: audits.map((a) => ({ id: a.id, action: a.action, entity_type: a.entity_type, entity_id: a.entity_id, metadata: a.metadata })),
    assertions: {
      requisition_lifecycle_audit_reconciled: true,
      requisition_converts_to_matching_po: true,
      receipt_matches_po: true,
      receipt_line_matches_expected_item_and_quantity: true,
      stock_movement_matches_receipt: true,
      audit_event_matches_receipt: true,
    },
  }, null, 2) + "\n", { mode: 0o600 });

  const after = await call("erp-list-inventory", { branch_id: branchId }, managerToken);
  const current = Number(after.balances.find((x) => x.inventory_item_id === inventoryItemId)?.on_hand ?? 0);
  assert.ok(Math.abs((current - previous) - quantity) < 0.0001,
    `Stock ledger delta must be ${quantity}; observed ${current - previous}`);
  console.log("PASS P2P-05 stock balance delta matches receipt quantity");
  console.log(`PASS P2P E2E complete; PO ${po.po_number}; receipt ${receiptNumber}; QA branch only.`);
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
  for (const token of [...new Set([ownerOneToken, ownerTwoToken, managerToken, financeToken].filter(Boolean))]) {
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
