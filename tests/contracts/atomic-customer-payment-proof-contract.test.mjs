import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const edge = readFileSync("supabase/functions/dlice-orders/index.ts", "utf8");
const migration = readFileSync("supabase/migrations/20261220153902_atomic_customer_payment_proof.sql", "utf8");
const archivedMigration = readFileSync("docs/migration-source-archive/20261220/20261220170000_atomic_customer_payment_proof.sql", "utf8");
const lifecycleMigration = readFileSync("supabase/migrations/20261220161300_order_reservation_expiry_and_late_payment_guard.sql", "utf8");
const checkout = readFileSync("index.html", "utf8");

test("customer proof handler uses one atomic database RPC instead of split writes", () => {
  const start = edge.indexOf('if (action === "declare-payment" || action === "upload-proof")');
  const declaration = edge.indexOf('if (action === "declare-payment")', start);
  const uploadStart = edge.indexOf("const path = `${order.id}/", declaration);
  const end = edge.indexOf('Bukti tersimpan secara privat dan menunggu verifikasi admin.', uploadStart);
  assert.notEqual(start, -1);
  assert.notEqual(declaration, -1);
  assert.notEqual(uploadStart, -1);
  assert.notEqual(end, -1);
  const guard = edge.slice(start, declaration);
  const handler = edge.slice(uploadStart, end + 100);
  assert.match(guard, /upload_request_id/);
  assert.match(handler, /submit_customer_payment_proof_atomic/);
  assert.match(handler, /p_order_id:\s*order\.id/);
  assert.match(handler, /p_upload_key:/);
  assert.match(handler, /if \(proofError \|\| !proofResult\?\.ok\)/);
  assert.match(handler, /commitLookupError/);
  assert.match(handler, /if \(commitLookupError\)[\s\S]*?return fail/);
  assert.match(handler, /if \(committedProof\)[\s\S]*?return json/);
  assert.match(handler, /storage\.from\("dlice-payment-proofs"\)\.remove\(\[path\]\)/);
  assert.doesNotMatch(handler, /admin\.from\("payment_records"\)\.(insert|update)/);
  assert.doesNotMatch(handler, /admin\.from\("order_reservations"\)\.update/);
  assert.doesNotMatch(handler, /admin\.from\("orders"\)\.update/);
});

test("canonical migration source is byte-identical to the archived filename", () => {
  assert.equal(migration, archivedMigration);
});

test("database RPC serializes proof/expiry and records one atomic audit trail", () => {
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.submit_customer_payment_proof_atomic/);
  assert.match(migration, /SECURITY INVOKER/);
  assert.match(migration, /SET search_path TO ''/);
  assert.match(migration, /FROM public\.orders[\s\S]*?FOR UPDATE/);
  assert.match(migration, /FROM public\.order_reservations[\s\S]*?FOR UPDATE/);
  assert.match(migration, /CREATE UNIQUE INDEX IF NOT EXISTS payment_records_proof_upload_key_uidx/);
  assert.match(migration, /INSERT INTO public\.order_status_history/);
  assert.match(migration, /INSERT INTO public\.admin_audit_logs/);
  assert.match(migration, /state_version = v_order\.state_version \+ 1/);
  assert.match(migration, /REVOKE ALL ON FUNCTION public\.submit_customer_payment_proof_atomic[\s\S]*?FROM PUBLIC, anon, authenticated/);
  assert.match(migration, /GRANT EXECUTE ON FUNCTION public\.submit_customer_payment_proof_atomic[\s\S]*?TO service_role/);
});

test("customer browser reuses one upload request UUID until success", () => {
  assert.match(checkout, /proofUploadFileFingerprint!==proofFileFingerprint/);
  assert.match(checkout, /activeOrder\.proofUploadRequestId=crypto\.randomUUID\(\)/);
  assert.match(checkout, /upload_request_id:activeOrder\.proofUploadRequestId/);
  assert.match(checkout, /activeOrder\.proofUploadRequestId=null/);
  assert.match(checkout, /activeOrder\.proofUploadFileFingerprint=null/);
});

test("orphan cleanup is bounded and only removes unreferenced old objects", () => {
  assert.match(edge, /const cleanupOrphanPaymentProofs = async/);
  assert.match(edge, /Date\.now\(\) - 60 \* 60 \* 1000/);
  assert.match(edge, /storage\.list\(orderId/);
  assert.match(edge, /select\("proof_storage_path"\)/);
  assert.match(edge, /storage\.remove\(orphans\)/);
  assert.match(edge, /await cleanupOrphanPaymentProofs\(order\.id\)/);
});

test("legacy payment declaration endpoint is read-only after atomic proof submission", () => {
  const start = edge.indexOf('if (action === "declare-payment")');
  const end = edge.indexOf('if (!allStillActive && !reservations.every', start);
  assert.notEqual(start, -1);
  assert.notEqual(end, -1);
  const handler = edge.slice(start, end);
  assert.match(handler, /proofStateCommitted/);
  assert.match(handler, /payment_declared_at/);
  assert.doesNotMatch(handler, /admin\.from\("order_reservations"\)\.update/);
  assert.doesNotMatch(handler, /admin\.from\("orders"\)\.update/);
  assert.doesNotMatch(handler, /admin\.from\("order_status_history"\)\.insert/);
});

test("expired reservations are released safely and late payment cannot revive cancelled orders", () => {
  assert.match(lifecycleMigration, /CREATE OR REPLACE FUNCTION public\.expire_stale_order_reservations/);
  assert.match(lifecycleMigration, /SECURITY DEFINER[\s\S]*?SET search_path TO ''/);
  assert.match(lifecycleMigration, /FOR UPDATE OF o SKIP LOCKED/);
  assert.match(lifecycleMigration, /status = 'pending_verification'[\s\S]*?NOT EXISTS/);
  assert.match(lifecycleMigration, /status = 'expired'/);
  assert.match(lifecycleMigration, /capacity_released_at/);
  assert.match(lifecycleMigration, /cron\.schedule\([\s\S]*?\* \* \* \* \*/);
  assert.match(lifecycleMigration, /REVOKE ALL ON FUNCTION public\.expire_stale_order_reservations[\s\S]*?FROM PUBLIC, anon, authenticated/);
  assert.match(lifecycleMigration, /v_operational_status IN \('cancelled','completed'\)/);
  assert.match(lifecycleMigration, /v_fulfillment_status IN \('failed','cancelled','fulfilled'\)/);
  assert.match(lifecycleMigration, /status = 'held_for_verification'/);
});
