# Midtrans POS → Finance Simulation

## Purpose

Run a deterministic local simulation before connecting Midtrans sandbox credentials or mutating Supabase staging. This simulation uses a fake Snap HTTP response and in-memory POS/Finance persistence. It performs no network calls, no real payment, no Supabase writes and no production activity.

## Run

```sh
node scripts/run-midtrans-pos-finance-simulation.mjs
```

## Scenario

1. Create one server-priced POS payment intent for Rp125.000.
2. Fake Snap endpoint returns a simulated token and sandbox redirect URL.
3. Verify idempotent intent creation.
4. Send a pending notification and assert no paid tender is created.
5. Send a valid signed settlement notification.
6. Replay the exact notification and assert one tender, one immutable receipt and one sale journal posting only.
7. Reconcile settlement: gross Rp125.000, simulated fee Rp2.500, net Rp122.500, variance Rp0.
8. Assert Finance debits equal credits.
9. Reject invalid signature, amount mismatch and order mismatch without financial side effects.
10. Exercise tenant/branch denial and separate cash vs Midtrans tender totals.

## Explicit limits

- These are deterministic contract/simulation tests, not a real Midtrans sandbox payment.
- In-memory state is not durable DB evidence.
- Tenant/branch negative check is a model assertion, not authenticated RLS proof.
- Finance journal is a simulated double-entry ledger, not a posting into the staging Finance schema.
- No authenticated E6 status is claimed until Edge Function, atomic RPCs, migrations, authenticated sessions and staging reconciliation pass.
