# Delivery proof migration source/history reconciliation — 2026-12-09

## Staging evidence

The staging Supabase project `higoadrzxnhzbbwhdbmh` records migration version `20261209182140` with name `delivery_proof_private_bucket`. The migration was applied once through the Supabase migration application workflow; the private bucket configuration was subsequently verified as `public=false`, 5 MiB maximum, and restricted to JPEG, PNG, and WebP.

## Source correction

The repository previously tracked the same SQL under `20261208150000_delivery_proof_private_bucket.sql`, which did not match the version recorded in staging. This change moves the byte-identical SQL source to `20261209182140_delivery_proof_private_bucket.sql` and updates its contract test. No DDL is replayed and no migration-history table is edited.

## Remaining acceptance

- Exact-head quality checks and disposable migration replay must pass.
- Authenticated delivery proof upload, metadata/audit persistence, signed retrieval, and cross-branch denial still require staging E2E evidence.
- No release gate is changed by this source-only reconciliation.
