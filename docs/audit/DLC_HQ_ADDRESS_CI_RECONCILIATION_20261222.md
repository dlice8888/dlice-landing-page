# DLC-HQ Address, CI and Reconciliation Acceptance — 2026-12-22

## Scope and safety boundary

- Supabase target: Staging project `higoadrzxnhzbbwhdbmh`.
- Branch: `DLC-HQ`, ID `a536c3f4-668d-4877-91a9-e5df2bb7f2ac`.
- Production: audit-only; no Production mutation was performed.
- PR: #452, candidate code SHA before this report: `13afb324cb32d572b1cd65a4f590977651136118`.
- This report records an operational branch metadata correction and exact-head CI evidence. It does not authorize merge or release.

## Staging branch metadata correction

The user-provided DLC-HQ operating address was missing from `public.branches` (`address`, `city`, and `province` were NULL). Updated only the matching DLC-HQ row, guarded by its exact UUID, branch code, and prior `address IS NULL` condition.

Verified readback:
- Address: Cluster Andalas, Perumahan Bukit Baruga Jl. Tj. Pinang II No.5, Antang, Kec. Manggala, Kota Makassar, Sulawesi Selatan 90562.
- City: Makassar.
- Province: Sulawesi Selatan.
- Timezone: `Asia/Makassar`.
- Online orders: enabled.
- Pickup: enabled.
- Delivery: disabled.
- Branch-wide `daily_order_capacity`: NULL (intentionally; capacity is per SKU).
- Branch product daily capacity policy: 100 units per SKU, effective 2026-12-22, timezone `Asia/Makassar`.
- Updated at: `2026-12-22 15:14:09.331053+00`.

The address correction did not change order/payment records, policy capacity, or Production. Coordinates were not inferred or written.

## Exact-head CI evidence at `13afb324cb32d572b1cd65a4f590977651136118`

### Disposable migration replay — PASS

Workflow run: https://github.com/dlice8888/dlice-landing-page/actions/runs/51091868807

- All repository migrations applied to a disposable local Supabase database, including `20261222144721_dlc_hq_shared_daily_sku_capacity.sql`.
- PR36 receiver migration forced-failure rollback probe: PASS.
- PR36 refund semantics, dependencies, ACL/RLS and receiver rollback: PASS.
- Forward cash-tender migration drift repair probe: PASS.
- pgTAP: 73 files / 2,657 tests / Result PASS.
- Existing POS shift-close concurrency probe: two independent PostgreSQL sessions; exactly one close snapshot and one close audit event: PASS.
- Cash tender finalization/receipt/Finance journal/idempotency probe: PASS.
- POS/KDS tenant-scoped dispatch and no raw-material movement probe: PASS.
- Local HR onboarding, Owner bootstrap, and idempotent replay: PASS.
- Local supplier invoice intake idempotency and cross-tenant denial: PASS.
- Foreign-tenant/Finance PO positive path and cross-tenant denial: PASS.
- Disposable database was recreated cleanly after probes and stopped at job completion.

### CRM disposable replay — PASS

Workflow run: https://github.com/dlice8888/dlice-landing-page/actions/runs/51091868713

- Canonical migration replay and CRM schema verification: PASS.
- CRM, HR and eight-domain pgTAP workflow contracts: 73 files / 2,657 tests / Result PASS.
- Disposable database stopped and discarded.

### Other workflows

- Feature acceptance and Midtrans contracts: PASS.
- Kitchen KDS offline contracts: PASS.
- Free quality checks: PASS.
- Finance QA provisioning workflow reported success but its actual provisioning job was skipped; no QA Finance identity was provisioned.
- The Staging E6 fixture cleanup run had no jobs. The workflow source explicitly fails closed before Auth deletion until transaction cleanup and provenance-preserving reconciliation are implemented and verified. No Auth accounts were deleted.

## Capacity feature evidence boundary

The 17-assertion DLC-HQ capacity pgTAP contract passed in the full disposable replay. Earlier Staging transaction-scoped probes (rolled back) covered:
- online reservation + POS quantities at the 100-unit boundary;
- pending POS to paid business-date revalidation;
- processed-refund quota release;
- online checkout idempotency.

The current CI concurrency script tests POS shift close, not a simultaneous POS-vs-public-checkout SKU quota race. A dedicated two-session quota race test has NOT been run. Authenticated browser E2E and E6 have NOT been demonstrated. Therefore shared SKU capacity is not fully concurrency-accepted for release.

## Finance/payment reconciliation — read-only

Latest Staging readback:
- Six `payment_records`: 3 paid, 1 pending verification, 2 superseded; total nominal amount Rp1,320,000.
- Paid records: Rp660,000 total; no linked `payment_settlement_items`.
- Pending verification: Rp220,000; must not be booked as paid.
- Superseded attempts: Rp440,000; not additional receivables.
- `payment_settlements` contains 66 matched QA-only rows, 33 bank-transfer and 33 QRIS, all with provider reference `QA-NOT-A-REAL-SETTLEMENT`, total Rp3,960,000 gross/net. These are synthetic fixtures, not real receipts.
- Total settlement items: 66; linked distinct payment records: 0.

No real bank statement, deposit evidence, or provider settlement proof was introduced. No payment status, settlement, journal, or historical order was altered.

## Remaining release blockers

1. Dedicated concurrent POS-vs-online SKU capacity race: not run.
2. Authenticated browser E2E on the exact candidate preview: not run; no preview deployment was returned for this docs-only candidate SHA.
3. Finance reconciliation: real bank evidence and approved settlement/journal workflow still required for the Rp660,000 paid records; pending Rp220,000 remains unverified.
4. Staging QA identities and P01–P09: provisioning is skipped/not evidenced; no identity fabrication or SQL Auth metadata edits.
5. E6 authenticated transaction plus DB reconciliation: not achieved.
6. Security findings remain open: leaked-password protection disabled; authenticated SECURITY DEFINER warning for `public.pos_resolve_tenant_account_type(uuid)`; policy table RLS/no-policy INFO finding (direct client SELECT remains denied).
7. PR #452 remains OPEN / DRAFT / UNMERGED. Release flags remain closed.

## Conclusion

The branch address metadata is corrected and verified in Staging. Migration replay and the documented local contract/runtime probes pass at the exact candidate SHA. This is not a full release acceptance: the SKU quota cross-channel concurrency race, authenticated E2E, P01–P09, real Finance reconciliation and E6 remain outstanding. Production was not changed.
