import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(
  new URL("../../supabase/migrations/20261129153253_pos_reseller_hq_payment_instructions.sql", import.meta.url),
  "utf8",
);
const vaultMigration = await readFile(
  new URL("../../supabase/migrations/20261129153402_pos_reseller_payment_instruction_vault_publish.sql", import.meta.url),
  "utf8",
);
const edge = await readFile(
  new URL("../../supabase/functions/pos-manual-payment/index.ts", import.meta.url),
  "utf8",
);
const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("Reseller payment instructions store only a Vault secret reference, not bank account plaintext", () => {
  assert.match(migration, /bank_account_secret_id uuid not null references vault\.secrets\(id\)/i);
  assert.doesNotMatch(migration, /bank_account_number text/i);
  assert.match(vaultMigration, /vault\.create_secret\(p_account_number/i);
});

test("only active Platform Owner can publish instructions for Reseller tenants", () => {
  assert.match(migration, /ap\.role='owner'/i);
  assert.match(migration, /v_account_type is distinct from 'reseller'/i);
  assert.match(vaultMigration, /ap\.role='owner'/i);
});

test("QRIS instructions must be a private tenant-scoped asset and history is immutable", () => {
  assert.match(migration, /bucket_id='dlice-payment-assets'/i);
  assert.match(migration, /split_part\(p_qris_storage_path,'\/',1\)<>p_tenant_id::text/i);
  assert.match(migration, /reseller_payment_instructions_immutable/i);
  assert.match(migration, /revoke all on public\.reseller_payment_instructions from public,anon,authenticated/i);
});

test("Reseller instruction retrieval is branch-authorized and signed URL is short-lived", () => {
  assert.match(migration, /pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,p_branch_id\)/i);
  assert.match(edge, /pos_get_reseller_payment_instructions_atomic/i);
  assert.match(edge, /createSignedUrl\(String\(instructions\.qrisStoragePath\), 300\)/i);
});

const manualFinalizer = await readFile(
  new URL("../../supabase/migrations/20261129163650_pos_manual_approval_atomic_tender_finalize.sql", import.meta.url),
  "utf8",
);

test("manual Reseller approval atomically finalizes tender, receipt and audit", () => {
  assert.match(manualFinalizer, /pos_record_tender_atomic/);
  assert.match(manualFinalizer, /POS_MANUAL_PAYMENT_APPROVAL_FINALIZATION_FAILED/);
  assert.match(manualFinalizer, /pos_sale_receipts/);
  assert.match(manualFinalizer, /admin_audit_logs/);
  assert.match(manualFinalizer, /p_manual_approved_by/);
});

test("ERP POS only enables configured Reseller manual methods and submits proof without marking paid", () => {
  assert.match(ui, /refreshResellerManualPaymentOptions/);
  assert.match(ui, /pos-manual-payment/);
  assert.match(ui, /action:'submit'/);
  assert.match(ui, /idempotencyKey:"manual-"\+String\(d\.sale_id\)\.replaceAll/);
  assert.match(ui, /menunggu persetujuan petugas/i);
  assert.match(ui, /Transaksi belum berstatus lunas/);
});
