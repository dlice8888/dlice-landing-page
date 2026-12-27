import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const edge = await readFile(
  new URL("../../supabase/functions/pos-midtrans-webhook/index.ts", import.meta.url),
  "utf8",
);
const shared = await readFile(
  new URL("../../supabase/functions/_shared/midtrans-pos-webhook.mjs", import.meta.url),
  "utf8",
);
const provider = await readFile(
  new URL("../../supabase/functions/_shared/midtrans-provider.mjs", import.meta.url),
  "utf8",
);
const release = await readFile(
  new URL("../../docs/implementation/INTEGRATION_PROVIDER_RELEASE_GATES.md", import.meta.url),
  "utf8",
);

test("Midtrans webhook is signature-authenticated, non-browser, and server-scoped", () => {
  assert.match(edge, /req\.method !== "POST"/);
  assert.match(edge, /req\.headers\.get\("Origin"\)/);
  assert.match(edge, /MIDTRANS_SIGNATURE_SECRET_KEYS/);
  assert.match(edge, /applyMidtransNotification\(rawBody, signatureKeys/);
  assert.match(edge, /pos_apply_provider_event_atomic/);
  assert.match(edge, /Cache-Control.*no-store/);
  assert.match(shared, /verifyMidtransNotificationSignature/);
  assert.match(shared, /findPaymentIntent\(normalized\.orderId\)/);
  assert.match(shared, /amountIdr:intent\.amountIdr/);
  assert.match(shared, /payloadHash/);
  assert.match(provider, /SHA-512/);
  assert.match(release, /verify_jwt=false/);
});

test("Midtrans webhook rejects invalid signatures before payment intent lookup or RPC", () => {
  const signature = shared.indexOf("verifyMidtransNotificationSignature");
  const lookup = shared.indexOf("deps.findPaymentIntent", signature);
  const apply = shared.indexOf("deps.applyVerifiedProviderEventAtomically", lookup);
  assert.ok(signature >= 0 && lookup > signature && apply > lookup);
  assert.match(shared, /MIDTRANS_SIGNATURE_INVALID/);
  assert.match(shared, /POS_PAYMENT_INTENT_NOT_FOUND/);
});

test("Xendit provider remains development-key-only and disabled by default", async () => {
  const xendit = await readFile(
    new URL("../../src/providers/xendit-payout-v3.mjs", import.meta.url),
    "utf8",
  );
  assert.match(xendit, /enableTestNetwork/);
  assert.match(xendit, /xnd_development_/);
  assert.match(xendit, /test[- ]network/i);
  assert.match(release, /No live payout/);
});
