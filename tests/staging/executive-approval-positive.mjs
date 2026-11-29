#!/usr/bin/env node
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { findActiveOwnerUserId, revokeLocalSession, tokenForExistingUser } from "../runtime/staging-passwordless-auth.mjs";
import { isServiceRoleKey, serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const expectedUrl = "https://higoadrzxnhzbbwhdbmh.supabase.co";
const baseRaw = process.env.STAGING_SUPABASE_URL || "";
const base = baseRaw.endsWith("/") ? baseRaw.slice(0, -1) : baseRaw;
const publicKey = process.env.STAGING_SUPABASE_PUBLIC_KEY || "";
const serviceRoleKey = process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY || "";
const branchId = "90000000-0000-4000-8000-000000000001";
const requesterId = process.env.STAGING_TENANT_A_USER_ID || "b930897c-f8fb-443b-9056-e70c08b31446";
const edge = new URL(base + "/functions/v1/dlice-orders");
const evidence = { schema_version: 1, status: "RUNNING", project: "dlice-staging", branch_code: "QA-DLICE-A", approval_category: "procurement", amount_idr: 1, checks: [], audit: {} };
let requesterToken = "";
let ownerToken = "";
let requisitionId = "";
let approvalId = "";

function pass(name) { evidence.checks.push({ name, status: "PASS" }); process.stdout.write("PASS " + name + String.fromCharCode(10)); }
async function restRows(table, params) {
  if (!isServiceRoleKey(serviceRoleKey)) throw new Error("STAGING_SERVICE_ROLE_KEY_INVALID");
  const url = new URL("/rest/v1/" + table, base);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, String(value));
  const response = await fetch(url, { headers: { ...serviceRoleHeaders(serviceRoleKey), accept: "application/json" } });
  const body = await response.json().catch(() => null);
  if (!response.ok || !Array.isArray(body)) throw new Error("STAGING_REST_READ_FAILED_" + table + "_" + response.status);
  return body;
}
async function call(action, payload, token) {
  const response = await fetch(edge, { method: "POST", headers: { apikey: publicKey, authorization: "Bearer " + token, "content-type": "application/json" }, body: JSON.stringify({ action, ...payload }) });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(action + "_HTTP_" + response.status + "_" + String(body.error || body.message || "no detail").slice(0, 180));
  return body;
}
async function auth(userId) {
  return (await tokenForExistingUser({ baseUrl: base, publicKey, serviceRoleKey, userId })).accessToken;
}
try {
  assert.equal(base, expectedUrl, "fixed dlice-staging URL required");
  assert.equal(edge.origin, expectedUrl);
  assert.equal(edge.pathname, "/functions/v1/dlice-orders");
  assert.ok(publicKey && isServiceRoleKey(serviceRoleKey), "staging keys must be configured");
  pass("fixed staging target and credentials");

  const branches = await restRows("branches", { select: "id,tenant_id,code,status", id: "eq." + branchId, limit: "2" });
  assert.equal(branches.length, 1);
  assert.equal(branches[0].code, "QA-DLICE-A");
  assert.equal(branches[0].status, "active");
  const tenantId = branches[0].tenant_id;
  const memberships = await restRows("tenant_memberships", { select: "tenant_id,role,status", user_id: "eq." + requesterId, status: "eq.active" });
  assert.ok(memberships.some((row) => row.tenant_id === tenantId && row.role === "branch_manager"));
  const assignments = await restRows("branch_assignments", { select: "job_position_id,starts_on,ends_on", user_id: "eq." + requesterId, branch_id: "eq." + branchId, employment_status: "eq.active" });
  const today = new Date().toISOString().slice(0, 10);
  const assignment = assignments.find((row) => row.starts_on <= today && (!row.ends_on || row.ends_on >= today));
  assert.ok(assignment);
  const positions = await restRows("job_positions", { select: "id,code", id: "eq." + assignment.job_position_id });
  assert.ok(positions.some((row) => row.code === "branch_manager"));
  pass("requester has active Branch Manager scope on QA-DLICE-A");

  const ownerId = await findActiveOwnerUserId({ baseUrl: base, serviceRoleKey });
  assert.notEqual(ownerId, requesterId, "self-approval fixture is forbidden");
  [requesterToken, ownerToken] = await Promise.all([auth(requesterId), auth(ownerId)]);
  pass("distinct existing requester and Owner identities authenticated");

  // Read-only preflight before creating any source transaction: prove the Owner
  // allowlist, tenant membership, and T02 RPC deployment are live in staging.
  await call("admin-list-products", {}, ownerToken);
  await call("erp-executive-list-pending-approvals", { tenant_id: tenantId, categories: ["procurement"] }, ownerToken);
  pass("Owner allowlist and Executive approval RPC preflight");

  const inventory = await call("erp-list-inventory", { branch_id: branchId }, requesterToken);
  const item = (inventory.items || []).find((row) => row.is_active === true);
  assert.ok(item && item.id);
  const suffix = Date.now() + "-" + crypto.randomUUID().slice(0, 8);
  const marker = "AUTOMATED QA EXECUTIVE APPROVAL E6 " + suffix;
  const created = await call("erp-create-purchase-requisition", { branch_id: branchId, purpose: marker, notes: marker, items: [{ inventory_item_id: item.id, quantity: 1, estimated_unit_cost_idr: 1, notes: marker }] }, requesterToken);
  requisitionId = created.requisition && created.requisition.id;
  assert.ok(requisitionId);
  assert.equal(created.requisition.requested_by, requesterId);
  assert.equal(Number(created.requisition.estimated_total_idr), 1);
  await call("erp-transition-purchase-requisition", { id: requisitionId, status: "submitted" }, requesterToken);
  pass("created and submitted one QA-only IDR 1 requisition");

  const pending = await call("erp-executive-list-pending-approvals", { tenant_id: tenantId, categories: ["procurement"] }, ownerToken);
  const approval = (pending.approvals || []).find((row) => row.source_entity === "purchase_requisition" && row.source_entity_id === requisitionId);
  assert.ok(approval);
  assert.equal(approval.status, "pending");
  assert.equal(approval.created_by, requesterId);
  approvalId = approval.id;
  const claimed = await call("erp-executive-claim-approval", { tenant_id: tenantId, approval_id: approvalId, expected_version: approval.version }, ownerToken);
  assert.equal(claimed.claim.claimed_by, ownerId);
  await call("erp-executive-decide-approval", { tenant_id: tenantId, approval_id: approvalId, decision: "approve", reason: "QA E6 independent Owner approval " + suffix, expected_version: claimed.claim.version }, ownerToken);
  pass("Owner claimed and decided the pending approval");

  const [requisitions, history, audit] = await Promise.all([
    call("erp-list-purchase-requisitions", { branch_id: branchId }, ownerToken),
    call("erp-executive-approval-history", { tenant_id: tenantId, approval_id: approvalId }, ownerToken),
    restRows("admin_audit_logs", { select: "id,action,entity_type,entity_id", entity_type: "eq.purchase_requisition", entity_id: "eq." + requisitionId, action: "in.(executive.approval.approve,erp_purchase_requisition_approved)" }),
  ]);
  const source = (requisitions.purchase_requisitions || []).find((row) => row.id === requisitionId);
  assert.equal(source && source.status, "approved");
  assert.equal(source.approved_by, ownerId);
  assert.ok(source.approved_at);
  assert.equal(source.converted_purchase_order_id, null);
  assert.equal((history.history || []).length, 1);
  assert.equal(history.history[0].decision, "approve");
  const approvalAudit = audit.filter((row) => row.action === "executive.approval.approve").length;
  const sourceAudit = audit.filter((row) => row.action === "erp_purchase_requisition_approved").length;
  assert.equal(approvalAudit, 1);
  assert.equal(sourceAudit, 1);
  evidence.status = "PASS";
  evidence.requisition_id = requisitionId;
  evidence.approval_id = approvalId;
  evidence.source_status = source.status;
  evidence.source_transition_count = 1;
  evidence.approval_decision_count = 1;
  evidence.audit = { approval_decision: approvalAudit, procurement_source_transition: sourceAudit };
  pass("exactly one source transition, one decision, and both audit events verified");
} catch (error) {
  evidence.status = "FAIL";
  evidence.error = String(error && error.message || error).slice(0, 260);
  throw error;
} finally {
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/executive-approval-e6.json", JSON.stringify(evidence, null, 2) + String.fromCharCode(10));
  if (requesterToken) await revokeLocalSession({ baseUrl: base, publicKey, accessToken: requesterToken }).catch(() => false);
  if (ownerToken) await revokeLocalSession({ baseUrl: base, publicKey, accessToken: ownerToken }).catch(() => false);
}
