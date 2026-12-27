import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge=readFileSync("supabase/functions/procurement-settlement-byte-verify/index.ts","utf8");
const migration=readFileSync("supabase/migrations/20261228120000_procurement_supplier_settlement_verified_evidence.sql","utf8");
const helper=readFileSync("supabase/functions/procurement-settlement-byte-verify/proof-validation.ts","utf8");

test("settlement byte verification authenticates the caller and resolves tenant scope from payment",()=>{
  assert.ok(edge.includes("/auth/v1/user"));
  assert.ok(edge.includes("const actorId="));
  assert.ok(edge.includes("!/^\\d{1,15}$/.test(confirmedAmountText)"), "confirmed amount accepts decimal digits only");
  assert.ok(!edge.includes("!/^\\\\d{1,15}$/.test(confirmedAmountText)"), "no literal-backslash amount guard");
  assert.ok(edge.includes('from("procurement_supplier_payments")'));
  assert.ok(edge.includes('select("id,tenant_id,branch_id,invoice_id,ap_posting_id,amount_idr,provider_reference,status,executed_by")'));
  assert.ok(!edge.includes('form.get("tenant_id")'));
  assert.ok(!edge.includes('form.get("branch_id")'));
  assert.ok(edge.includes("SUPPLIER_SETTLEMENT_FINANCE_PERMISSION_REQUIRED"));
  assert.ok(edge.includes("INDEPENDENT_SUPPLIER_SETTLEMENT_RECONCILER_REQUIRED"));
});

test("settlement evidence is streamed, bounded, private, hashed, and recorded by a service-role RPC",()=>{
  assert.ok(edge.includes("readBoundedRequestBody"));
  assert.ok(edge.includes("readBoundedSettlementProof(proof.stream())"));
  assert.ok(edge.includes('const BUCKET="dlice-supplier-invoice-proofs"'));
  assert.ok(edge.includes('storage.upload(verified.objectPath,bytes'));
  assert.ok(edge.includes('admin.rpc("procurement_reconcile_supplier_payment_verified"'));
  assert.ok(edge.includes('!["posted","paid"].includes(invoice.status)'));
  assert.ok(edge.includes("database_commit_state_unconfirmed"));
  assert.ok(edge.includes("SUPPLIER_SETTLEMENT_RECONCILIATION_UNCONFIRMED"));
  assert.ok(helper.includes("crypto.subtle.digest"));
  assert.ok(helper.includes("MAX_SETTLEMENT_PROOF_BYTES"));
  assert.ok(edge.includes('verification_method:"manual_bank_statement"'));
});

test("settlement CORS is exact-origin and legacy caller-hash RPC is revoked",()=>{
  assert.ok(edge.includes('Deno.env.get("DLICE_ALLOWED_ORIGINS")'));
  assert.ok(edge.includes("allowedOrigins.has(origin)"));
  assert.ok(!edge.includes('"Access-Control-Allow-Origin":"*"'));
  assert.ok(migration.includes("dlice-supplier-invoice-proofs"));
  assert.ok(migration.includes("file_size_limit=5242880"));
  assert.ok(migration.includes("public=false"));
  assert.ok(migration.includes("revoke all on function public.procurement_reconcile_supplier_payment(uuid,text,text,uuid)"));
  assert.ok(migration.includes("from public,anon,authenticated,service_role"));
  assert.ok(migration.includes("grant execute on function public.procurement_reconcile_supplier_payment_verified"));
});

test("manual statement reconciliation is labelled honestly; no provider API is implied",()=>{
  assert.ok(migration.includes("'manual_bank_statement'"));
  assert.ok(migration.includes("SUPPLIER_SETTLEMENT_PROVIDER_AMOUNT_OR_REFERENCE_MISMATCH"));
  assert.ok(migration.includes("p_confirmed_amount_idr"));
  assert.ok(migration.includes("p_confirmed_provider_reference"));
  assert.ok(migration.includes("p_evidence_mime_type is null"));
  assert.ok(migration.includes("p_evidence_size_bytes not between 1 and 5242880"));
  assert.ok(migration.includes("p_evidence_object_path<>v_expected_path"));
  const metadataCheck = migration.slice(
    migration.indexOf("procurement_supplier_payment_settlements_evidence_object_metadata_check"),
    migration.indexOf("create unique index if not exists procurement_supplier_payment_settlements_evidence_object_path_uidx")
  );
  assert.match(metadataCheck, /evidence_mime_type is not null/i);
  assert.match(metadataCheck, /evidence_size_bytes is not null/i);
});
