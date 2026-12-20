# Inventaris PR Closed-Unmerged #71–379 — 21 Desember 2026

Repository: `dlice8888/dlice-landing-page`  
Sumber: GitHub Pull Requests API (state=closed, halaman 1–3) dan daftar branch aktif (4 halaman).  
Cakupan: PR aktual #71 sampai #379, status closed dan belum merged.

## Hasil inventaris

- **86 PR closed-unmerged** ditemukan dalam rentang #71–379.
- **86/86 branch head masih ada** pada repository saat pemeriksaan.
- Keberadaan branch tidak berarti PR layak dibuka kembali. Keputusan reopen memerlukan pembuktian bahwa delta unik masih dibutuhkan, belum masuk ke implementasi kanonis, dan memiliki tes yang dapat dijalankan.
- Semua item ditahan pada status `REVIEW_REQUIRED` sampai perbandingan file/migrasi/test selesai. Tidak ada reopen atau close massal.

## Daftar branch dan kandidat

| PR | Judul | Head branch | Head SHA | Base | Branch ada | Disposisi |
|---:|---|---|---|---|---|---|
| #71 | ci(security): externalize and validate staging tenant fixtures | `fix/staging-tenant-fixtures-20261103` | `d8bc78dcb4ff` | `staging` | YA | REVIEW_REQUIRED |
| #73 | Audit/branch cleanup 20261113 | `audit/branch-cleanup-20261113` | `48f43c12a309` | `main` | YA | REVIEW_REQUIRED |
| #74 | Staging | `staging` | `4a13e70ce29e` | `main` | YA | REVIEW_REQUIRED |
| #76 | feat(erp): add owner command-center summary | `feat/erp-command-center-foundation` | `2e3a08605af0` | `staging` | YA | REVIEW_REQUIRED |
| #77 | fix(branch-ops): make checklist audits atomic | `fix/branch-checklist-audit-atomicity-20261114` | `feabc44068b8` | `staging` | YA | REVIEW_REQUIRED |
| #79 | Feat/enterprise fnb os integration | `feat/enterprise-fnb-os-integration` | `8f31f6d201e7` | `main` | YA | REVIEW_REQUIRED |
| #80 | docs(release): record verified staging execution baseline | `docs/staging-execution-baseline-20261117` | `394f33ef0441` | `staging` | YA | REVIEW_REQUIRED |
| #82 | docs(release): normalize staging evidence whitespace | `docs/reconcile-tenant-evidence-20261118` | `d5415d562726` | `staging` | YA | REVIEW_REQUIRED |
| #83 | fix(security): fail closed on missing tenant probe inputs | `fix/p0-tenant-isolation-preflight-20261118` | `b3121406d00f` | `staging` | YA | REVIEW_REQUIRED |
| #85 | fix(security): scope inventory reads to authorized branch | `fix/tenant-scoped-inventory-read-20261118` | `63575c051112` | `staging` | YA | REVIEW_REQUIRED |
| #86 | fix(authz): distinguish branch workers from admin profiles | `fix/tenant-worker-profile-role-20261118` | `eeda0bdd715d` | `staging` | YA | REVIEW_REQUIRED |
| #87 | test(security): verify ordinary worker identity and masked P03 evidence | `test/tenant-p03-worker-identity-evidence-20261118` | `a44f27117c33` | `staging` | YA | REVIEW_REQUIRED |
| #93 | fix(ci): validate inline ES modules without rejecting top-level await | `fix/staging-module-inline-contract-20261118` | `b29400631b1b` | `staging` | YA | REVIEW_REQUIRED |
| #95 | fix(staging): align tenant isolation roles and E2E config | `fix/staging-tenant-p03-role-and-env-reconciliation-20261119` | `785be6a5a7eb` | `staging` | YA | REVIEW_REQUIRED |
| #101 | fix(db): restore exact applied FK index migration source | `reconcile/recovered-migration-source-20261022140302-20261120` | `064afe2c4b05` | `staging` | YA | REVIEW_REQUIRED |
| #108 | docs(audit): add full PR history and file-overlap inventory | `docs/pr-history-inventory-20261120` | `cd6649da7765` | `staging` | YA | REVIEW_REQUIRED |
| #109 | security(stock): enforce same-tenant stock transfers | `security/stock-transfer-same-tenant-20261120` | `9cfe616bd957` | `staging` | YA | REVIEW_REQUIRED |
| #112 | security(db): require boolean platform_owner metadata in service RPCs | `security/owner-metadata-boolean-hardening-20261120` | `82edeeb84833` | `staging` | YA | REVIEW_REQUIRED |
| #113 | security(ci): prevent scheduled staging E2E mutation bypass | `security/disable-unconfirmed-staging-schedules-20261120` | `259eb5995618` | `main` | YA | REVIEW_REQUIRED |
| #114 | test(security): carry forward PR31 cross-module tenant acceptance | `test/carry-forward-pr31-cross-module-boundaries-20261120` | `0cb3bee1a00b` | `staging` | YA | REVIEW_REQUIRED |
| #115 | Staging | `staging` | `96e6c50f74f8` | `main` | YA | REVIEW_REQUIRED |
| #116 | Backup/OIDC stacked before rebase 20261120 | `backup/oidc-stacked-before-rebase-20261120` | `67af978eca05` | `main` | YA | REVIEW_REQUIRED |
| #122 | [STAGING] Add covering indexes for 26 foreign-key performance findings | `perf/index-foreign-keys-unused-review-20261121` | `5aff3ee7f458` | `staging` | YA | REVIEW_REQUIRED |
| #123 | [STAGING] Make public online checkout idempotent across retries | `feat/online-order-idempotency-20261121` | `9024f2ce6067` | `staging` | YA | REVIEW_REQUIRED |
| #124 | [STAGING] Add free breached-password checks to official password flows | `feat/free-breached-password-guard-20261121` | `a74200d60d6a` | `staging` | YA | REVIEW_REQUIRED |
| #125 | [STAGING] Add unpaid-order expiry and payment-attempt compensation | `feat/order-expiry-payment-lifecycle-20261121` | `1c97dd74ac3e` | `staging` | YA | REVIEW_REQUIRED |
| #126 | [STAGING] Add direct-client tenant RLS contract tests | `feat/tenant-direct-client-rls-contract-20261121` | `1b0b95211a88` | `staging` | YA | REVIEW_REQUIRED |
| #139 | [STAGING] Require boolean platform_owner metadata and current JWT role claims | `security/rebased-owner-metadata-boolean-20261124` | `b367c785c304` | `staging` | YA | REVIEW_REQUIRED |
| #140 | [STAGING] Refresh 189-feature FnB OS audit and gap register | `audit/189-feature-status-refresh-20261124` | `1843165d2dc4` | `staging` | YA | REVIEW_REQUIRED |
| #143 | [P1] Implement POS split tender, hold/resume and immutable receipts | `feat/pos-checkout-lifecycle-20261124` | `0e3539b02c65` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #144 | Feat/eight domain workflow kernel 20261125 | `feat/eight-domain-workflow-kernel-20261125` | `e3be1de143bd` | `staging` | YA | REVIEW_REQUIRED |
| #145 | Feat: transactional orchestration for eight priority FnB domains | `feat/eight-domain-transactional-workflows-20261125` | `44e95def981f` | `feat/eight-domain-workflow-kernel-20261125` | YA | REVIEW_REQUIRED |
| #147 | docs(audit): reconcile 189-feature PRD matrix with current evidence | `audit/fnb-os-prd-reconciliation-20261125` | `4deeec469fba` | `staging` | YA | REVIEW_REQUIRED |
| #151 | Fix CRM financial close review SQL syntax | `fix/crm-close-review-sql-paren-20261127` | `2d3d02748c5c` | `feat/eight-domain-transactional-workflows-20261125` | YA | REVIEW_REQUIRED |
| #152 | [STAGING] Official eight-domain migrations and ACL hardening | `feat/eight-domain-official-migrations-20261127` | `3dda8d1c6dce` | `feat/eight-domain-transactional-workflows-20261125` | YA | REVIEW_REQUIRED |
| #161 | feat(pos): integrate split tender checkout and offline replay | `feat/pos-split-tender-ui-20261128` | `83d4e1afb767` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #165 | [Draft] Fix Executive sales provenance and approval migration replay | `fix/executive-sales-approval-contracts-20261129` | `a02450398eac` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #168 | docs(audit): reconcile live FnB OS evidence across GitHub, Supabase and Vercel | `audit/live-fnb-os-total-20261129` | `4258b94526d7` | `staging` | YA | REVIEW_REQUIRED |
| #172 | test: align POS receipt contract with atomic checkout | `fix/pr164-pos-receipt-edge-contract-20261129` | `38fd0d7866fe` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #173 | feat: add tenant-scoped CRM customer segmentation engine | `feat/crm-customer-segmentation-20261129` | `48cb20a77b50` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #174 | feat: add tenant-scoped CRM customer segmentation engine | `feat/crm-segmentation-atomic-rpc-20261129` | `338d8f0a00fa` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #175 | feat: implement tenant-scoped purchase order approval policy | `feat/procurement-po-approval-20261129` | `680949d3f05e` | `feat/executive-pos-order-workflows-20261128` | YA | REVIEW_REQUIRED |
| #177 | docs(audit): enforce six-gate evidence acceptance across PRD features | `feat/feature-evidence-six-gate-contract-20261129` | `c2dd03688396` | `main` | YA | REVIEW_REQUIRED |
| #180 | feat(pos): centralize bank transfer and QRIS manual payments at HQ | `feat/hq-centralized-manual-pos-payments-20261130` | `03f287d4a522` | `staging` | YA | REVIEW_REQUIRED |
| #182 | audit(pos): add read-only Midtrans pending reconciliation | `audit/midtrans-readonly-reconciliation-20261130` | `7aa845f7eed5` | `feat/hq-manual-payment-pos-20261130` | YA | REVIEW_REQUIRED |
| #183 | audit(pos): add read-only Midtrans pending reconciliation | `audit/midtrans-readonly-reconciliation-20261130-v2` | `ce2ec718406a` | `feat/hq-manual-payment-pos-20261130` | YA | REVIEW_REQUIRED |
| #186 | test: reconcile POS cash drawer before shift close | `feat/pos-cash-reconciliation-e2e-20261201` | `abfb1b0779fc` | `staging` | YA | REVIEW_REQUIRED |
| #187 | feat(pos): enforce E6 cash reconciliation before shift close | `feat/pos-cash-reconciliation-e6-20261202` | `cd962593c13e` | `staging` | YA | REVIEW_REQUIRED |
| #188 | test(pos): prove cash reconciliation before staging shift close | `fix/pos-cash-e2e-from-staging-20261203` | `464296571066` | `staging` | YA | REVIEW_REQUIRED |
| #189 | docs: reconcile staging migration provenance inventory | `audit/migration-provenance-reconciliation-20261203` | `7195b1479055` | `staging` | YA | REVIEW_REQUIRED |
| #190 | feat: consume POS stock from tenant-scoped recipe BOM | `feat/pos-tenant-recipe-bom-20261203` | `11ba6aa1bf84` | `fix/pos-cash-e2e-from-staging-20261203` | YA | REVIEW_REQUIRED |
| #200 | feat(tenancy): audited membership permissions and stable Reseller E6 | `fix/reseller-e6-stable-fixtures-20261203` | `21662f8e7e63` | `staging` | YA | REVIEW_REQUIRED |
| #223 | fix(payments): track read-only Midtrans status audit source | `fix/track-midtrans-status-audit-source-20261205` | `d003089b64a4` | `staging` | YA | REVIEW_REQUIRED |
| #230 | Draft: atomic HR employee onboarding and lifecycle governance tests | `feat/hr-employee-onboarding-atomic-20261206` | `91c9f940c81a` | `staging` | YA | REVIEW_REQUIRED |
| #231 | Draft: atomic POS fulfillment lifecycle and E6 staging coverage | `feat/pos-sale-fulfillment-lifecycle-e6-20261206` | `06ad1b195cd8` | `staging` | YA | REVIEW_REQUIRED |
| #233 | fix(db): align procurement migration filename with staging ledger | `fix/align-procurement-migration-version-20261206` | `9caf944fc697` | `staging` | YA | REVIEW_REQUIRED |
| #250 | feat(delivery): add audited branch-scoped private proof retrieval | `feat/delivery-proof-private-access` | `a665e873a055` | `staging` | YA | REVIEW_REQUIRED |
| #252 | feat(delivery): add audited branch-scoped private proof retrieval | `feat/delivery-proof-private-access-rebased` | `2223770317bc` | `staging` | YA | REVIEW_REQUIRED |
| #277 | Test/reseller authenticated order e2e 20261211 | `test/reseller-authenticated-order-e2e-20261211` | `b3f638de5c9c` | `main` | YA | REVIEW_REQUIRED |
| #289 | Quality / Compliance / Security — canonical 18-domain ownership and E6 acceptance | `reconcile/canonical-18-domains-20261212` | `8ac9a9b67af5` | `staging` | YA | REVIEW_REQUIRED |
| #290 | Refactor/canonical reusable contract jobs | `refactor/canonical-reusable-contract-jobs` | `6ede67f7ccd1` | `main` | YA | REVIEW_REQUIRED |
| #291 | Admin & Access Control — canonical tenant and role naming | `chore/staging-canonical-role-naming-20261213` | `91522dfae856` | `staging` | YA | REVIEW_REQUIRED |
| #292 | Quality / Migration Provenance — restore applied sources and repair security replay | `fix/security-pgtap-exact-head-20261214` | `b06bfebdd173` | `staging` | YA | REVIEW_REQUIRED |
| #293 | Order Management — seven-gap implementation contract and readiness | `prep/order-management-gap-contracts-20261214` | `c862ad85f0b4` | `staging` | YA | REVIEW_REQUIRED |
| #294 | Order Management — seven-gap implementation contract and readiness | `prep/order-management-gap-contracts-current-staging-20261214` | `b107d960b7ec` | `staging` | YA | REVIEW_REQUIRED |
| #297 | test(security): repair pgTAP ACL and hardening contracts | `fix/acl-pgtap-runner-contract-20261214` | `46978ff7f6d5` | `staging` | YA | REVIEW_REQUIRED |
| #298 | test(inventory): enforce warehouse and stock ACL boundaries | `forward/inventory-acl-boundary-acceptance-20261214` | `d66ba254c811` | `staging` | YA | REVIEW_REQUIRED |
| #303 | Kitchen: bridge Finished Goods movements to Inventory v2 | `forward/kitchen-finished-goods-inventory-bridge-20261215` | `2b9028167d12` | `forward/inventory-replenishment-request-20261215` | YA | REVIEW_REQUIRED |
| #304 | feat(procurement): harden requisitions with tenant-scoped database ACL | `forward/procurement-tenant-scoped-requisition-20261215` | `635ec406f126` | `forward/kitchen-ticket-production-batch-link-20261215` | YA | REVIEW_REQUIRED |
| #305 | feat(kitchen): link KDS ticket items to production batches | `forward/kitchen-ticket-production-batch-link-20261215` | `6e33761c3f9a` | `forward/kitchen-finished-goods-inventory-bridge-20261215` | YA | REVIEW_REQUIRED |
| #307 | feat(procurement): integrate tenant-scoped requisitions after Kitchen production-batch link | `integrate/procurement-after-kitchen-20261215` | `d55f2586e9e2` | `forward/kitchen-ticket-production-batch-link-20261215` | YA | REVIEW_REQUIRED |
| #308 | fix(procurement): verified Platform Owner requisition scope | `fix/procurement-platform-owner-scope-20261215` | `2175c2900f46` | `integrate/procurement-after-kitchen-20261215` | YA | REVIEW_REQUIRED |
| #309 | Procurement & Supplier — PO Receiving, Inventory v2 Posting & Reconciliation | `fix/p2p-receiving-inventory-v2-20261216` | `3164bd649e99` | `fix/procurement-platform-owner-scope-20261215` | YA | REVIEW_REQUIRED |
| #315 | Kitchen & Production — Finished Goods bridge and KDS production batch | `domain/kitchen-production-20261216` | `b2e0ebf68078` | `staging` | YA | REVIEW_REQUIRED |
| #316 | Procurement & Supplier — requisition, invoice evidence and receiving | `domain/procurement-supplier-stacked-20261216` | `0dfa849a6f8e` | `domain/kitchen-production-20261216` | YA | REVIEW_REQUIRED |
| #340 | Domain 11 — Finance & Accounting: historical Cash adjustment approval | `domain/finance-accounting-owner-20261216` | `f840a426c8e0` | `staging` | YA | REVIEW_REQUIRED |
| #341 | Domain 11 — Finance & Accounting: historical Cash adjustment approval | `domain/finance-accounting-owner-20261216-v2` | `1d026bbd20a8` | `staging` | YA | REVIEW_REQUIRED |
| #343 | Domain 15 — Admin & Access Control: default table/sequence ACL hardening | `domain/admin-access-control-owner-20261216-v1` | `e81925c60510` | `staging` | YA | REVIEW_REQUIRED |
| #344 | Domain 03 — Order Management: queue, failover, idempotency & timeline | `domain/order-management-owner-20261216-v1` | `ef227af88667` | `staging` | YA | REVIEW_REQUIRED |
| #347 | Admin & Access Control — canonical default ACL owner port | `domain/admin-access-control-owner-20261217-v2` | `77507815a672` | `staging` | YA | REVIEW_REQUIRED |
| #354 | audit: classify 614 PR36 SQL occurrences | `audit/sql-occurrence-classification-553e0b4e` | `e291ef65a1a3` | `staging` | YA | REVIEW_REQUIRED |
| #360 | test(db): exact-head PR36 replacement replay and rollback gate | `qa/pr36-replace-replay-553e0b4e-20261219` | `76f12b6ecdb2` | `staging` | YA | REVIEW_REQUIRED |
| #368 | ci(security): enable P01-P09 acceptance on Staging | `ci/enable-staging-p01-p09-trigger-20261219` | `036e1f155eea` | `staging` | YA | REVIEW_REQUIRED |
| #371 | test: replay the two pending Owner pricing and reseller catalog migrations | `qa/staging-167-migration-replay-20261219` | `30cb1f189ecc` | `staging` | YA | REVIEW_REQUIRED |
| #377 | fix(finance): enforce tenant attribution on POS journal writes | `fix/finance-journal-tenant-attribution-20261220` | `6745e6c54fbb` | `staging` | YA | REVIEW_REQUIRED |
| #379 | docs(audit): reconcile current Staging integration and migration blockers | `audit/staging-integration-reconciliation-20261220` | `87789f07e274` | `staging` | YA | REVIEW_REQUIRED |

## Aturan disposisi

1. **REOPEN** hanya jika terdapat fungsi, migrasi, ACL/RLS, atau tes unik yang belum masuk ke Staging dan masih sesuai arsitektur aktif.
2. **SUPERSEDED_CANDIDATE** jika delta unik sudah dipindahkan ke PR kanonis atau migration source aktif; perlu exact file/test verification sebelum penutupan.
3. **CLOSE_OBSOLETE** hanya setelah seluruh delta unik, dependensi, dan tes terbukti tercakup di pengganti.
4. **KEEP_CLOSED** untuk eksperimen, dokumentasi historis, cabang stack lama, atau perubahan yang tidak lagi sesuai arsitektur; tetap simpan provenance.
5. Branch yang masih hidup tidak boleh dihapus sebelum keputusan PR dan kebutuhan rollback/provenance disahkan.

## Sampel hasil pembuktian file-level

- PR #71: migration lama memiliki bootstrap tenant-owner dan workflow audit; Staging saat ini memiliki bootstrap kanonis `dlice_bootstrap_initial_owner`, `dlice_create_tenant_with_owner`, serta `erp_create_warehouse_with_audit`. Jalur PO juga telah berkembang menjadi workflow Procurement atomik. Perlu pemeriksaan lengkap setiap aksi/tes sebelum diberi status superseded final.
- PR #77: migrasi dan fungsi checklist lama telah digantikan implementasi kanonis `dlice_manage_branch_checklist` pada migration `20261124121032_atomic_branch_checklist_audit.sql`, beserta tes branch-checklist.
- PR #109: pembatasan transfer satu tenant telah masuk ke migration `20261124121046_enforce_same_tenant_stock_transfers.sql`.
- PR #112: hardening metadata boolean Owner telah masuk ke migration `20261124121039_harden_owner_metadata_boolean.sql`.
- PR #377: tenant attribution journal telah masuk ke migration kanonis `20261220145758_finance_pos_journal_tenant_attribution.sql`; Staging menambahkan pembatasan ACL yang lebih ketat.
- PR #371: delta tes Owner pricing/reseller dipindahkan ke `supabase/tests/owner_price_reseller_mapping.test.sql`; replay migrasi lengkap masih menunggu hasil workflow.
- PR #368: usulan push-trigger P01–P09 tidak dipertahankan karena melanggar kebijakan workflow mutasi/manual gate; workflow tetap manual-only.

**Peringatan:** daftar ini adalah inventaris branch dan seleksi awal, bukan sertifikasi bahwa semua 86 PR sudah ditinjau semantik. Kolom disposisi sengaja belum mengklaim obsolete/superseded tanpa bukti per-file.
