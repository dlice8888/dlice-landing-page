# Exact PR delta, migration de-duplication and workflow reconciliation — 16 Dec 2026

Repository: `dlice8888/dlice-landing-page`  
Comparison baseline: Staging commit `2f884582d8c7825cbfbec937642c551e1596d86b`.  
Supabase Staging project: `higoadrzxnhzbbwhdbmh`.

## Executive result

- 34 open PRs were compared to the exact Staging tree by Git blob SHA, not Git merge-base summaries.
- **635** file-level deltas exist across those 34 PRs; 578 distinct blob SHAs.
- **117** paths are changed in more than one open PR. Of these, **36** are byte-identical shared paths and **81** have conflicting content SHAs. These conflicts must be reconciled by domain/hunk; no umbrella PR can be merged wholesale.
- **74** candidate migration path deltas were identified. They are not 74 unique migrations.
- There are **19** exact migration-related blob groups in the candidate branches. **16 groups involve executable migration paths**; 3 of those groups also include an identical archive copy under `docs/audits/migration-source-archive/`. The remaining 13 groups contain only executable migration paths.
- **8 PR-specific path changes affect 6 migration versions already applied in Staging**. These are source rewrites of applied migrations and must not be merged over the Staging source.
- Staging migration source/history remains **157/157**: zero source-only versions, zero applied-without-source versions, zero duplicate version prefixes.
- Staging currently has **34 workflow YAML files**. The 18-domain workflow target is not met. Workflow deletion is blocked pending preservation of required-check contexts; branch-protection read returned 403 and no repository rulesets were surfaced by the connected GitHub integration.

## Exact file delta by current open PR

Counts are exact path-level differences between each PR head tree and the baseline Staging tree. They are not additive unique code ownership because shared paths can overlap and conflict.

| PR | Unique file deltas | Migration deltas | Workflow deltas | Test deltas |
|---:|---:|---:|---:|---:|
| #246 | 0 | 0 | 0 | 0 |
| #306 | 4 | 0 | 1 | 3 |
| #284 | 30 | 5 | 1 | 17 |
| #287 | 6 | 0 | 0 | 4 |
| #216 | 9 | 1 | 2 | 5 |
| #285 | 18 | 1 | 3 | 8 |
| #221 | 4 | 0 | 0 | 1 |
| #288 | 10 | 0 | 1 | 2 |
| #279 | 11 | 0 | 3 | 3 |
| #160 | 5 | 0 | 0 | 3 |
| #164 | 81 | 10 | 4 | 36 |
| #162 | 68 | 0 | 1 | 22 |
| #278 | 9 | 6 | 1 | 1 |
| #217 | 113 | 21 | 22 | 52 |
| #238 | 1 | 0 | 1 | 0 |
| #146 | 22 | 0 | 2 | 12 |
| #280 | 2 | 0 | 0 | 1 |
| #127 | 13 | 3 | 2 | 4 |
| #123 | 8 | 1 | 2 | 2 |
| #215 | 17 | 2 | 3 | 8 |
| #163 | 15 | 1 | 1 | 6 |
| #181 | 47 | 13 | 2 | 12 |
| #161 | 6 | 0 | 1 | 1 |
| #117 | 56 | 4 | 12 | 25 |
| #225 | 25 | 4 | 3 | 13 |
| #222 | 1 | 0 | 0 | 1 |
| #223 | 3 | 0 | 1 | 1 |
| #177 | 1 | 0 | 0 | 0 |
| #167 | 4 | 0 | 2 | 2 |
| #150 | 17 | 0 | 1 | 5 |
| #111 | 11 | 1 | 2 | 3 |
| #71 | 8 | 1 | 2 | 2 |
| #107 | 6 | 0 | 2 | 1 |
| #104 | 4 | 0 | 1 | 1 |

## Shared file conflicts

- Shared paths: 117
- Byte-identical shared paths: 36
- Conflicting shared paths: 81
- Examples include `supabase/functions/dlice-orders/index.ts` (19 PRs, 18 distinct SHAs), `tests/contracts/tenant-runtime-probe-contract.test.mjs` (12 PRs, 12 SHAs), `scripts/staging-release-contract-tests.mjs` (9 PRs, 9 SHAs), `.github/workflows/quality-checks.yml` (17 PRs, 17 SHAs), and `.github/workflows/disposable-migration-replay.yml` (8 PRs, 7 SHAs). These files require explicit hunk-level/domain reconciliation.

## Exact duplicate executable migration blobs

The following are byte-identical across candidate PR branches. Keep one domain-owned copy only; do not apply duplicate versions.

| Blob SHA | PRs / paths |
|---|---|
| `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` | #284: `20261205100000_pos_historical_cash_finance_approval_gate.sql`<br>#216: `20261205100000_pos_historical_cash_finance_approval_gate.sql`<br>#278: `20261205100000_pos_historical_cash_finance_approval_gate.sql` |
| `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` | #164: `20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql`<br>#217: `20261130102000_pos_cash_tender_receipt_finance_finalization.sql`<br>#181: `20261130102000_pos_cash_tender_receipt_finance_finalization.sql` |
| `89af45d083c8ab02fabac72734c47674b4fc2d2e` | #164: `20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql`<br>#217: `20261130102500_kds_ticket_item_tenant_scope.sql`<br>#181: `20261130102500_kds_ticket_item_tenant_scope.sql` |
| `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` | #164: `20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql`<br>#217: `20261130103000_admin_profile_audited_security_definer_owner_guard.sql`<br>#181: `20261130103000_admin_profile_audited_security_definer_owner_guard.sql` |
| `096ff7715546cf97e3442e4dfd0def1b259524a8` | #278: `20261205120000_harden_historical_cash_backfill_source_evidence.sql`<br>#215: `20261205120000_harden_historical_cash_backfill_source_evidence.sql` |
| `6ad7d91128f28b526c5d786626af643101526890` | #278: `20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql`<br>#215: `20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql` |
| `27b44a8a6832882fc05092a818f7c67147d7a034` | #278: `20261205165400_procurement_supplier_invoice_intake.sql`<br>#225: `20261205165400_procurement_supplier_invoice_intake.sql` |
| `987b2403180b20316d98105775b2952d9cf1c63b` | #278: `20261205173000_procurement_supplier_three_way_ap.sql`<br>#225: `20261205173000_procurement_supplier_three_way_ap.sql` |
| `10990bdb8f1b5d07f0604bb05fe9cfdd2354b97d` | #278: `20261205174500_procurement_supplier_payment_settlement.sql`<br>#225: `20261205174500_procurement_supplier_payment_settlement.sql` |
| `622999519057e4d563faf9faa44e4cb473e57b52` | #217: `20261129153600_pos_manual_approval_atomic_tender_finalize.sql`<br>#181: `20261129153600_pos_manual_approval_atomic_tender_finalize.sql` |
| `0b7236e8ff2843f93e14ef97d10649d62b534539` | #217: `20261130110000_tenant_invite_auth_lookup_security_definer.sql`<br>#181: `20261130110000_tenant_invite_auth_lookup_security_definer.sql` |
| `d0d0423e64be5008a9b8b194e8846f5aeadda89b` | #217: `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql`<br>#181: `20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql` |
| `dab97952c1b1818c64c00b62fb0535b1894b27b8` | #117: `20261120140000_staging_machine_session_issuance_audit.sql`<br>#111: `20261120140000_staging_machine_session_issuance_audit.sql` |

Additional archive copies: PR #181 stores byte-identical copies of three migration sources under `docs/audits/migration-source-archive/`. Those archive documents are not executable migration paths and must not be counted as new migration versions.

## Applied migration source rewrites — hard merge blockers

These PR versions differ from the current applied Staging source blob. Never rewrite an applied migration file in a merge. Preserve Staging bytes; if a correction is required, create a new forward migration with new tests and provenance.

| PR | Applied migration source | Candidate SHA | Staging applied source SHA |
|---|---|---|---|
| #164 | `20261129104922_20261129100000_order_management_workflows.sql` | `75f93d1919da5a23e9b153780f62e80ca64668d2` | `5de2bdcb9606ab587f774057220f9419c8f43af6` |
| #164/#217/#181 | `20261129133000_pos_single_cash_tender_allocation.sql` | `efc1232eb2cf9815f3c6c4c732e3f2dfbf243877 / d0d65927fd3154a58f5997a5fc1043faeb8571d9 / c69760fe13350d739f4b7e3d95a5f7258355b0fb` | `6a25092327c2d5889ddaa228b3b99c46728a9612` |
| #164 | `20261129171431_pos_cash_tender_receipt_finance_finalization.sql` | `cb6095b6c4ec73261b272ff7155b762df3b095d0` | `8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5` |
| #164 | `20261129171529_kds_ticket_item_tenant_scope.sql` | `85b7f270d231cc86a58a7543e9ac112f57d1f515` | `89af45d083c8ab02fabac72734c47674b4fc2d2e` |
| #164 | `20261129172109_admin_profile_audited_security_definer_owner_guard.sql` | `e07cf0467b6ac5bdc44ea98005355e3e84284be7` | `5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34` |
| #217 | `20261204194610_enforce_historical_cash_materiality_at_posting.sql` | `17e1422afb75e98b4e70d6a3e83b95260151924c` | `40c35a8fca112775c670103d965ca06c93feceb3` |

History confirms these six version identities are applied: `20261129104922`, `20261129133000`, `20261129171431`, `20261129171529`, `20261129172109`, `20261204194610`.

The three extra paths `20261129172425_...`, `20261129172429_...`, and `20261129172431_...` in PR #164 are byte-identical copies of already-applied Staging sources `20261129171431`, `20261129171529`, and `20261129172109`, but have new version prefixes and no matching applied history. The corresponding #217/#181 paths `20261130102000`, `20261130102500`, and `20261130103000` are also byte-identical copies. Do not add or apply them.

The applied cash-tender allocation source `20261129133000_pos_single_cash_tender_allocation.sql` has three divergent candidate contents in #164, #217 and #181 (all different from the applied Staging SHA). Do not overwrite it. Current database runtime uses the `pos_sales_consume_finished_goods` trigger, whose function writes `finished_goods_movements` and not raw `stock_movements` or `branch_inventory`; preserve the later Finished Goods boundary.

## Migration family dispositions

| Family | Exact evidence | Required canonical disposition |
|---|---|---|
| Historical cash Finance approval gate | Candidate `20261205100000` SHA `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da` in #284/#216/#278 is byte-identical to the applied Staging migration `20261212063333`. | Do not port/apply a second version. Keep the already-applied source only. |
| Historical cash source-evidence adjustment | `20261205120000` SHA `096ff7715546cf97e3442e4dfd0def1b259524a8` duplicated in #278/#215. Compared with the applied materiality migration, it adds pending-sale, KDS evidence and stock-movement evidence guards. | Keep one Finance-owned candidate in #215 after its pgTAP/runtime acceptance; remove from #278. It is not byte-identical to the applied materiality migration. |
| Default table/sequence ACL | `20261205130000` SHA `6ad7d91128f28b526c5d786626af643101526890` duplicated in #278/#215. #285's `20261212210000_admin_revoke_public_default_table_sequence_privileges.sql` SHA `455002d798836ea6c1711e82e048cbe873086b0b` performs the same default table/sequence revokes with a clearer Admin ownership boundary. | Keep one Admin-owned implementation in #285; remove duplicate ACL migration/test changes from Finance #215 and migration helper #278 after port verification. |
| Supplier invoice intake | Old #225/#278 migration SHA `27b44a8a6832882fc05092a818f7c67147d7a034`; newer applied #279/Staging SHA `904c3cf795cd6955ce01671b684e8a81ef494bfd`. Newer version adds exact storage object MIME and byte-size metadata verification. | Keep newer applied Staging version `20261212063325`; do not port old #225/#278 copy. |
| Supplier three-way AP | Old #225/#278 SHA `987b2403180b20316d98105775b2952d9cf1c63b`; newer applied #279/Staging SHA `8c7faea80c5c173f0aae8c34b7631e7de8c2cddb`. Newer version adds cumulative prior-invoice/posted-receipt quantity checks and prevents self-approval/self-posting. | Keep newer applied Staging version `20261212063328`; do not port old copy. |
| Supplier settlement | Old #225/#278 SHA `10990bdb8f1b5d07f0604bb05fe9cfdd2354b97d`; newer applied #279/Staging SHA `b37e49f3eaeeb46463f5539aa2bc76e3d378a37a`. Newer version adds SoD checks and active tenant membership / branch Finance job-position authorization. | Keep newer applied Staging version `20261212063330`; do not port old copy. |
| PO approval | #225 `20261205151704_procurement_po_approval.sql` is a separate migration with policy, transition, audit and atomic requisition-to-PO functions; not part of the three superseded AP migrations. | Preserve as unique Procurement work for the canonical Procurement follow-up; test/replay before merge. |
| POS manual approval | `20261129153600` same blob SHA `622999519057e4d563faf9faa44e4cb473e57b52` in #217/#181; not applied. | One POS owner only after exact-head replay and SoD tests. |
| OIDC machine session issuance | `20261120140000` SHA `dab97952c1b1818c64c00b62fb0535b1894b27b8` in #111/#117. | Keep #111 as direct-Staging SaaS Tenant owner; #117 is stale main-based duplicate source. |
| Executive / Order / Menu workflow migrations | `20261128102000`, `20261128103500`, `20261129050000` have divergent SHA versions in #181 vs #217. | Do not merge both. Select and port one reviewed version per actual domain after SQL semantic comparison and domain tests. |

## Same-path migration conflicts

| Migration path | Competing PR versions |
|---|---|
| `20261129133000_pos_single_cash_tender_allocation.sql` | #164 `efc1232eb2cf9815f3c6c4c732e3f2dfbf243877`<br>#217 `d0d65927fd3154a58f5997a5fc1043faeb8571d9`<br>#181 `c69760fe13350d739f4b7e3d95a5f7258355b0fb` |
| `20261128102000_executive_approval_center.sql` | #217 `607ab5f3a2cfb5defe5e9cf91a71f2910846bdb2`<br>#181 `2718f27ac73cb9adcb9afc222f8a7c03425a7674` |
| `20261128103500_order_state_transition_atomic.sql` | #217 `6bc1e551224f65efabd11f7a4b420296aec0ed70`<br>#181 `522d5b0e68c0e8e556ef5ec64832f6877ca4f37d` |
| `20261129050000_menu_recipe_workflows.sql` | #217 `a8c5d72b96d6b028609c99b809dafcb830eb1eff`<br>#181 `abffa343058a48c07e722dbb12f172540aed28a4` |

## Current 18-domain workflow ownership map

This is the target mapping for the 34 existing workflow files. Shared tests must become jobs under a canonical domain workflow or a shared reusable contract; they cannot be dropped.

| Domain | Current workflow evidence | Coverage |
|---|---|---|
| Executive Command Center | No dedicated Staging workflow; #167 contributes manual Executive E6 workflow | GAP |
| POS & Checkout | feature-acceptance-midtrans; staging-cashier-access-acceptance; staging-cashier-pos-e6; staging-pos-migration-version-reconciliation; staging-kds-pos-stock-positive-e2e | Shared / split jobs |
| Order Management | reseller-e6-staging; staging-p0-public; staging-reseller-sales-order-e2e; staging-p0-smoke | Shared / split jobs |
| Kitchen & Production | staging-kitchen-kds-contract; staging-kds-pos-stock-positive-e2e | Present |
| Menu & Recipe | No dedicated workflow; shared quality/replay only | GAP |
| Inventory & Warehouse | stock-transfer-tenant-boundary; staging-kds-pos-stock-positive-e2e | Present |
| Procurement & Supplier | procurement-receiving-contract; procurement-requisition-contract; staging-procurement-positive-e2e; staging-pr308-readonly-tenant-acceptance | Present |
| Branch Operations | branch-operations-disposable-replay | Present |
| Delivery & Fulfillment | No dedicated workflow; private delivery-proof tests only | GAP |
| CRM & Loyalty | crm-disposable-db | Present |
| Finance & Accounting | staging-qa-finance-controller-provisioning; staging-pos-migration-version-reconciliation; historical-cash workflows still in open #215 | Partial |
| HR & Workforce | staging-hr-onboarding-e2e | Present |
| Franchise & Expansion | No dedicated workflow | GAP |
| BI & Analytics | No dedicated workflow | GAP |
| Admin & Access Control | internal-table-deny-policy-contract; staging-rest-deny-runtime; staging-owner-auth-repair; staging-provision-it-identity; staging-mutation-policy-audit | Shared / split jobs |
| SaaS Tenant Management | staging-tenant-isolation-acceptance; staging-pr308-readonly-tenant-acceptance | Present |
| Integrations & Automation | feature-acceptance-midtrans; staging-runtime-cors-probes | Present |
| Quality / Compliance / Security | quality-checks; 150-branch-concurrency; disposable-backup-restore-drill; disposable-migration-replay; staging-migration-history-repair; staging-e6-fixture-cleanup; reusable-node-contract; reusable-postgres-qa-script | Shared / governance |

No workflow has been deleted or disabled. GitHub branch-protection settings could not be read (403); no ruleset data was returned. Preserve all current workflow triggers, job names, permissions, environments, secrets, concurrency, manual gates and caller check contexts until the repository owner confirms required-check compatibility.

## Staging runtime / transaction evidence

Read-only Supabase Staging reconciliation at project `higoadrzxnhzbbwhdbmh`:

- POS: 130 sales; 107 paid / 23 pending; sales total Rp7,141,100 (paid Rp5,761,100; pending Rp1,380,000).
- 100 tender rows and 100 receipt rows. Seven paid sales worth Rp700 lack tender, receipt and fulfillment; 23 pending sales worth Rp1,380,000 have no tender/receipt. Fulfillment: 123 rows / 246 events.
- Settlements: 66 matched items with `reconciled_at` and net=received; Rp3,960,000. Finance: 166 posted source-linked journals (100 POS payments Rp5,760,400; 66 manual settlement Rp3,960,000).
- Legacy stock movements: 46. Finished Goods movements: 0; Inventory v2 ledger: 0; production batches/consumptions: 0; reseller sales orders: 0; HR employee records: 0 (17 job positions).
- The active POS sale trigger writes Finished Goods movements, not raw stock movements/branch inventory. No new test transactions or business-data mutations were performed during this audit.

## Exact-head CI evidence

- Staging head at audit baseline `2f884582d8c7825cbfbec937642c551e1596d86b`: Free quality checks SUCCESS; Feature acceptance/Midtrans SUCCESS.
- At preceding Staging merge commit `ef6d2c821647c3befa37a0db57ea299603518239`: disposable migration replay SUCCESS; CRM disposable database replay SUCCESS; Kitchen KDS, Procurement receiving, server-only deny policy and REST direct-client deny runtime SUCCESS.
- Manual E6 fixture cleanup push-trigger run failed with zero jobs; it is manual-only and its hard interlock prevents destructive Auth deletion. It is not counted as a required PR test or as cleanup success.
- Production remains audit-only. `TENANT_ISOLATION_RELEASED=false`; `PUBLIC_TENANT_ROUTING_RELEASED=false`.

## Full exact file delta ledger

Every entry includes PR, path, status, PR-head blob SHA and Staging blob SHA. This is the raw per-file evidence behind the counts above.

```json
[
  {
    "pr": 246,
    "title": "Staging",
    "head_sha": "2f884582d8c7825cbfbec937642c551e1596d86b",
    "base": "main",
    "unique_delta_count": 0,
    "unique_deltas": []
  },
  {
    "pr": 306,
    "title": "test: expand staging tenant isolation acceptance to P01-P15",
    "head_sha": "5c3d70976fa59b5eb29f667d3c05490134d78720",
    "base": "staging",
    "unique_delta_count": 4,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-tenant-isolation-acceptance.yml",
        "status": "modified",
        "head_sha": "40841f688de708fa2bea8a9fb43c336161d1bfbd",
        "staging_sha": "89c1afe064a44dedd361ef3566c40da939bf7477"
      },
      {
        "path": "tests/contracts/staging-secret-workflow-contract.test.mjs",
        "status": "modified",
        "head_sha": "a138d1da5cea2e45ba2ba0353930f8a81d486750",
        "staging_sha": "8303d61314b6aa306fcad01de9c9c4325fa5197a"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "6ccf44f582d553e52f32135974e9d0e0a29a9de4",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-tenant-jwt-isolation.mjs",
        "status": "modified",
        "head_sha": "31811d860105410c5a8f0e60efbbfe0c672b3f62",
        "staging_sha": "2f4a0cf51546ef8deab2e23861689d768346780d"
      }
    ]
  },
  {
    "pr": 284,
    "title": "Order Management — Queue, Capacity, Routing, Concurrency, Timeline, Refund & Notifications",
    "head_sha": "4231cd8c7f89c4d4c7b48a7446e5371cd033c104",
    "base": "staging",
    "unique_delta_count": 30,
    "unique_deltas": [
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "77397694e4ad0fedfedcfc460d3a8a3bd35c3cd6",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": "docs/implementation/ORDER_MANAGEMENT_GAP_IMPLEMENTATION_CONTRACT_2026-12-14.md",
        "status": "added",
        "head_sha": "fa7bfadf405ca44ff47fe53368ffa733e064ffcd",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-12-14-order-management-shared-security-dependency-replay.md",
        "status": "added",
        "head_sha": "2654522aa3f2eefff3de70f7b53b5e7be960551d",
        "staging_sha": null
      },
      {
        "path": "index.html",
        "status": "modified",
        "head_sha": "ced463c3e22275b42784900934dd17ef16adb1d7",
        "staging_sha": "64aa680d47f0ea9f136929eaf5b47dd94a235fcf"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "194a6ecc132db836580f364acc00f8cd72003e92",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/order-cancellation-history.mjs",
        "status": "modified",
        "head_sha": "09ad465db5b2a00cca705ee38a16683ea3a39a76",
        "staging_sha": "0b65031b32a6a6af17b175506d9e415cc00fed73"
      },
      {
        "path": "src/supabase-order-workflow-adapter.mjs",
        "status": "modified",
        "head_sha": "30c787e0c34b17dd0546f6b1349ace37d3936b34",
        "staging_sha": "517436f20c59ba541bd92249b4a932ddcb226abd"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "ca5f83acc8f60a26b8a3e568fac629da6665f3de",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql",
        "status": "added",
        "head_sha": "a2f56e7f82ecf89b6984b36ae1d30ae7080a02da",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261214120000_order_queue_stable_keyset_cursor.sql",
        "status": "added",
        "head_sha": "2933b5f0b33ca3d6be1f70a19efcba8b40d04d6c",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261214123000_order_branch_failover_primary_preference.sql",
        "status": "added",
        "head_sha": "2ac9e8847d19525328245cb982e53b1e1384e414",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261214133000_atomic_online_order_idempotency_forward.sql",
        "status": "added",
        "head_sha": "df18ffdf417425f37d3e8fe3717487b2634f8dc0",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261214140000_order_status_notification_outbox_enqueue.sql",
        "status": "added",
        "head_sha": "62c6391be8097090101af3a641e5ca446082953d",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/20261212190957_security_grant_and_definer_hardening.test.sql",
        "status": "modified",
        "head_sha": "a28bab9d407f93df41deef16ec2a53ecdca7ecd5",
        "staging_sha": "9644c57c848a084e16c6dc580da04602967e9e7f"
      },
      {
        "path": "supabase/tests/20261212191158_stock_service_definer_search_path_hardening.test.sql",
        "status": "modified",
        "head_sha": "59abb052165fbe71dafe8a17065d4ef6f12db188",
        "staging_sha": "6e4e68284366e80ee0b02e153581a135756971ea"
      },
      {
        "path": "supabase/tests/historical_cash_tender_finance_approval_gate.test.sql",
        "status": "added",
        "head_sha": "f41d068eed5bc71bc87a583a6c893ae8fae77f80",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/online_order_idempotency.test.sql",
        "status": "added",
        "head_sha": "800ab4aa7d194b0d7ee5f7fd3d00d4f96c3982b9",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/order_branch_failover_contract.test.sql",
        "status": "added",
        "head_sha": "250d242cffccfe95e96499b60181bc4402c97d77",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/order_notification_enqueue_contract.test.sql",
        "status": "added",
        "head_sha": "2503bc9d556c4fc379dfca75306642e881ec793d",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/delivery-proof-private-access-contract.test.mjs",
        "status": "modified",
        "head_sha": "2cfc2790c804c8b5045353ce92dabdd565b1017e",
        "staging_sha": "68c46bf0d53acfef6a1aaa0dd08552a835e6dd3f"
      },
      {
        "path": "tests/contracts/online-order-idempotency-contract.test.mjs",
        "status": "added",
        "head_sha": "3fbb856dcc45337b81853e223ac23b142b4ea211",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/order-branch-failover-contract.test.mjs",
        "status": "added",
        "head_sha": "146ef7bd35405dd37b9d83b6c8fbcf530c2c569f",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/order-cancellation-history.test.mjs",
        "status": "modified",
        "head_sha": "5a53264ef86604b4159e17b91a642ce32463fcd4",
        "staging_sha": "c12b7bef2af51fad2970d843bd67685a7e3532eb"
      },
      {
        "path": "tests/contracts/order-delivery-branch-failover.test.mjs",
        "status": "added",
        "head_sha": "5bec1a7071b3cdd04dec8c808a5fdd9f8c2dfdc8",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/order-edge-actions.test.mjs",
        "status": "added",
        "head_sha": "962d6beca0bfb81c2f24540802aaaf2f5fea874c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/order-management-sql-draft.test.mjs",
        "status": "modified",
        "head_sha": "e9e58ba29c1c3f5af26f46b88c9f1b1f51b09854",
        "staging_sha": "8389f3ec0430e6260a5e1bd992323f1f38cab12b"
      },
      {
        "path": "tests/contracts/order-queue-stable-keyset-cursor.test.mjs",
        "status": "added",
        "head_sha": "9150d15b143a29b902450fe9fa56d9720a8ef236",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/supabase-order-workflow-adapter.test.mjs",
        "status": "modified",
        "head_sha": "cc5bfdd5f66831cc3ab00dbd20f4d5805ade15fe",
        "staging_sha": "f2162d50b8504026dbbbcfc9912a7d96339bc467"
      },
      {
        "path": "tests/contracts/tenant-refund-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "b1f100a4e72848e63aafb91bcf87340043528279",
        "staging_sha": "2ae107e71299daef366de0b8a68f2b59956e7384"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "543dd7783927e8285d5c55cf03a8633810b65565",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 287,
    "title": "Inventory & Warehouse — Owner-authorized tenant inventory catalog mapping",
    "head_sha": "bc8d3c84314c74078ca344d1fb4709e82636a0b7",
    "base": "staging",
    "unique_delta_count": 6,
    "unique_deltas": [
      {
        "path": "src/supabase-inventory-catalog-adapter.mjs",
        "status": "added",
        "head_sha": "f8e20706a62299439abfc4a27fc825f65f566b53",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "a7bc2733fb337096ef60aabb6187eabcb7fe5c4d",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/delivery-proof-private-access-contract.test.mjs",
        "status": "modified",
        "head_sha": "f7c8a00171be03200f19f88007705fc1ffab103c",
        "staging_sha": "68c46bf0d53acfef6a1aaa0dd08552a835e6dd3f"
      },
      {
        "path": "tests/contracts/inventory-owner-mapping-edge.test.mjs",
        "status": "added",
        "head_sha": "212410022b74e74fa4ecb4fc2625bcc3ee0ee993",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/supabase-inventory-catalog-adapter.test.mjs",
        "status": "added",
        "head_sha": "6abd2dff74256c74c02e1f0d0260553877495ca0",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "8c9ba52cb9c8de94bc2637b6dfbd24a09474e74d",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 216,
    "title": "fix(finance): require approved Finance Controller gate for historical cash repair",
    "head_sha": "56893043df4fdf5dcaa625de56bd387c957c0324",
    "base": "staging",
    "unique_delta_count": 9,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "b61fbaa1d8ea6c740d0a7d6644aa7a8e0f882fac",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-cashier-access-acceptance.yml",
        "status": "modified",
        "head_sha": "d22e8eb183a855bcc89d8478f482ec1bfaf921c4",
        "staging_sha": "eb70bf5c2d8ed8a15b969ec52e4e2d0ac5d3194c"
      },
      {
        "path": "docs/release/2026-12-05-historical-cash-finance-approval-gate.md",
        "status": "added",
        "head_sha": "a5498b8ee1e95f3e039b84de0682555e0e6054fb",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql",
        "status": "added",
        "head_sha": "a2f56e7f82ecf89b6984b36ae1d30ae7080a02da",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "e60e51cb9a326597278a11b0288db166d504f9ac",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/historical_cash_tender_finance_approval_gate.test.sql",
        "status": "added",
        "head_sha": "f41d068eed5bc71bc87a583a6c893ae8fae77f80",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/historical-cash-tender-finance-approval.contract.test.mjs",
        "status": "added",
        "head_sha": "a0af41dc2afdbc6ddbfc795a715f505c2760d372",
        "staging_sha": null
      },
      {
        "path": "tests/staging/historical-cash-finance-approval-request.mjs",
        "status": "added",
        "head_sha": "a2c41c5572ad5e98cb466e3887108bfb0fe7c927",
        "staging_sha": null
      },
      {
        "path": "tests/staging/historical-cash-tender-backfill.mjs",
        "status": "added",
        "head_sha": "af88744a01ce57b6d3d5332deaabbe7591bbf414",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 285,
    "title": "Admin & Access Control — revoke unsafe public default ACLs",
    "head_sha": "c2c7afa950cb00d6685669417864b15358ccb218",
    "base": "staging",
    "unique_delta_count": 18,
    "unique_deltas": [
      {
        "path": ".github/workflows/crm-disposable-db.yml",
        "status": "modified",
        "head_sha": "510d1493e4a3ba30a5f524fd30a72d865319253c",
        "staging_sha": "63dd1f1b770802537b6ec0751d6df54bcf79182f"
      },
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "87b511baec5710bfe9fbf221c65606f558d2ef59",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/reseller-e6-staging.yml",
        "status": "modified",
        "head_sha": "4418404b67842e7c70bd44ffa9561b1580020d30",
        "staging_sha": "194a1e869b31dc430771d8a300fc297eced0cbcf"
      },
      {
        "path": "docs/audit/ROLE_BASED_NAMING_CROSSWALK_20261213.md",
        "status": "added",
        "head_sha": "6587122e795fe2f987ad02d68f34c10cf2275be0",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-12-12-admin-default-acl-hardening.md",
        "status": "added",
        "head_sha": "b87f7da0b201a27980e97a34071dd71e39a52a46",
        "staging_sha": null
      },
      {
        "path": "scripts/qa/reseller-e6-fixture-discovery.mjs",
        "status": "added",
        "head_sha": "294d5fe5d91b2820dd8cd627c2809d9262744e83",
        "staging_sha": null
      },
      {
        "path": "scripts/qa/reseller-e6-staging-role-based.mjs",
        "status": "added",
        "head_sha": "01e2eb14d14522621be3d83fdf6bac31bd0ac796",
        "staging_sha": null
      },
      {
        "path": "scripts/qa/reseller-e6-staging.mjs",
        "status": "modified",
        "head_sha": "f58c1239cde9e3389005608a1c3b32a1000ebda1",
        "staging_sha": "517975c435e531f3d83fcc2083df78d85a1ab10a"
      },
      {
        "path": "scripts/qa/reseller-sales-order-staging.mjs",
        "status": "modified",
        "head_sha": "a8854e8ca5e244a450c858faf78de06b3d2d8e73",
        "staging_sha": "10e4444038bfa7666c4e123e1465f9c0b34c43de"
      },
      {
        "path": "supabase/migrations/20261212210000_admin_revoke_public_default_table_sequence_privileges.sql",
        "status": "added",
        "head_sha": "455002d798836ea6c1711e82e048cbe873086b0b",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/20261212190957_security_grant_and_definer_hardening.test.sql",
        "status": "modified",
        "head_sha": "a28bab9d407f93df41deef16ec2a53ecdca7ecd5",
        "staging_sha": "9644c57c848a084e16c6dc580da04602967e9e7f"
      },
      {
        "path": "supabase/tests/20261212191158_stock_service_definer_search_path_hardening.test.sql",
        "status": "modified",
        "head_sha": "59abb052165fbe71dafe8a17065d4ef6f12db188",
        "staging_sha": "6e4e68284366e80ee0b02e153581a135756971ea"
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "aeab4dbcb3011efdc5c7221c563db6e3be03f6ec",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/default_table_sequence_acl.test.sql",
        "status": "added",
        "head_sha": "d953701f69bab5d9c1d3da17ab6ff56c28c5bcf0",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/canonical-tenant-display-names-contract.test.mjs",
        "status": "added",
        "head_sha": "cc598866a1d2c17426009b2ed2daf56edcb4e63b",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/reseller-authenticated-order-e2e.test.mjs",
        "status": "modified",
        "head_sha": "926ac32bea384564f63a4bd3cdcb6dea5b419ebb",
        "staging_sha": "fb3f8556b25bc35c71e85c766d00d789774282c9"
      },
      {
        "path": "tests/contracts/reseller-e6-stable-fixture-contract.test.mjs",
        "status": "modified",
        "head_sha": "97002efd03466e89982af39db9dd9a930964f670",
        "staging_sha": "dc112da37773cfead44ae09d599e7438a2711c08"
      },
      {
        "path": "tests/staging/identity-provisioning.md",
        "status": "modified",
        "head_sha": "94a4dce5a68ca4fd764e2c04dbec8947e4c5e66a",
        "staging_sha": "1a38d52d4cb7f2bcc0ebc7452a244a8d321c9b4b"
      }
    ]
  },
  {
    "pr": 221,
    "title": "docs(audit): reconcile 189 FnB OS requirements with live staging evidence",
    "head_sha": "0f09bf8b437f9fdb9217d538cb5c563fe71ca784",
    "base": "staging",
    "unique_delta_count": 4,
    "unique_deltas": [
      {
        "path": "docs/audit/FNB_OS_IMPLEMENTATION_MATRIX.json",
        "status": "modified",
        "head_sha": "56048a66ef99484f08f943246d44ee2a5566a047",
        "staging_sha": "371cabbb0dd9ee9a3776588d354f59ae4d8cab0e"
      },
      {
        "path": "docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json",
        "status": "modified",
        "head_sha": "5c74ad77c9f1e9eb6ad237be683b4233e631355b",
        "staging_sha": "1850f2232937bacc99ded2b5c4bede43f4263302"
      },
      {
        "path": "docs/audit/STAGING_TOTAL_AUDIT_2026-12-05.md",
        "status": "added",
        "head_sha": "773567301bd881d38791ed72516f50c2ac72a95a",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/feature-matrix-contract.test.mjs",
        "status": "modified",
        "head_sha": "fa4e889c479318a2a6c09fdf75b71c809939ba23",
        "staging_sha": "dbcdca34d1a7210d43f29547dd9a00d639a8a189"
      }
    ]
  },
  {
    "pr": 288,
    "title": "Procurement — server-verified supplier settlement evidence",
    "head_sha": "ed2dd99010346373666a3f99ff56af86524a871b",
    "base": "forward/staging-6abb78ef-finance-procurement-pos-20261211",
    "unique_delta_count": 10,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "ad9db7b7b7759332e8e00a5c1e9963c3fd5450e9",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/implementation/sql/PROCUREMENT_SETTLEMENT_EVIDENCE_VERIFICATION_DRAFT.sql",
        "status": "added",
        "head_sha": "6a26550b1a2957fe95c559d8c355cee0058edf08",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-12-12-procurement-settlement-proof.md",
        "status": "added",
        "head_sha": "bed9b2d44d3d29f494e604e21a0bf55e5dec3f25",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-12-12-staging-owner-workforce-provisioning.md",
        "status": "added",
        "head_sha": "fdf662d4b4d6b30ef3a1d22ecf28139e0607d087",
        "staging_sha": null
      },
      {
        "path": "src/supabase-procurement-settlement-adapter.mjs",
        "status": "added",
        "head_sha": "5f160efd1eb71780b3d80895eb2e6e11aee6addc",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/procurement-settlement-byte-verify/index.ts",
        "status": "added",
        "head_sha": "94eb2d5cdc4011a16184d6a7aeab8924b6c53129",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/procurement-settlement-byte-verify/proof-validation.ts",
        "status": "added",
        "head_sha": "9015b36f96a1a6d449509cb1d5b27399e6fb43d3",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/procurement-settlement-byte-verify/proof-validation_test.ts",
        "status": "added",
        "head_sha": "0dcff6dc9ef060cf622820eec7bd8190019691df",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/procurement-settlement-byte-verify-contract.test.mjs",
        "status": "added",
        "head_sha": "0c3073198d97c5af106313d1b937a89331555783",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/supabase-procurement-settlement-adapter.test.mjs",
        "status": "added",
        "head_sha": "e0f98c46dd1aad8e1594b1f33729d8071ebf599c",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 279,
    "title": "Procurement & Supplier — invoice intake, three-way match & settlement",
    "head_sha": "3ebd2c1afadb255a02f813b611a8defbc08d80b4",
    "base": "staging",
    "unique_delta_count": 11,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "35ed158aeb6c7e8ce1b16385d5fbf98500a31531",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-owner-auth-repair.yml",
        "status": "modified",
        "head_sha": "7c5b064cdb5517c52ee93a1f9819ecf7f0098a2c",
        "staging_sha": "b5d505a835c11ac310687f164b6845b6d9a27b2f"
      },
      {
        "path": ".github/workflows/staging-tenant-isolation-acceptance.yml",
        "status": "modified",
        "head_sha": "06454e873177f1edfb06bcfa9f22ae596390e085",
        "staging_sha": "89c1afe064a44dedd361ef3566c40da939bf7477"
      },
      {
        "path": "docs/STAGING_RELEASE_CHECKLIST.md",
        "status": "modified",
        "head_sha": "4a1bd6f08e629169f5dbc086bd8f4005ca01c53c",
        "staging_sha": "77aaefd396322d7006060c7cb6a2ee46f6822928"
      },
      {
        "path": "scripts/set-staging-platform-owner.mjs",
        "status": "modified",
        "head_sha": "5a282bab151fa5cfab9c3c11717587f15dc6ab27",
        "staging_sha": "4ba0eb8292e422b889a31ca6547b5a0defb99d69"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "5d49d0bc06c6849f6481005258e44e920bf82c26",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "8fa732c3e3ccd6494c899d9e25074cc8a319cf2b",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/finance-coa-admin/index.ts",
        "status": "added",
        "head_sha": "070171e2d849140fb29a9315881d2fec24925e4a",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "bb00f471af8aa1cc5609154283056cb1017309ae",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/historical_cash_tender_finance_approval_gate.test.sql",
        "status": "added",
        "head_sha": "f41d068eed5bc71bc87a583a6c893ae8fae77f80",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/dlice-orders-procurement-tenant-isolation.mjs",
        "status": "modified",
        "head_sha": "92c8bef332fe2f83d96bcf5463ecf1d3e1e5d9fd",
        "staging_sha": "ddebfdcbbaf4110d582421a74140d9a6dcb46202"
      }
    ]
  },
  {
    "pr": 160,
    "title": "docs: track 65 NOT VERIFIED FnB OS features with concrete remediation tickets",
    "head_sha": "444ebedf3572c583f41b869a6ac19c8c6939b882",
    "base": "staging",
    "unique_delta_count": 5,
    "unique_deltas": [
      {
        "path": "docs/implementation/NOT_VERIFIED_65_REMEDIATION_BACKLOG_2026-11-28.md",
        "status": "added",
        "head_sha": "22d006981609b30b365193e9a5fcd93e532e1655",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "7a4ce7e76c77f75dc047c31a8244811dbd070d5b",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "0161df82d6acd4140540ac20a272f0b22d7c2a91",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "33b26a05ece920c25c2c3c8621f44d765b822177",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      },
      {
        "path": "tests/staging/kds-pos-stock-positive.mjs",
        "status": "modified",
        "head_sha": "7a8a24fd438ead609e3bf4c3a3ee9dfb7f2def35",
        "staging_sha": "0a383a09614475391bb32bed6d4e6d41dc9509d7"
      }
    ]
  },
  {
    "pr": 164,
    "title": "[Draft] Implement 39 Executive, POS, Order, Kitchen, Menu & Inventory workflows",
    "head_sha": "80080ea7c21dca746915d4d2d3a6dfe08b44fffb",
    "base": "staging",
    "unique_delta_count": 81,
    "unique_deltas": [
      {
        "path": ".github/workflows/crm-disposable-db.yml",
        "status": "modified",
        "head_sha": "e3888e265c486e335e873ccd842a65429b31f188",
        "staging_sha": "63dd1f1b770802537b6ec0751d6df54bcf79182f"
      },
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "62c8fde3034c7769056b27e76cdb036f08eaac6b",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/feature-acceptance-midtrans.yml",
        "status": "modified",
        "head_sha": "372a6550378a48711bf81b38a6e6f24efe96c9d2",
        "staging_sha": "c62f4f265aa549346b392469e33aea6ebfcdc1e3"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "c34137f5254f59635147842571ec04c9d5efcbf8",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/MIGRATION_MANIFEST_STAGING_2026-12-01.md",
        "status": "added",
        "head_sha": "31b006570b77c90998473547dbf66d62153ec51d",
        "staging_sha": null
      },
      {
        "path": "docs/POS_SOURCE_DATABASE_CROSSWALK_20261129.md",
        "status": "added",
        "head_sha": "cf399d9405bd60aed697e68d3179ffde094788ad",
        "staging_sha": null
      },
      {
        "path": "docs/RPC_PARITY_CROSSWALK_PR164.md",
        "status": "modified",
        "head_sha": "c7bdb05f7aed4b300fbc91455d73bb4c20ef574c",
        "staging_sha": "b23ce042f94cd9ad7d215399e7bd6107999bfdcd"
      },
      {
        "path": "docs/STAGING_RELEASE_CHECKLIST.md",
        "status": "modified",
        "head_sha": "5c73f3590a8d16747791e4a22ee91241259c0b90",
        "staging_sha": "77aaefd396322d7006060c7cb6a2ee46f6822928"
      },
      {
        "path": "docs/audit/FEATURE_ACCEPTANCE_EVIDENCE_MATRIX_20261129.json",
        "status": "modified",
        "head_sha": "51392a28f9b591adc2b5bb8143314d4cf8a4c8e8",
        "staging_sha": "81111b6ae896356811f27c3ec0e4f05ccbc3622c"
      },
      {
        "path": "docs/audit/FNB_OS_IMPLEMENTATION_MATRIX.json",
        "status": "modified",
        "head_sha": "847722a80d1d5fff8ea5e7f7299eb84933d84bca",
        "staging_sha": "371cabbb0dd9ee9a3776588d354f59ae4d8cab0e"
      },
      {
        "path": "docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json",
        "status": "modified",
        "head_sha": "aa7ba69b16582f0006123021781a78e64474052b",
        "staging_sha": "1850f2232937bacc99ded2b5c4bede43f4263302"
      },
      {
        "path": "docs/implementation/sql/ORDER_MANAGEMENT_WORKFLOWS_DRAFT.sql",
        "status": "modified",
        "head_sha": "111e7118a86cda5ea0227f70970ea4088881e0f6",
        "staging_sha": "db9e68dde67a4a1e85c3e9124c84e1d34c9eb528"
      },
      {
        "path": "docs/implementation/sql/ORDER_ROUTING_AVAILABILITY_DRAFT.sql",
        "status": "modified",
        "head_sha": "b1a0a219be54eb421f765887cf7a82a00c527666",
        "staging_sha": "f71a8b52f0c10be1d8ebf4bd1794ad012e348361"
      },
      {
        "path": "docs/implementation/sql/POS_PAYMENT_METHODS_DRAFT.sql",
        "status": "modified",
        "head_sha": "57775d464c0ba9302c7350e657e21a1866889fe0",
        "staging_sha": "5af0f75a7aae5c1753a3ff4f91a4952a7d3603e1"
      },
      {
        "path": "docs/release/2026-11-30-parent-integration-checkpoint.md",
        "status": "added",
        "head_sha": "f0e79c83dd3ab14e4aa62428e3c077fe19b9e298",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "ddb2dc499bfb2a55de10fd176184eb1614033f29",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "scripts/quality-checks.mjs",
        "status": "modified",
        "head_sha": "aea7a504ebf756896f1f0e9f5472e08a15c0dae3",
        "staging_sha": "c33877241f4e479a8beb78f1fd85f65f6849e004"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "2d6718c4a705d46715ab9849d05634ea9d8af0b5",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/midtrans-pos-webhook.mjs",
        "status": "added",
        "head_sha": "cffd9f21b0b3a777fa44ae8416cb412f0a37be14",
        "staging_sha": null
      },
      {
        "path": "src/midtrans-provider.mjs",
        "status": "modified",
        "head_sha": "ea3d084f8e9190e6ef587275a84a8e5c23b24401",
        "staging_sha": "b2e4ddaf7c1d2fa2f00581b180c1fde1da203955"
      },
      {
        "path": "src/order-cancellation-history.mjs",
        "status": "modified",
        "head_sha": "09ad465db5b2a00cca705ee38a16683ea3a39a76",
        "staging_sha": "0b65031b32a6a6af17b175506d9e415cc00fed73"
      },
      {
        "path": "src/pos-cart.mjs",
        "status": "modified",
        "head_sha": "b32145a720dab367a93c35d1ee8f948bf47c3745",
        "staging_sha": "55a7797f10c7a328b7f35e3460b58eacf64b5672"
      },
      {
        "path": "src/pos-order-type.mjs",
        "status": "modified",
        "head_sha": "5bbcde1aa2dfb5bd49fb5357b4b5d55358c8805a",
        "staging_sha": "1dac1e8e4d1d0472866555e314fbbd4354f7537b"
      },
      {
        "path": "src/pos-payment-methods.mjs",
        "status": "modified",
        "head_sha": "2bceba2e8008cda7c4b01200645bc320632ae789",
        "staging_sha": "5c02037ce326587d99539c37e8cc4bd984b2046c"
      },
      {
        "path": "src/pos-refund-void-workflow.mjs",
        "status": "modified",
        "head_sha": "91fc111bfcdf169aeb0913bea3fffcb8aee42fa0",
        "staging_sha": "10cef98324d6dc55203b3c4086cc15d27f2fe2d2"
      },
      {
        "path": "src/product-catalog-admin.mjs",
        "status": "modified",
        "head_sha": "9b436c09e35242a22a7368b9a3def4e721c74969",
        "staging_sha": "605577e7f1edbdf104eed62a87543a7b5b1270b1"
      },
      {
        "path": "src/supabase-menu-recipe-adapter.mjs",
        "status": "modified",
        "head_sha": "2a6242133bbda42958a0b1edb9f17aa46e482139",
        "staging_sha": "5e4d29d1a46ccd1fbece2a75ad578ddddcf7d677"
      },
      {
        "path": "src/supabase-order-workflow-adapter.mjs",
        "status": "modified",
        "head_sha": "253b495f4e8a48bbd1c3c1d3f713c050b221e053",
        "staging_sha": "517436f20c59ba541bd92249b4a932ddcb226abd"
      },
      {
        "path": "src/supabase-pos-workflow-adapter.mjs",
        "status": "modified",
        "head_sha": "727de1097d0732be1ae31e3a15a54ac8aa159f90",
        "staging_sha": "0775b26029681ee27d9e1630f23ec4948258b0e0"
      },
      {
        "path": "supabase/functions/_shared/midtrans-pos-webhook.mjs",
        "status": "added",
        "head_sha": "6ed8ff7190baf1f90447f426beaf257dd6f98317",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/_shared/midtrans-provider.mjs",
        "status": "added",
        "head_sha": "faf64929c625047e0d58a63984e041d86927a972",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "6218ec4f416378ada79db8f3d5e28af702ce3280",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions.ts",
        "status": "modified",
        "head_sha": "45012e38b8f9f6d6e95429f074d9b7f36ecf32ba",
        "staging_sha": "077bde431e3b1e4663108e21d704d933cb1ebd02"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions_test.ts",
        "status": "modified",
        "head_sha": "bfb9a3cfec7b57f764b1cf13bea32a5233f9f88d",
        "staging_sha": "378e39bf4f4863aaf3a92e0ed0e1fd4880fa1fc1"
      },
      {
        "path": "supabase/functions/pos-midtrans-webhook/index.ts",
        "status": "added",
        "head_sha": "caa390d6a1abfa8418980912f9e491a1cce52853",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129104922_20261129100000_order_management_workflows.sql",
        "status": "modified",
        "head_sha": "75f93d1919da5a23e9b153780f62e80ca64668d2",
        "staging_sha": "5de2bdcb9606ab587f774057220f9419c8f43af6"
      },
      {
        "path": "supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql",
        "status": "modified",
        "head_sha": "efc1232eb2cf9815f3c6c4c732e3f2dfbf243877",
        "staging_sha": "6a25092327c2d5889ddaa228b3b99c46728a9612"
      },
      {
        "path": "supabase/migrations/20261129170000_catalog_publication_active_product_guard.sql",
        "status": "added",
        "head_sha": "ec741e7367bf5bf8ed8fa57c23716759f20f7421",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129171431_pos_cash_tender_receipt_finance_finalization.sql",
        "status": "modified",
        "head_sha": "cb6095b6c4ec73261b272ff7155b762df3b095d0",
        "staging_sha": "8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5"
      },
      {
        "path": "supabase/migrations/20261129171529_kds_ticket_item_tenant_scope.sql",
        "status": "modified",
        "head_sha": "85b7f270d231cc86a58a7543e9ac112f57d1f515",
        "staging_sha": "89af45d083c8ab02fabac72734c47674b4fc2d2e"
      },
      {
        "path": "supabase/migrations/20261129172109_admin_profile_audited_security_definer_owner_guard.sql",
        "status": "modified",
        "head_sha": "e07cf0467b6ac5bdc44ea98005355e3e84284be7",
        "staging_sha": "5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34"
      },
      {
        "path": "supabase/migrations/20261129172425_20261130102000_pos_cash_tender_receipt_finance_finalization.sql",
        "status": "added",
        "head_sha": "8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129172429_20261130102500_kds_ticket_item_tenant_scope.sql",
        "status": "added",
        "head_sha": "89af45d083c8ab02fabac72734c47674b4fc2d2e",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129172431_20261130103000_admin_profile_audited_security_definer_owner_guard.sql",
        "status": "added",
        "head_sha": "5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129180000_pos_atomic_receipt_persistence.sql",
        "status": "added",
        "head_sha": "25e578d7bf0ea9b0c76b2c57a1ecad31eeec328c",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/menu_recipe_kitchen_rpc_parity.test.sql",
        "status": "modified",
        "head_sha": "c2f06db44ed6b9b8c174b2108fb0321a0ee8da43",
        "staging_sha": "8290915c8b8f8c8d3d50c8acb04c617c6a23e5f2"
      },
      {
        "path": "supabase/tests/order_management_cancellation_cutoff.test.sql",
        "status": "added",
        "head_sha": "3f712030f6b8bf0d4584c03f2edca2a96a42c1a3",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/order_management_workflows.test.sql",
        "status": "added",
        "head_sha": "02857414e42efac9549cb46a35cc244f335c3b95",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_checkout_lifecycle.test.sql",
        "status": "added",
        "head_sha": "4d7bc98298eed2ba5f9732ea2080ef3ca5217444",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/service_role_jwt_guard_contract.test.sql",
        "status": "modified",
        "head_sha": "ac8af41591be528856ca7cadc009e49e1c102f00",
        "staging_sha": "31d3d76f801aa1888d034855d6cf2904849537a8"
      },
      {
        "path": "tests/contracts/executive-approval-center.test.mjs",
        "status": "modified",
        "head_sha": "468e435ff84e4f5c61e02cff8b7dd1442d0c0206",
        "staging_sha": "f262b24782100ff8f1af3d6db88acde646e35cf8"
      },
      {
        "path": "tests/contracts/kitchen-kds-offline-contract.test.mjs",
        "status": "modified",
        "head_sha": "f051527cd90daef8252608aaa700a754c137b9d5",
        "staging_sha": "93c2eb7a0446b516491aa7ddf4feba44faad51c6"
      },
      {
        "path": "tests/contracts/midtrans-pos-db-adapter.test.mjs",
        "status": "modified",
        "head_sha": "e78a271e04f387e53d51a541d19d28e878475fae",
        "staging_sha": "bff5120e86a3de9b069a8ffbad8b2e2260eae03c"
      },
      {
        "path": "tests/contracts/midtrans-pos-webhook.test.mjs",
        "status": "added",
        "head_sha": "a73a67208f6576b6f41fe9c08a4b03af823fa723",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/midtrans-provider.test.mjs",
        "status": "modified",
        "head_sha": "9d180fe817e32dca779f66c7534ad39aed7b6295",
        "staging_sha": "1b677d475bf877360279277d768757b3a707572c"
      },
      {
        "path": "tests/contracts/order-cancellation-history.test.mjs",
        "status": "modified",
        "head_sha": "5a53264ef86604b4159e17b91a642ce32463fcd4",
        "staging_sha": "c12b7bef2af51fad2970d843bd67685a7e3532eb"
      },
      {
        "path": "tests/contracts/order-management-sql-draft.test.mjs",
        "status": "modified",
        "head_sha": "014b70ba91f57b96e15c568e2b7af97c5f2de7e5",
        "staging_sha": "8389f3ec0430e6260a5e1bd992323f1f38cab12b"
      },
      {
        "path": "tests/contracts/order-timezone-cutoff.test.mjs",
        "status": "added",
        "head_sha": "ad1aba97f047b9c391ec328fabad7c43027a2ee8",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-cart.test.mjs",
        "status": "modified",
        "head_sha": "57651db6125350bda92b84093618fcce1b97272a",
        "staging_sha": "3cd8951c460a87e9ac1348615a697740456bf1e7"
      },
      {
        "path": "tests/contracts/pos-checkout-lifecycle-contract.test.mjs",
        "status": "added",
        "head_sha": "e7cf759a2efb5ad1ac4dd51c3b0a3f3429b67b01",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-order-type.test.mjs",
        "status": "modified",
        "head_sha": "49c615224cf749f69fe4b56bf6f4c830346a8518",
        "staging_sha": "88b66efe7b622c086da2f3a4e50cb8c17f159033"
      },
      {
        "path": "tests/contracts/pos-payment-methods.test.mjs",
        "status": "modified",
        "head_sha": "85691aa10346965f832db64771e9eeff87dc4c07",
        "staging_sha": "6d0ef16e4008073c9eb6eb192c04a8de6d99a6ea"
      },
      {
        "path": "tests/contracts/pos-payment-provider-fail-closed.test.mjs",
        "status": "modified",
        "head_sha": "af6c9c1c912230d2c199596a357c619b24007007",
        "staging_sha": "1b14a59e28ee60252505b33857e4eed8968a8e2c"
      },
      {
        "path": "tests/contracts/pos-refund-void-workflow.test.mjs",
        "status": "modified",
        "head_sha": "f025e0a194284a5baf6de5954f67d7686798071a",
        "staging_sha": "7ba8344ce2a551c26b15338bf6bb46b8e12c7f0f"
      },
      {
        "path": "tests/contracts/pos-sale-fulfillment-types.test.mjs",
        "status": "modified",
        "head_sha": "ebce469f67fb59e8edbd2cf3966f269ee5c3ce67",
        "staging_sha": "db2defc833332c682ca6b7fb46dc9be11eddc294"
      },
      {
        "path": "tests/contracts/pos-shift-cash-edge.test.mjs",
        "status": "modified",
        "head_sha": "0ce557715bef3f49a8b0187e43b568527805dacd",
        "staging_sha": "387b870a164aaab776de981c10dabc6bd2389767"
      },
      {
        "path": "tests/contracts/pos-shift-cash-migration.test.mjs",
        "status": "modified",
        "head_sha": "511c07621cf8a282f43fd671322cb28077e56741",
        "staging_sha": "94cc58137523fab2afef4556ddbc3b5a1ae1b4de"
      },
      {
        "path": "tests/contracts/pos-split-tender-edge.test.mjs",
        "status": "modified",
        "head_sha": "d217a5324d783f39c5bc1b814cf066624491065e",
        "staging_sha": "a8ae82671d45646c0f75dccdeb194eb0621e9d8a"
      },
      {
        "path": "tests/contracts/product-catalog-admin.test.mjs",
        "status": "modified",
        "head_sha": "681e72e2ff1c95f24ed55841c2b0ab736faabde0",
        "staging_sha": "47fe89bdf92514392d075fcbb9cb3e7e88bfaa56"
      },
      {
        "path": "tests/contracts/product-catalog-publishing-edge.test.mjs",
        "status": "added",
        "head_sha": "94da5b0f77742749bb3e9e36ed0dac9fb0c05cc1",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/refund-request-atomic-migration.test.mjs",
        "status": "added",
        "head_sha": "3051082f3843877a11a402007eea7b6237987fe4",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/refund-unified-approval-edge.test.mjs",
        "status": "modified",
        "head_sha": "c6db32683de04939ab1c4f352c58a94bf8d006d7",
        "staging_sha": "8d79177825778c72bbb7e3cf1ac52e593cbd879a"
      },
      {
        "path": "tests/contracts/staging-passwordless-e2e-contract.test.mjs",
        "status": "modified",
        "head_sha": "2dca7e24f93392447eda567a98583c7af093304d",
        "staging_sha": "115f9340094bd766668e6341ee9da5fb6fac7c57"
      },
      {
        "path": "tests/contracts/supabase-menu-recipe-adapter.test.mjs",
        "status": "modified",
        "head_sha": "affbf62abc9f175a4e9a2040df8776a0329ee61c",
        "staging_sha": "2fbd39d30f99e6f07c122c64ea783f9d2343cb9d"
      },
      {
        "path": "tests/contracts/supabase-order-workflow-adapter.test.mjs",
        "status": "modified",
        "head_sha": "0a457a76fd5a7e040bb7a3725f5d7f1f434cef75",
        "staging_sha": "f2162d50b8504026dbbbcfc9912a7d96339bc467"
      },
      {
        "path": "tests/contracts/supabase-pos-cart-adapter.test.mjs",
        "status": "modified",
        "head_sha": "3303cfd5e527b47e95fb84dab6db7512b038be29",
        "staging_sha": "3df98bda4beac35da47aaf7dc984ce3f02f87af7"
      },
      {
        "path": "tests/contracts/supabase-pos-workflow-adapter.test.mjs",
        "status": "modified",
        "head_sha": "51350154bc425697df9bb7a71fcb832ae43143a7",
        "staging_sha": "96f177ec559f3c42c85ffd8a38fddc8032819b1a"
      },
      {
        "path": "tests/contracts/tenant-refund-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "fc372ce8dd95302f4a02c1df475507b06060f996",
        "staging_sha": "2ae107e71299daef366de0b8a68f2b59956e7384"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "d5a29465490fbf89eebbc6044e2969b32b88ca2e",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "c1c3f289973d86e74b72fc3c1faa76ed9a4e391d",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      },
      {
        "path": "tests/staging/kds-pos-stock-positive.mjs",
        "status": "modified",
        "head_sha": "6f681aedcde55cb0e344e87912ba7ce8163e2698",
        "staging_sha": "0a383a09614475391bb32bed6d4e6d41dc9509d7"
      }
    ]
  },
  {
    "pr": 162,
    "title": "[Draft] Executive sales monitor and POS workflow foundations",
    "head_sha": "7413af0a9aa5dfce22103e4e209fffe61a2f8543",
    "base": "feat/executive-pos-order-workflows-20261128",
    "unique_delta_count": 68,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "9e2a7e57211512ce37bfa966fd78eb7fc920eb8f",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/implementation/sql/EXECUTIVE_T01_T02_APPROVAL_AND_SALES_SOURCE.sql",
        "status": "added",
        "head_sha": "3cfcd8e44f88ca1624d627d5c49848ed63876146",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/EXECUTIVE_T01_T02_STAGING_ACCEPTANCE.sql",
        "status": "added",
        "head_sha": "ca90eaf684e2dc83d5784ea014b48e3d429653a6",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "4ad1265a470ef13b0e1927795b3821f7daea03b4",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "src/branch-product-availability.mjs",
        "status": "modified",
        "head_sha": "62ebb7fd3a23810bde565082ff9de726beedd889",
        "staging_sha": "42a102f3375fefcfcd0e8e432039c170a3decbc0"
      },
      {
        "path": "src/business-order-number.mjs",
        "status": "modified",
        "head_sha": "753b33ab86ef8eef1796d86432f5f0551f563375",
        "staging_sha": "a238e268b91a5c01b1bed0bb08e872b963eaa564"
      },
      {
        "path": "src/executive-approval-center.mjs",
        "status": "modified",
        "head_sha": "1234dcc1ead3ba893022fe7a783ada5d47d2895c",
        "staging_sha": "5fd84d176211506154678e26fc2958d2364e08c2"
      },
      {
        "path": "src/executive-approval-service.mjs",
        "status": "added",
        "head_sha": "09c3af1a9bd8113e29574b8f7f090c351195eb78",
        "staging_sha": null
      },
      {
        "path": "src/executive-sales-monitor.mjs",
        "status": "modified",
        "head_sha": "089463fd8df84d2aee0725effdc2109f85feb91f",
        "staging_sha": "fd2d23d0910fbef6e504f4039bb3f4be95c1fc80"
      },
      {
        "path": "src/inventory-adjustment-approval.mjs",
        "status": "modified",
        "head_sha": "2ea68f558d60b436a2ff93fee91d63e6d0b85497",
        "staging_sha": "eb19f36ce76953d787e0a5d552473bcf6da82f80"
      },
      {
        "path": "src/inventory-balance-service.mjs",
        "status": "modified",
        "head_sha": "50ef0693010688125bbccd016ad3d9d911dae17d",
        "staging_sha": "5f01484ed61c2da97c42bbe77b444bbbfb4847e0"
      },
      {
        "path": "src/inventory-cycle-count.mjs",
        "status": "modified",
        "head_sha": "897de4e67fbf6bfb36811440d8da7c9fae2f41b7",
        "staging_sha": "756c4526057bf31d6c2c8591d5d75ca8bcd02f07"
      },
      {
        "path": "src/inventory-reorder-planner.mjs",
        "status": "modified",
        "head_sha": "7989f40c24c483b332f51d54d835fe560a628cbb",
        "staging_sha": "44cba3373548523afa7963be4273de681d0818e8"
      },
      {
        "path": "src/inventory-stock-buckets.mjs",
        "status": "modified",
        "head_sha": "ccbf375901e7bff6f02d81271172214e543a4770",
        "staging_sha": "0932ea44ed1585ceddb574925951b9663226383f"
      },
      {
        "path": "src/inventory-uom-conversion.mjs",
        "status": "modified",
        "head_sha": "ae922be8d8a9643dba714e6bc1139ee8f5e8a0bc",
        "staging_sha": "6d23b3535bd6e3c2ea39e6618bb11cc68252bf66"
      },
      {
        "path": "src/kds-lifecycle.mjs",
        "status": "modified",
        "head_sha": "38776c0b8c3975552adf4cff1263c369efdc9722",
        "staging_sha": "a4c5416a2df2e49226a59d6848b142c61d35803a"
      },
      {
        "path": "src/kds-prep-sla.mjs",
        "status": "modified",
        "head_sha": "6638d9a254516b1ea9152034e16ac77ed3256e1a",
        "staging_sha": "e65f7e957f8f4c1ba8dddaa7f21dec1317c55344"
      },
      {
        "path": "src/kds-station-board.mjs",
        "status": "modified",
        "head_sha": "59184181f92b9c4fa765ab146e6414c626660f5b",
        "staging_sha": "978a1214def34d3ff0e6676d091442296768ed07"
      },
      {
        "path": "src/menu-stock-availability.mjs",
        "status": "modified",
        "head_sha": "dd1009cf6306aecca160eff847f3bd7d1310958a",
        "staging_sha": "6f4a7cbcc29ace942ff11516686b0837dc8ae97e"
      },
      {
        "path": "src/order-availability-policy.mjs",
        "status": "modified",
        "head_sha": "09bfdc4d7a015f65c0029377229577a021d8e8c0",
        "staging_sha": "3c439fa24992bf0dbb253d33f629cb8e2420aebb"
      },
      {
        "path": "src/order-branch-router.mjs",
        "status": "modified",
        "head_sha": "8c645190fabdf33959dfbca49fa03e3a0586e779",
        "staging_sha": "d328c349745946a60e72de2f94e381a188078e13"
      },
      {
        "path": "src/order-cancellation-history.mjs",
        "status": "modified",
        "head_sha": "cad3abcc51d8c146b3dbece59022d775beeeec4e",
        "staging_sha": "0b65031b32a6a6af17b175506d9e415cc00fed73"
      },
      {
        "path": "src/order-notification-dispatcher.mjs",
        "status": "modified",
        "head_sha": "3fcc1921f58802ed25d743dbf0f363760692ddfd",
        "staging_sha": "87de1e11f84910df4b20de61c3ededf41bedeb69"
      },
      {
        "path": "src/order-payment-fulfillment-state.mjs",
        "status": "modified",
        "head_sha": "19a92ff23a9f9ae38a3fef9e95805d8088079af7",
        "staging_sha": "b0498aaec042fb6c1a5ce8326c10d9b32c51eb33"
      },
      {
        "path": "src/order-timeline.mjs",
        "status": "modified",
        "head_sha": "49aa335a13f9050ff7f20f6f23858f538f15bd21",
        "staging_sha": "592705c635effbeaf9587c3d007199a0112c84c8"
      },
      {
        "path": "src/order-unified-queue.mjs",
        "status": "modified",
        "head_sha": "3bc23393b8be4aa1fbd276585332c8155efa5690",
        "staging_sha": "fa94ce310ae72583ee77d2970cb2cc1cb3aa78ce"
      },
      {
        "path": "src/pos-cart.mjs",
        "status": "modified",
        "head_sha": "3fd53664b981f475c52ddfd185cfb7887ca88447",
        "staging_sha": "55a7797f10c7a328b7f35e3460b58eacf64b5672"
      },
      {
        "path": "src/pos-cash-drawer.mjs",
        "status": "modified",
        "head_sha": "652aad32eece008faa967e9067f75f3fe4ecebc9",
        "staging_sha": "aa97a9d00722093925d63f681a25c100ca800476"
      },
      {
        "path": "src/pos-order-type.mjs",
        "status": "modified",
        "head_sha": "3df3e43a4680200275cce46ab963258cae272a66",
        "staging_sha": "1dac1e8e4d1d0472866555e314fbbd4354f7537b"
      },
      {
        "path": "src/pos-payment-methods.mjs",
        "status": "modified",
        "head_sha": "1f02343de174f239a94d2a39961ed19e84cefbc3",
        "staging_sha": "5c02037ce326587d99539c37e8cc4bd984b2046c"
      },
      {
        "path": "src/pos-refund-void-workflow.mjs",
        "status": "modified",
        "head_sha": "e1f91977257172351cd79f886b4adfb77cb3001f",
        "staging_sha": "10cef98324d6dc55203b3c4086cc15d27f2fe2d2"
      },
      {
        "path": "src/pos-shift-workflow.mjs",
        "status": "modified",
        "head_sha": "ae8a2dc0634793db9b3e1c2724e126bd046a5e7e",
        "staging_sha": "119ebdcd9b7957c2e5b1b51a92d05c5e0f00299d"
      },
      {
        "path": "src/pricing-policy-engine.mjs",
        "status": "modified",
        "head_sha": "e04d66ef9c5a216cebaf731575a05e089e16b8b5",
        "staging_sha": "026bbb190d2c93264851fedb21304c0920dbb0c0"
      },
      {
        "path": "src/procurement-stock-reconciliation.mjs",
        "status": "modified",
        "head_sha": "b632906dd9b31bc7a58fecec8221542e068f7733",
        "staging_sha": "1a242ec7df1604fb884bc6dcc666c9418d3a5357"
      },
      {
        "path": "src/product-catalog-admin.mjs",
        "status": "modified",
        "head_sha": "1c0c346fce9597a915500cd2016ed4da96cbd1e1",
        "staging_sha": "605577e7f1edbdf104eed62a87543a7b5b1270b1"
      },
      {
        "path": "src/production-consumption-reconciliation.mjs",
        "status": "modified",
        "head_sha": "741577442f35c33400fc46aef1a6c222a3a12955",
        "staging_sha": "3a6685aad0b531f0fa358b69ec0ddc980db81609"
      },
      {
        "path": "src/production-mode-router.mjs",
        "status": "modified",
        "head_sha": "ebd160033915dfd2245fd2c8883e674106ca8b14",
        "staging_sha": "2805b651f3c2323f99816d661c0cad5dd84c7759"
      },
      {
        "path": "src/production-prep-planner.mjs",
        "status": "modified",
        "head_sha": "f21ba46d1c22d1f1f084c1a5eb22f1a1b91c40c8",
        "staging_sha": "8d0de7a4c1996a52f0853ab47d39365fbbd1839d"
      },
      {
        "path": "src/recipe-bom-editor.mjs",
        "status": "modified",
        "head_sha": "f4ab960576d9b45df56a6664a4150f0ac4f4eac4",
        "staging_sha": "61cc72b4eb55d7725cc73ee288a8ff8c9cf0dde4"
      },
      {
        "path": "src/recipe-change-workflow.mjs",
        "status": "modified",
        "head_sha": "ec49af7cdd3b2c8b44042a2455ed2dfe0ef5d0d2",
        "staging_sha": "e174125576aa9cabdb458606b32fa37a46516e80"
      },
      {
        "path": "src/recipe-version-lifecycle.mjs",
        "status": "modified",
        "head_sha": "e3641a5991df4325c71299b76c30482bdff87aaf",
        "staging_sha": "a89dfffdaa143e2a25c61c02f37875110b8f6731"
      },
      {
        "path": "src/recipe-yield-costing.mjs",
        "status": "modified",
        "head_sha": "8ba17f574072972e6a5d6cab9feff31c14b5ed27",
        "staging_sha": "7a6a9ef777f114c9d56357c005960e03f3d31c5f"
      },
      {
        "path": "src/stock-movement-ledger.mjs",
        "status": "modified",
        "head_sha": "8b354055aff4c1ad46f4ee47460e065cc203fa26",
        "staging_sha": "04e86fc94f22a41d06fdbd64cfeb2c2423b90c73"
      },
      {
        "path": "src/warehouse-location-tree.mjs",
        "status": "modified",
        "head_sha": "9bdc369786a01ad518103612a4d7e313bbb02bf5",
        "staging_sha": "7b3c8618accd22f2cb33c125f8555eb7eb21fbb5"
      },
      {
        "path": "supabase/functions/_shared/executive-sales-monitor.mjs",
        "status": "added",
        "head_sha": "089463fd8df84d2aee0725effdc2109f85feb91f",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "b4a7d33f2aa9a23de1cd3d5dfe0773b6bf064d50",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/executive-approval-center-ui-contract.test.mjs",
        "status": "added",
        "head_sha": "12e3d80eaa874e4e47759928e69335ccec1028d0",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-approval-center.test.mjs",
        "status": "modified",
        "head_sha": "ec1f85117dc1a4a3d36cced5ecfc983aebb804c6",
        "staging_sha": "f262b24782100ff8f1af3d6db88acde646e35cf8"
      },
      {
        "path": "tests/contracts/executive-approval-edge-contract.test.mjs",
        "status": "added",
        "head_sha": "3c393daa6c704acbe5c477d9f211e39c5d554142",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-approval-service.test.mjs",
        "status": "added",
        "head_sha": "bd47f5e756647dbb9c23b64aceef2ed22bcfd14c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-approval-ui-contract.test.mjs",
        "status": "added",
        "head_sha": "5595ea89399673e00f8f2f877286b87d28faefc6",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-sales-monitor-acceptance.test.mjs",
        "status": "added",
        "head_sha": "44dc380528105e42d2bf7343b624ad2c7df6f42c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-sales-monitor-attribution.test.mjs",
        "status": "added",
        "head_sha": "aa270360c52b3850060decf5ef26b64d29270c5e",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-sales-monitor-edge-contract.test.mjs",
        "status": "added",
        "head_sha": "9b3a2cc0dbc11a05d0cda55ab05ac6d1c2beb857",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-sales-monitor-ui-contract.test.mjs",
        "status": "added",
        "head_sha": "c117b170ad404b8eb9ce6df77cd023088a9c4da9",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-t01-t02-sql-source-contract.test.mjs",
        "status": "added",
        "head_sha": "1c85fdadcf5f51bc6db31aa1d579e595df02b8dc",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/inventory-warehouse-workflows.test.mjs",
        "status": "added",
        "head_sha": "9f56cc5281c54022bb4f8d08dc326e3f571c3c46",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/kitchen-production-workflows.test.mjs",
        "status": "added",
        "head_sha": "12d7acb5d98bcc2776be8cccb61d825ba9a5c1a5",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/menu-recipe-engineering-workflows.test.mjs",
        "status": "added",
        "head_sha": "5a2b209c2637c369849ff4dc6538056fa51d4768",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/order-management-workflows.test.mjs",
        "status": "added",
        "head_sha": "68f9829054018679b11233f69e4aa4806d166767",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-cash-drawer.test.mjs",
        "status": "modified",
        "head_sha": "889cdbac812172591ae3e395c2d3233f52b19b73",
        "staging_sha": "9712c1ad7b9325fcc94f501e16bd48c145d451f4"
      },
      {
        "path": "tests/contracts/pos-core-workflows.test.mjs",
        "status": "added",
        "head_sha": "178034c504f52d8727c63affdb6c23341995abf5",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-split-tender-edge-contract.test.mjs",
        "status": "added",
        "head_sha": "f320fcd25b52f57994e98c0e0754a90b53ffa10f",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-split-tender-ui-contract.test.mjs",
        "status": "added",
        "head_sha": "4013cb8d7a04ad8ed2dfe4f4a0783b0d61072e38",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "63d25f9524c412972eaa58aeff4a740622f69035",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/executive-approval-center.test.mjs",
        "status": "added",
        "head_sha": "03fe479fa256e76c8cb3960bd3e6b3d254f9db0b",
        "staging_sha": null
      },
      {
        "path": "tests/executive-sales-monitor.test.mjs",
        "status": "added",
        "head_sha": "d77a1d78a01e4f07b8ac8d3dda1fd25763b84ce6",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "7db38fe6b750c78d5d54ecd225ae7783c17cc1ad",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 278,
    "title": "chore(staging): controlled port of unapplied Cash and procurement migrations",
    "head_sha": "23b28236ed42be331c134c5c763e8ff54b13ed36",
    "base": "staging",
    "unique_delta_count": 9,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-apply-approved-migrations.yml",
        "status": "added",
        "head_sha": "4d015c0a053073509ff76fd1b089c677d40b57c4",
        "staging_sha": null
      },
      {
        "path": "docs/release/MIGRATION_PORT_RECONCILIATION_2026-12-11.md",
        "status": "added",
        "head_sha": "a06b558b5d4566f2010037d24b47f86894b253ee",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205100000_pos_historical_cash_finance_approval_gate.sql",
        "status": "added",
        "head_sha": "a2f56e7f82ecf89b6984b36ae1d30ae7080a02da",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205120000_harden_historical_cash_backfill_source_evidence.sql",
        "status": "added",
        "head_sha": "096ff7715546cf97e3442e4dfd0def1b259524a8",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql",
        "status": "added",
        "head_sha": "6ad7d91128f28b526c5d786626af643101526890",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205165400_procurement_supplier_invoice_intake.sql",
        "status": "added",
        "head_sha": "27b44a8a6832882fc05092a818f7c67147d7a034",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205173000_procurement_supplier_three_way_ap.sql",
        "status": "added",
        "head_sha": "987b2403180b20316d98105775b2952d9cf1c63b",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205174500_procurement_supplier_payment_settlement.sql",
        "status": "added",
        "head_sha": "10990bdb8f1b5d07f0604bb05fe9cfdd2354b97d",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "afddf4e738ac56648e29e3ac0e4c7ded9ffcc3b2",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      }
    ]
  },
  {
    "pr": 217,
    "title": "Fix/historical cash materiality sql guard 20261205",
    "head_sha": "004f644027f99a17f38a744a4db3e3d613dcb980",
    "base": "main",
    "unique_delta_count": 113,
    "unique_deltas": [
      {
        "path": ".github/workflows/150-branch-concurrency.yml",
        "status": "modified",
        "head_sha": "760a62c94e374144ceff418f2b04f3f97d55a630",
        "staging_sha": "ab07c810d2bf85f98e46c6b58acedc5735b1108f"
      },
      {
        "path": ".github/workflows/crm-disposable-db.yml",
        "status": "modified",
        "head_sha": "e3888e265c486e335e873ccd842a65429b31f188",
        "staging_sha": "63dd1f1b770802537b6ec0751d6df54bcf79182f"
      },
      {
        "path": ".github/workflows/disposable-backup-restore-drill.yml",
        "status": "modified",
        "head_sha": "3c596ef163e0c5cd87778c5179a700674cb39564",
        "staging_sha": "fc4e6a79d93a2b55af6108836b816048da386508"
      },
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "f649cb6a3afa1fec85b86965d060a53c4f19bdfe",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/feature-acceptance-midtrans.yml",
        "status": "modified",
        "head_sha": "c0c370326faefcdfc4c53a018e8d35f760b98d2e",
        "staging_sha": "c62f4f265aa549346b392469e33aea6ebfcdc1e3"
      },
      {
        "path": ".github/workflows/internal-table-deny-policy-contract.yml",
        "status": "modified",
        "head_sha": "71daf49cf9ffe2084c0da8a7e11181e3d25321cf",
        "staging_sha": "9801cfa844c472d9c524be6f94dbdc534d05ac11"
      },
      {
        "path": ".github/workflows/procurement-receiving-contract.yml",
        "status": "modified",
        "head_sha": "927469f9870fd40f329254d739eb10fafd583bf5",
        "staging_sha": "82b27d150bdadf8aaf21e9588ab34d8394fabc76"
      },
      {
        "path": ".github/workflows/procurement-requisition-contract.yml",
        "status": "modified",
        "head_sha": "11a3a26355145049e2723064ff4623ae663d6b73",
        "staging_sha": "039ef6cda655ed693a22875e9282c5e697280509"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "9d0462cac54bde4a4dbfa480d706f353f2e0cb5e",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/reseller-e6-staging.yml",
        "status": "modified",
        "head_sha": "b7ad574d6f1ca4b449580363332f22cd793c0c9a",
        "staging_sha": "194a1e869b31dc430771d8a300fc297eced0cbcf"
      },
      {
        "path": ".github/workflows/staging-auth-tenant-negative.yml",
        "status": "added",
        "head_sha": "9ca8ec1e4fb6da00ae935802361df1a3b37aae03",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-cashier-access-acceptance.yml",
        "status": "modified",
        "head_sha": "0d4529ccf3b4059b2a33b1de4ae3d1525daa4e5d",
        "staging_sha": "eb70bf5c2d8ed8a15b969ec52e4e2d0ac5d3194c"
      },
      {
        "path": ".github/workflows/staging-cashier-pos-e6.yml",
        "status": "modified",
        "head_sha": "e8e4b3bbf3834a6e510ed32115f334a86d838741",
        "staging_sha": "84754c76d2cb6bf5a52e5961d8c7b5bde01447e7"
      },
      {
        "path": ".github/workflows/staging-historical-cash-adjustment-submit.yml",
        "status": "added",
        "head_sha": "5a76131b2102fd22771d66a36509c1f245b7e5e9",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-historical-cash-backfill.yml",
        "status": "added",
        "head_sha": "3e25e116f32e3ea0bf3ba4b0c90f2d8573d71ceb",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
        "status": "modified",
        "head_sha": "824271688bcddeeab6790a81168a09ea1902e519",
        "staging_sha": "6ba0bde6e15e4fed34ae5f7753d8efb2ce059681"
      },
      {
        "path": ".github/workflows/staging-kitchen-kds-contract.yml",
        "status": "modified",
        "head_sha": "c1224b59cfcf48b78e1075e05a0035b09b043779",
        "staging_sha": "8ec49caf23f1783903a168419f03342e9a42023f"
      },
      {
        "path": ".github/workflows/staging-p0-http.yml",
        "status": "added",
        "head_sha": "37a090c36c37fdd5a0b8efe8309b5568515df4dd",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-procurement-positive-e2e.yml",
        "status": "modified",
        "head_sha": "f5fc51b40cada2549619e78c8771b2b228525983",
        "staging_sha": "7c6f1929b681ba42f1551937cbcaf7b8d6e87b81"
      },
      {
        "path": ".github/workflows/staging-rest-deny-runtime.yml",
        "status": "modified",
        "head_sha": "28bb75d0074fd64416768d8522691fd645431395",
        "staging_sha": "6097977aaebdf79bf9480e11a6a3e854b968ea8b"
      },
      {
        "path": ".github/workflows/staging-tenant-b-fixture-cleanup.yml",
        "status": "added",
        "head_sha": "1944c0f9f1a304b4044d04fd296cafc4d638f4e6",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-tenant-isolation-acceptance.yml",
        "status": "modified",
        "head_sha": "28d8687ca96aef8fb05afe5291468074db75361d",
        "staging_sha": "89c1afe064a44dedd361ef3566c40da939bf7477"
      },
      {
        "path": "docs/STAGING_RELEASE_CHECKLIST.md",
        "status": "modified",
        "head_sha": "126b6c333f2e7104d7d1e4cf450bbd67d344122b",
        "staging_sha": "77aaefd396322d7006060c7cb6a2ee46f6822928"
      },
      {
        "path": "docs/audit/FNB_OS_SECURITY_AUDIT.md",
        "status": "modified",
        "head_sha": "0d2185f5e61d7c9e3843f3c1d465fdf0e50411aa",
        "staging_sha": "9a334baf442947b89a612960c926d8340180b7ec"
      },
      {
        "path": "docs/implementation/150_BRANCH_CONCURRENCY_DRILL.md",
        "status": "modified",
        "head_sha": "a219bca471e9e8e2474b0e81caab8a4991a2b6af",
        "staging_sha": "0b9e6d196066e84e5172b8cdaaadd6ed33427709"
      },
      {
        "path": "docs/implementation/BACKUP_RESTORE_DRILL.md",
        "status": "modified",
        "head_sha": "4fdd76b09258976b10950f53495b7bd9f275fb64",
        "staging_sha": "ddfd94704fe4da3220b8a2c8b0133e08d34ff0d6"
      },
      {
        "path": "docs/release/2026-12-04-historical-cash-tender-backfill-workflow.md",
        "status": "added",
        "head_sha": "8207bb63af098d355954a61088f4f411a97926be",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "15c4ad8cef01c115eebad8c466892cbc1d4c9d9b",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "scripts/qa/150-branch-concurrency.sh",
        "status": "modified",
        "head_sha": "22b7343e90b934aa9c18280ad91f09c3412c4d8a",
        "staging_sha": "b2ffafcecd15ac7445e72545c82b963c09dd929e"
      },
      {
        "path": "scripts/qa/cleanup-tenant-b-extra-membership.mjs",
        "status": "added",
        "head_sha": "ac2928cc79dfe8a8e11b3c4e8706640f6ae04f3a",
        "staging_sha": null
      },
      {
        "path": "scripts/qa/pos-cash-forward-fix-replay.sh",
        "status": "modified",
        "head_sha": "276172424c9d4567b07a6488250aecf4bbd6df3a",
        "staging_sha": "3316c4da5d05546999f4623490af38639e234fc8"
      },
      {
        "path": "scripts/qa/pos-tenant-bom-consumption.sh",
        "status": "modified",
        "head_sha": "8c3dead03671c700216c960eee27a5c2051c67ac",
        "staging_sha": "6a77eaf5a88ae7fd34fcf835902c55518e25b1da"
      },
      {
        "path": "scripts/qa/reseller-e6-staging.mjs",
        "status": "modified",
        "head_sha": "16bf0711d1b43459ce5246eb214e07d6b233faa6",
        "staging_sha": "517975c435e531f3d83fcc2083df78d85a1ab10a"
      },
      {
        "path": "scripts/quality-checks.mjs",
        "status": "modified",
        "head_sha": "76d9890aa981167b5c7de871dbec975602a175dc",
        "staging_sha": "c33877241f4e479a8beb78f1fd85f65f6849e004"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "99cadbb51bf3720f655459742a4759eb082b024d",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/supabase-menu-recipe-adapter.mjs",
        "status": "modified",
        "head_sha": "84377402581635ccaef33aa65e90694e4427ab74",
        "staging_sha": "5e4d29d1a46ccd1fbece2a75ad578ddddcf7d677"
      },
      {
        "path": "src/supabase-pos-workflow-adapter.mjs",
        "status": "modified",
        "head_sha": "d8788b235038c3f461720f434ab822c44aa2804b",
        "staging_sha": "0775b26029681ee27d9e1630f23ec4948258b0e0"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "2663d1706908bc9eaf8a6058afaee3478d53bf26",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions.ts",
        "status": "modified",
        "head_sha": "a167265c75ad54f8b0b2253002a05b812e195a3e",
        "staging_sha": "077bde431e3b1e4663108e21d704d933cb1ebd02"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions_test.ts",
        "status": "modified",
        "head_sha": "bfb9a3cfec7b57f764b1cf13bea32a5233f9f88d",
        "staging_sha": "378e39bf4f4863aaf3a92e0ed0e1fd4880fa1fc1"
      },
      {
        "path": "supabase/migrations/20261128101500_executive_sales_monitor.sql",
        "status": "added",
        "head_sha": "58ef1c259ce1dc4f5864b9402c05b6d6b284a707",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128102000_executive_approval_center.sql",
        "status": "added",
        "head_sha": "607ab5f3a2cfb5defe5e9cf91a71f2910846bdb2",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128103000_pos_shift_cash_workflow.sql",
        "status": "added",
        "head_sha": "18f2ab2bef55ca01aa4833b28b6e65e4af9d397f",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128103500_order_state_transition_atomic.sql",
        "status": "added",
        "head_sha": "6bc1e551224f65efabd11f7a4b420296aec0ed70",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128104000_pos_sale_fulfillment_types.sql",
        "status": "added",
        "head_sha": "499ac1ec9480dad0f89967ceacfe3b1e0e31a2c1",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129050000_menu_recipe_workflows.sql",
        "status": "added",
        "head_sha": "a8c5d72b96d6b028609c99b809dafcb830eb1eff",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129051000_kitchen_production_workflows.sql",
        "status": "added",
        "head_sha": "c60994be66b77b9e8c32f38869ac61e701d2ca45",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql",
        "status": "modified",
        "head_sha": "d0d65927fd3154a58f5997a5fc1043faeb8571d9",
        "staging_sha": "6a25092327c2d5889ddaa228b3b99c46728a9612"
      },
      {
        "path": "supabase/migrations/20261129153600_pos_manual_approval_atomic_tender_finalize.sql",
        "status": "added",
        "head_sha": "622999519057e4d563faf9faa44e4cb473e57b52",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130102000_pos_cash_tender_receipt_finance_finalization.sql",
        "status": "added",
        "head_sha": "8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130102500_kds_ticket_item_tenant_scope.sql",
        "status": "added",
        "head_sha": "89af45d083c8ab02fabac72734c47674b4fc2d2e",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130103000_admin_profile_audited_security_definer_owner_guard.sql",
        "status": "added",
        "head_sha": "5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130110000_tenant_invite_auth_lookup_security_definer.sql",
        "status": "added",
        "head_sha": "0b7236e8ff2843f93e14ef97d10649d62b534539",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130120000_crm_customer_segmentation_atomic.sql",
        "status": "added",
        "head_sha": "516f6ea0dc61e0ff84134f1a6765678ae42153a9",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql",
        "status": "added",
        "head_sha": "d0d0423e64be5008a9b8b194e8846f5aeadda89b",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261203120000_pos_cash_reconciliation_idempotency_close_gate.sql",
        "status": "added",
        "head_sha": "a44e8b3d9e6c7cd1c056d0c0ee1d042c64467bfe",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261203123000_pos_cash_tender_allocation_forward_fix.sql",
        "status": "added",
        "head_sha": "d0c067e176c2c1502dfbc3c84270c241e50e552d",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261203130000_pos_sale_tenant_recipe_bom_consumption.sql",
        "status": "added",
        "head_sha": "b5329a4a590e79852c3e2d80a2aae08e1e0b2b88",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261203134000_pos_cash_preallocated_tender_finalization.sql",
        "status": "added",
        "head_sha": "ea521bee1fe8bd5b64d4372a6bbdc6e096d908f1",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261203140000_tenant_cashier_membership_access_atomic.sql",
        "status": "added",
        "head_sha": "e093a748552a3ea0d26a9eb464d8d76c50b9004d",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261204194610_enforce_historical_cash_materiality_at_posting.sql",
        "status": "modified",
        "head_sha": "17e1422afb75e98b4e70d6a3e83b95260151924c",
        "staging_sha": "40c35a8fca112775c670103d965ca06c93feceb3"
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "dbe2fe1c94668934485d80486e9d53239f695a7a",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/finance_prior_period_adjustment_approval_posting.test.sql",
        "status": "added",
        "head_sha": "0b3d91107e36f6d20c3b07bd0fdb177da844aa1d",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_historical_cash_backfill_fail_closed.test.sql",
        "status": "added",
        "head_sha": "d429cce20c1f0e17a4c684bf35e017e9ef1195db",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_sale_tenant_recipe_bom.test.sql",
        "status": "modified",
        "head_sha": "4af8f5d27e34062a9f843bdf5e6c10ca644e35e3",
        "staging_sha": "2b76c735e37a62a14d65d3fb7b659973c667f048"
      },
      {
        "path": "supabase/tests/tenant_direct_client_rls_contract.test.sql",
        "status": "modified",
        "head_sha": "d573a858f4b633f489fc2f15363f58570c2ba92c",
        "staging_sha": "978b8c155f00d3f10013b07da51618f4444cc095"
      },
      {
        "path": "tests/contracts/command-center-contract.test.mjs",
        "status": "modified",
        "head_sha": "e776f619966c0beb05afb56f60d070f0ac8fa6ba",
        "staging_sha": "da41243e7d5820c0b08d0852e2c50e023680db25"
      },
      {
        "path": "tests/contracts/executive-approval-center.test.mjs",
        "status": "modified",
        "head_sha": "000ca61a082c91ee93bc671cc81822466da96058",
        "staging_sha": "f262b24782100ff8f1af3d6db88acde646e35cf8"
      },
      {
        "path": "tests/contracts/executive-sales-approval-sql-draft.test.mjs",
        "status": "modified",
        "head_sha": "f5dcecc6c0c771e01e286a7d991dc3a5e878f77a",
        "staging_sha": "be7d4e7a42173225e7381320e6169e63a2f22b96"
      },
      {
        "path": "tests/contracts/executive-sql-migrations.test.mjs",
        "status": "modified",
        "head_sha": "53bf48903a4ebaca9882879c8227cde4f0872eaa",
        "staging_sha": "33f95efc3edf8dcdffefe09062162f76a4fc447c"
      },
      {
        "path": "tests/contracts/historical-cash-backfill-workflow.test.mjs",
        "status": "added",
        "head_sha": "a2b9bf819ccfba313d0718367673e54fe2702c88",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/kitchen-kds-offline-contract.test.mjs",
        "status": "modified",
        "head_sha": "6d53d5832e352fec4813baf98f24a4931d07fc33",
        "staging_sha": "93c2eb7a0446b516491aa7ddf4feba44faad51c6"
      },
      {
        "path": "tests/contracts/migration-source-recovery-contract.test.mjs",
        "status": "modified",
        "head_sha": "54f2557b92c2061d4d873f3fc2a325ebb90a3e61",
        "staging_sha": "99caaab6e2ace4ea067f74683d905ca70aa5e893"
      },
      {
        "path": "tests/contracts/order-management-sql-draft.test.mjs",
        "status": "modified",
        "head_sha": "3cd0e38f5b91510d36132a170f0a38e1cd9715c2",
        "staging_sha": "8389f3ec0430e6260a5e1bd992323f1f38cab12b"
      },
      {
        "path": "tests/contracts/order-state-transition-sql.contract.test.mjs",
        "status": "modified",
        "head_sha": "a9d004a2f3457e0179860d8fe9f6ba2e2eddabf8",
        "staging_sha": "83092673cadb6fec658a6a75a0d3b67a21bdc988"
      },
      {
        "path": "tests/contracts/pos-payment-methods.test.mjs",
        "status": "modified",
        "head_sha": "d8b2723f498cb7e13a7d8d1252d7b04fdb9a7c3f",
        "staging_sha": "6d0ef16e4008073c9eb6eb192c04a8de6d99a6ea"
      },
      {
        "path": "tests/contracts/pos-payment-provider-fail-closed.test.mjs",
        "status": "modified",
        "head_sha": "c60ca7e7fd51c54525f9de6778888af1038fd914",
        "staging_sha": "1b14a59e28ee60252505b33857e4eed8968a8e2c"
      },
      {
        "path": "tests/contracts/pos-sale-fulfillment-types.test.mjs",
        "status": "modified",
        "head_sha": "5ee7780c34cdc5a527a38e641cdc88c22892526a",
        "staging_sha": "db2defc833332c682ca6b7fb46dc9be11eddc294"
      },
      {
        "path": "tests/contracts/pos-shift-cash-migration.test.mjs",
        "status": "modified",
        "head_sha": "884cfbdf6e1eea2dcd03f8d456abb046ca0ea552",
        "staging_sha": "94cc58137523fab2afef4556ddbc3b5a1ae1b4de"
      },
      {
        "path": "tests/contracts/procurement-receiving-contract.mjs",
        "status": "modified",
        "head_sha": "7910369fcd370a38fdd747db9a496bbd96e45c79",
        "staging_sha": "2d651d2f4250d2de0cd2c4968908394c06b1c2c7"
      },
      {
        "path": "tests/contracts/refund-unified-approval-edge.test.mjs",
        "status": "modified",
        "head_sha": "8f6e888fde728b185c8b12d3635fcea3f4b56159",
        "staging_sha": "8d79177825778c72bbb7e3cf1ac52e593cbd879a"
      },
      {
        "path": "tests/contracts/reseller-e6-stable-fixture-contract.test.mjs",
        "status": "modified",
        "head_sha": "966096720c0fb2f363c5adb7b5a85af20a978bc2",
        "staging_sha": "dc112da37773cfead44ae09d599e7438a2711c08"
      },
      {
        "path": "tests/contracts/reseller-payment-instructions.test.mjs",
        "status": "modified",
        "head_sha": "f8e1e8986cd82b88df21ee6c7bcad07dd7965d85",
        "staging_sha": "b05669780e6e121688c4858991383c7a3e5b2583"
      },
      {
        "path": "tests/contracts/staging-cashier-pos-e6-workflow-contract.test.mjs",
        "status": "modified",
        "head_sha": "a83b6162152d6336daa875d12cdffc959fbfe117",
        "staging_sha": "282bf6cb069a341b2c39f9c1456174ae028d7d02"
      },
      {
        "path": "tests/contracts/staging-p0-http-manual-gate-contract.test.mjs",
        "status": "modified",
        "head_sha": "0afda62912816984865583f363d19ff6f60242ce",
        "staging_sha": "77e0bb96ac6e1f4d24c82c4d57f610ac18b29803"
      },
      {
        "path": "tests/contracts/staging-passwordless-e2e-contract.test.mjs",
        "status": "modified",
        "head_sha": "4353a3b69f2374446a302e27b312646abc877994",
        "staging_sha": "115f9340094bd766668e6341ee9da5fb6fac7c57"
      },
      {
        "path": "tests/contracts/staging-secret-workflow-contract.test.mjs",
        "status": "modified",
        "head_sha": "bc6b823a7c9863d91a778f74f65b1f356dd0796b",
        "staging_sha": "8303d61314b6aa306fcad01de9c9c4325fa5197a"
      },
      {
        "path": "tests/contracts/supabase-kitchen-production-adapter.test.mjs",
        "status": "modified",
        "head_sha": "58da0307800b1450c34488ff09a51ad6ab9e3f39",
        "staging_sha": "d5ee58337c5fa55be12d3cc1ad0391ca83920ac7"
      },
      {
        "path": "tests/contracts/supabase-menu-recipe-adapter.test.mjs",
        "status": "modified",
        "head_sha": "b0a0aae9e6f602d362d90c38227a8a26ef5549ad",
        "staging_sha": "2fbd39d30f99e6f07c122c64ea783f9d2343cb9d"
      },
      {
        "path": "tests/contracts/supabase-pos-workflow-adapter.test.mjs",
        "status": "modified",
        "head_sha": "04fa1cf0f0a4bba09ed1af7f972bfb4ec8133ec7",
        "staging_sha": "96f177ec559f3c42c85ffd8a38fddc8032819b1a"
      },
      {
        "path": "tests/contracts/tenant-b-fixture-cleanup-contract.test.mjs",
        "status": "added",
        "head_sha": "3ff34ad8c98a9768bb4a44c40cf75d5d2bb84e39",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-cashier-access.test.mjs",
        "status": "modified",
        "head_sha": "608073d32182045771485454d9b5f79edc19ee4e",
        "staging_sha": "9045158f40cf14caf8b5721da122fe040c48589e"
      },
      {
        "path": "tests/contracts/tenant-fixture-discovery.test.mjs",
        "status": "added",
        "head_sha": "82436583f9875ec1d72e96fcbe7ef76fad9822b1",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-recipe-bom-edge.test.mjs",
        "status": "modified",
        "head_sha": "04f3e1a1762aee5847c3ab083b7f3dcb3acbc689",
        "staging_sha": "ba9e15a655ceeca7bb97369f986f9a3eda424996"
      },
      {
        "path": "tests/contracts/tenant-refund-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "3842c1506e680860893caa18dd62f4432c34af9e",
        "staging_sha": "2ae107e71299daef366de0b8a68f2b59956e7384"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "a35538940181b13737c2feb61b928f61a10c9c24",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/contracts/tenant-service-role-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "234286e994176b38621d7d91029de07a4aabb034",
        "staging_sha": "d0364bddebfaca8bc9318b2487b1cc47ebbabcd0"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "c98341ce93217af03e52fef3a3a3a4bfa1579ab6",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      },
      {
        "path": "tests/runtime/dlice-tenant-jwt-isolation.mjs",
        "status": "modified",
        "head_sha": "3178c8f52152533b303f907b09cc9ca40d8aa9c5",
        "staging_sha": "2f4a0cf51546ef8deab2e23861689d768346780d"
      },
      {
        "path": "tests/runtime/staging-passwordless-auth.mjs",
        "status": "modified",
        "head_sha": "49220b461913d17ae2cdc1bdea68ff0f727aba92",
        "staging_sha": "e5423c1ef9ec047896eff25ba7d7574dc735f63e"
      },
      {
        "path": "tests/runtime/tenant-fixture-discovery.mjs",
        "status": "added",
        "head_sha": "4b87098010d923593de55835286213ba2a8ac5b4",
        "staging_sha": null
      },
      {
        "path": "tests/staging/bootstrap-qa-accounts.mjs",
        "status": "added",
        "head_sha": "03aad95965ea980d1c4451079d4067809e30e848",
        "staging_sha": null
      },
      {
        "path": "tests/staging/cashier-access-positive.mjs",
        "status": "modified",
        "head_sha": "64e42c1106247fb0738104db351558681160a552",
        "staging_sha": "69cc089ba75d0a577521ca7237d3f73edf987f2a"
      },
      {
        "path": "tests/staging/historical-cash-tender-backfill.mjs",
        "status": "added",
        "head_sha": "73a07605ea2df12b1cb83cd4f4c32065eb2d5897",
        "staging_sha": null
      },
      {
        "path": "tests/staging/identity-provisioning.md",
        "status": "modified",
        "head_sha": "b88e2629ef3066aa5a9d061ee10a93183cb3ffc8",
        "staging_sha": "1a38d52d4cb7f2bcc0ebc7452a244a8d321c9b4b"
      },
      {
        "path": "tests/staging/kds-pos-stock-positive.mjs",
        "status": "modified",
        "head_sha": "bcaa8528ad4b3c12702dcbb418929cab2d74321b",
        "staging_sha": "0a383a09614475391bb32bed6d4e6d41dc9509d7"
      },
      {
        "path": "tests/staging/procurement-receiving-positive.mjs",
        "status": "modified",
        "head_sha": "176c6070c0f1d06fee3bd5fecd13fa39da104af9",
        "staging_sha": "f933c4fa72f7d2314e6d09f6e85ddb858fd1739d"
      },
      {
        "path": "tests/staging/procurement-requisition-contract.mjs",
        "status": "modified",
        "head_sha": "b16452790de2c6d15ae074fb580caf0e84f6e194",
        "staging_sha": "ac4fcbce31ffe06cf88bd1bedee6e015169b12d4"
      },
      {
        "path": "tests/staging/rest-deny-policy-runtime.mjs",
        "status": "modified",
        "head_sha": "5dae5322f2a3a8eb237309e6938db47b5b2e5e52",
        "staging_sha": "081c74deff91c3b53809f26026a957659a7f79d1"
      },
      {
        "path": "tests/staging/run-historical-cash-tender-backfill.mjs",
        "status": "added",
        "head_sha": "07eb905002b953a408bb6dc56c7f0a449873f5c1",
        "staging_sha": null
      },
      {
        "path": "tests/staging/run-p0-with-login.mjs",
        "status": "added",
        "head_sha": "0ac87f9baf046d0ace95d6426e8bf4ba45a5c4dc",
        "staging_sha": null
      },
      {
        "path": "tests/staging/submit-historical-cash-adjustment-requests.mjs",
        "status": "added",
        "head_sha": "96e12308b77266a4e3c1e3057c24f6d9548810a3",
        "staging_sha": null
      },
      {
        "path": "tests/staging/tenant-isolation-existing-identity.mjs",
        "status": "added",
        "head_sha": "70c72f4f1a54b8f33b863c0760faf1ec3886f37f",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 238,
    "title": "ci: expose protected staging HR E2E workflow on default branch",
    "head_sha": "9c2017b0332c23467b5d79408eba6f36e90e7076",
    "base": "main",
    "unique_delta_count": 1,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-hr-onboarding-e2e.yml",
        "status": "modified",
        "head_sha": "f6631037460aa453ef65171ce895d512b6556d5a",
        "staging_sha": "a35564574dcab41655f553f0426c60f940767022"
      }
    ]
  },
  {
    "pr": 146,
    "title": "Draft: Xendit Payout v3 adapter for payroll settlement",
    "head_sha": "f0a9678a01cb619e8e996b8810ba15c60c45b8ab",
    "base": "feat/eight-domain-transactional-workflows-20261125",
    "unique_delta_count": 22,
    "unique_deltas": [
      {
        "path": ".github/workflows/payroll-disposable-db.yml",
        "status": "added",
        "head_sha": "e1ca48a12d4a7086363223661ccb0b6cfcf08666",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "7da76882e1a11cbe2af6eed6635c63e7796cb31f",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/implementation/XENDIT_PAYROLL_PAYOUT_V3_CONTRACT.md",
        "status": "added",
        "head_sha": "ca934631c1cd1c672f99c517095893287811cba3",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/HR_PAYROLL_PAYMENT_FINANCE_CLEARING_DRAFT.sql",
        "status": "added",
        "head_sha": "39f671199531742594e5963aef1d426b3bd59789",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/XENDIT_PAYROLL_WEBHOOK_EXCEPTION_DRAFT.sql",
        "status": "added",
        "head_sha": "9df59b7c06782ec1785e87641eb90e3ab8308e44",
        "staging_sha": null
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "c75aa802a81a1edbe7c96853b22345832177510a",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/fnb-transactional-workflows.mjs",
        "status": "modified",
        "head_sha": "d2fffd2ab6eb494e981b04bde1374d114e04855c",
        "staging_sha": "89fe9f25c3d373b7addd25a6cce53253c994217b"
      },
      {
        "path": "src/providers/payroll-payment-finance-supabase-rpc.mjs",
        "status": "added",
        "head_sha": "a9ce5dcdd7f93ef2c4509b6cdfa86d1825892819",
        "staging_sha": null
      },
      {
        "path": "src/providers/xendit-payout-reconciliation.mjs",
        "status": "added",
        "head_sha": "a41c25ace727a6c474e7ff6f8f08994366d8f2db",
        "staging_sha": null
      },
      {
        "path": "src/providers/xendit-payout-v3.mjs",
        "status": "added",
        "head_sha": "61cbffc7202aed9b612587e540e2098aa711d162",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/payroll_payout_finance_security.test.sql",
        "status": "added",
        "head_sha": "93d36cf9f30b44153ea76172eba9bf0e8c58753b",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-finance-clearing-sql-contract.test.mjs",
        "status": "added",
        "head_sha": "f5b123c46529f7e5ab0bca5691ef68bf63079c2b",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payment-batch-execution.test.mjs",
        "status": "added",
        "head_sha": "3a57f68b67e1c112fe5c48af0d0fec9cc97adc50",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payment-batch-reconciliation.test.mjs",
        "status": "added",
        "head_sha": "e1477997d71d77f6882ce40197041fac22f348a9",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payment-finance-clearing.test.mjs",
        "status": "added",
        "head_sha": "647cf77aced1cf9ba1ca57375a41d223bbe658f6",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payment-finance-supabase-adapter.test.mjs",
        "status": "added",
        "head_sha": "cd7109413b7bb00212917c102608993e0d6eff16",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payment-provider-workflow.test.mjs",
        "status": "added",
        "head_sha": "8af394e8f19c5f2f0b83278353ec83f4c34c843c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/payroll-payout-webhook-workflow.test.mjs",
        "status": "added",
        "head_sha": "d5ea3b5c7b177e93b8107d7350f5e4ad10fbe02a",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "3da8efcfd49beff1e146b85252b517a4504a9883",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/contracts/xendit-payout-reconciliation.test.mjs",
        "status": "added",
        "head_sha": "e5f211c680620ca07410ae1c701c0eed228f88e9",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/xendit-payout-v3.test.mjs",
        "status": "added",
        "head_sha": "a1f61bc17723d4bb0d12ec235ae938a0fc539beb",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "d9ac8e4a31eb65a085bef72db45a6881fd1d104c",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 280,
    "title": "Order Management — reseller H-2 fulfillment date validation",
    "head_sha": "ddc3280d3912af926e90e62b4fb023d682ab48ce",
    "base": "staging",
    "unique_delta_count": 2,
    "unique_deltas": [
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "8ed051822708e960536581bf6bbc9afb0eee53ae",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/reseller-authenticated-order-e2e.test.mjs",
        "status": "modified",
        "head_sha": "94734bef1b9e88612092d46042ed47e3c4fe7f17",
        "staging_sha": "fb3f8556b25bc35c71e85c766d00d789774282c9"
      }
    ]
  },
  {
    "pr": 127,
    "title": "[STAGING] Make customer payment-proof submission atomic and retry-safe",
    "head_sha": "e52ea75a218eedecc513ec52311adaee25f241ba",
    "base": "staging",
    "unique_delta_count": 13,
    "unique_deltas": [
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "7a0185bcba707bfc0b24aa2d9b1428fe962e0786",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "e1fbf7e53bb6b0abfc92592da5161c9fd5217d63",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/release/2026-11-21-atomic-payment-proof-upload.md",
        "status": "added",
        "head_sha": "a992cd683dd5f19570fca498f9c70ddb30f1e62f",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-11-21-order-expiry-payment-lifecycle.md",
        "status": "added",
        "head_sha": "e337c0037ab05073f90e02f3da3c5eb139c38dfd",
        "staging_sha": null
      },
      {
        "path": "index.html",
        "status": "modified",
        "head_sha": "a3599d6aa34d56ce3a5fef2fdfcbe7c0df1ec7ba",
        "staging_sha": "64aa680d47f0ea9f136929eaf5b47dd94a235fcf"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "7a0053112e091e2185c4c6fbd053cd6bc5409a48",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/migrations/20261121140000_order_expiry_payment_lifecycle.sql",
        "status": "added",
        "head_sha": "c1d1de05b61055a0003a889d70b5e41a298caffd",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261121150000_atomic_customer_payment_proof.sql",
        "status": "added",
        "head_sha": "348ddfe767fd454ca45174432682e6197f0c619c",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261121180000_supersede_stale_payment_attempts.sql",
        "status": "added",
        "head_sha": "eb18d4a92e3474f6a5598e94caf9a805c0ff4073",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/atomic_customer_payment_proof.test.sql",
        "status": "added",
        "head_sha": "66710a43702ee16bd3b2a0988db8beaa9cae9089",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/order_expiry_payment_lifecycle.test.sql",
        "status": "added",
        "head_sha": "d89d22cabe0dc7a012ae93c2b9927e9f32bfb251",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/payment_attempt_supersession.test.sql",
        "status": "added",
        "head_sha": "5b410a7267e48d3e5c90fb89a50a2f9d4440eb50",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/atomic-customer-payment-proof-contract.test.mjs",
        "status": "added",
        "head_sha": "b92cad4066bccdf99a3a3bbf124725f2fb540c33",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 123,
    "title": "[STAGING] Make public online checkout idempotent across retries",
    "head_sha": "9024f2ce6067fe4252f5110942017e27ac1ed7b5",
    "base": "staging",
    "unique_delta_count": 8,
    "unique_deltas": [
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "7a0185bcba707bfc0b24aa2d9b1428fe962e0786",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "c6e31df05ddc36fc521573e3992d3d504d8d9d5a",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/release/2026-11-21-online-order-idempotency.md",
        "status": "added",
        "head_sha": "6333dca8987453321d3ff92e1b2bcff18d6e16fc",
        "staging_sha": null
      },
      {
        "path": "index.html",
        "status": "modified",
        "head_sha": "39e4bf588c5dc3da4c71582c8caa492f359970dd",
        "staging_sha": "64aa680d47f0ea9f136929eaf5b47dd94a235fcf"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "846650a392d3a0f858b337750f9f2ca5c3fbfdd2",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/migrations/20261121135000_atomic_online_order_idempotency.sql",
        "status": "added",
        "head_sha": "71845d67ccae7617b99bd903468ab27264da77d3",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/online_order_idempotency.test.sql",
        "status": "added",
        "head_sha": "ccaaa6449d2327f8cc88ace7e50ddc0cbc02070b",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/online-order-idempotency-contract.test.mjs",
        "status": "added",
        "head_sha": "647997db654d29ba789168d188e9ea99fdacfc1c",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 215,
    "title": "ci(staging): add guarded seven-sale historical Cash backfill",
    "head_sha": "dbabbfbb8d126d074737e61923cc5807eadcece5",
    "base": "staging",
    "unique_delta_count": 17,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "36684b283c275f6c3a26bdd7897903a4f312c6ac",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-historical-cash-adjustment-submit.yml",
        "status": "added",
        "head_sha": "c56e972275d22c588195223e6af2bce326defc55",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-historical-cash-backfill.yml",
        "status": "added",
        "head_sha": "6515130475ef06fb9f680c8bd25eebe999903f5c",
        "staging_sha": null
      },
      {
        "path": "docs/release/2026-12-04-historical-cash-tender-backfill-workflow.md",
        "status": "added",
        "head_sha": "6c70fef87561714f750014c0f46b6d81423b9589",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "15c4ad8cef01c115eebad8c466892cbc1d4c9d9b",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "2663d1706908bc9eaf8a6058afaee3478d53bf26",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/finance-coa-admin/index.ts",
        "status": "added",
        "head_sha": "070171e2d849140fb29a9315881d2fec24925e4a",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205120000_harden_historical_cash_backfill_source_evidence.sql",
        "status": "added",
        "head_sha": "096ff7715546cf97e3442e4dfd0def1b259524a8",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205130000_revoke_postgres_default_table_sequence_client_privileges.sql",
        "status": "added",
        "head_sha": "6ad7d91128f28b526c5d786626af643101526890",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "63617c5fd893a60cdf38bec58c320ad0425eb69a",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/default_postgres_table_sequence_acl.test.sql",
        "status": "added",
        "head_sha": "725ba2598e4884cb77497b6a2ae2878199c5501f",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/finance_prior_period_adjustment_approval_posting.test.sql",
        "status": "added",
        "head_sha": "48a6cce89d945ed6dc25bfd0b0b394cfa7ba6ae8",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_historical_cash_backfill_fail_closed.test.sql",
        "status": "added",
        "head_sha": "8ca1ff6f3b2bbef31783d2b8576b0671370098dd",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/historical-cash-backfill-workflow.test.mjs",
        "status": "added",
        "head_sha": "7bdf771dc625acbca5884575f0015829424f6d4f",
        "staging_sha": null
      },
      {
        "path": "tests/staging/historical-cash-tender-backfill.mjs",
        "status": "added",
        "head_sha": "343bb9ed73e71ea0c586e89b7ab370ab5c616694",
        "staging_sha": null
      },
      {
        "path": "tests/staging/run-historical-cash-tender-backfill.mjs",
        "status": "added",
        "head_sha": "07eb905002b953a408bb6dc56c7f0a449873f5c1",
        "staging_sha": null
      },
      {
        "path": "tests/staging/submit-historical-cash-adjustment-requests.mjs",
        "status": "added",
        "head_sha": "96e12308b77266a4e3c1e3057c24f6d9548810a3",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 163,
    "title": "feat(executive): sales monitor and approval workflow contracts",
    "head_sha": "3d471ea92a715387bb1590eab3e63f11e427e654",
    "base": "feat/executive-pos-order-workflows-20261128",
    "unique_delta_count": 15,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "77034dd1243a740ea50003f2b2a69ce8934414bf",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/release/2026-11-28-executive-t01-t02.md",
        "status": "added",
        "head_sha": "e067540d47c5f5df42df6586408d755381cafdf8",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "1a11e057186183f548411a262eff7e7b804cfe84",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "08da8dccb0248ee76c5091c90a6b00a23617daec",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/executive-approval-center.mjs",
        "status": "modified",
        "head_sha": "a9c2cc25e4fdf04dd31960c66849037b9f64c6fb",
        "staging_sha": "5fd84d176211506154678e26fc2958d2364e08c2"
      },
      {
        "path": "src/executive-persistence-repository.mjs",
        "status": "added",
        "head_sha": "ab98f3d0f475d972220da0ceec1e82c03c434f8b",
        "staging_sha": null
      },
      {
        "path": "src/executive-sales-monitor.mjs",
        "status": "modified",
        "head_sha": "d61b343fe3e2e6eab6a0c77b0a03a12b319b9c75",
        "staging_sha": "fd2d23d0910fbef6e504f4039bb3f4be95c1fc80"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "0b1f6413127329269714e9ad8ccd7fdbbfc2225b",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/migrations/20261128110000_executive_command_center_persistence.sql",
        "status": "added",
        "head_sha": "8af85d8d6351afd1d62c6261502aa45511b5de47",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/bi-evidence-ingestion-contract.test.mjs",
        "status": "modified",
        "head_sha": "33a0dccbcbed3b3877c420c6a00c2bb36b866979",
        "staging_sha": "21b0b9bebafe8cfebff8d1cb7cd903f91df8871f"
      },
      {
        "path": "tests/contracts/executive-persistence-sql-contract.test.mjs",
        "status": "added",
        "head_sha": "78fd07c41d30a31d2c35a89f263dc6d8f4cdea70",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-persistence.contract.test.mjs",
        "status": "added",
        "head_sha": "ae2725071cf69d7948a6c8483b730eecf1b8d308",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/executive-sales-approval.contract.test.mjs",
        "status": "added",
        "head_sha": "02a3a16682b0f68a8e13f01259b6d86afebe8362",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "88ca63467f828551de06c0e9f7cfb40cd44293a7",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "a900d81c5368e4017300079dab74e5ec4b4b2234",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 181,
    "title": "feat(pos): centralize bank transfer and QRIS manual payments at HQ",
    "head_sha": "29807a503aa8606e81342de96a16b6a0ff2097a8",
    "base": "staging",
    "unique_delta_count": 47,
    "unique_deltas": [
      {
        "path": ".github/workflows/feature-acceptance-midtrans.yml",
        "status": "modified",
        "head_sha": "a2928bf5c73df52f2a243d52fd41f54a0ed48750",
        "staging_sha": "c62f4f265aa549346b392469e33aea6ebfcdc1e3"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "2932636670856e151c0028236179b6c17ac96ce8",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/POS_HQ_MANUAL_PAYMENT_ACCEPTANCE.md",
        "status": "added",
        "head_sha": "fb2201a975fd6fee7db8e89ca8398a80c9fd76d0",
        "staging_sha": null
      },
      {
        "path": "docs/audits/FOUR_SOURCE_ONLY_MIGRATIONS_DEPENDENCY_AUDIT_20261130.md",
        "status": "added",
        "head_sha": "3723922ec1bbcd3ffc75dbea26a97eb608e87074",
        "staging_sha": null
      },
      {
        "path": "docs/audits/MIDTRANS_EVIDENCE_REQUEST_20261130.md",
        "status": "added",
        "head_sha": "b6d58bb24e3d363ee707c81b774a75660da967c7",
        "staging_sha": null
      },
      {
        "path": "docs/audits/MIDTRANS_LEGACY_DISPOSITION_20261130.md",
        "status": "added",
        "head_sha": "353bc8d8866bbd12723a1e54b3535ab896ecb795",
        "staging_sha": null
      },
      {
        "path": "docs/audits/STAGING_MIGRATION_EXECUTION_RUNBOOK_20261130.md",
        "status": "added",
        "head_sha": "c80f970059efd33486db4ef9abd081b51f2148c1",
        "staging_sha": null
      },
      {
        "path": "docs/audits/STAGING_MIGRATION_RECONCILIATION_20261130.md",
        "status": "added",
        "head_sha": "f5ad9b8c17a2740ead4968105f95f6c15a76ba7c",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129104739_20261128102000_executive_approval_center.sql",
        "status": "added",
        "head_sha": "2718f27ac73cb9adcb9afc222f8a7c03425a7674",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129104911_20261128103500_order_state_transition_atomic.sql",
        "status": "added",
        "head_sha": "522d5b0e68c0e8e556ef5ec64832f6877ca4f37d",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129104916_20261129050000_menu_recipe_workflows.sql",
        "status": "added",
        "head_sha": "abffa343058a48c07e722dbb12f172540aed28a4",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129171431_pos_cash_tender_receipt_finance_finalization.sql",
        "status": "added",
        "head_sha": "cb6095b6c4ec73261b272ff7155b762df3b095d0",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129171529_kds_ticket_item_tenant_scope.sql",
        "status": "added",
        "head_sha": "85b7f270d231cc86a58a7543e9ac112f57d1f515",
        "staging_sha": null
      },
      {
        "path": "docs/audits/migration-source-archive/20261129172109_admin_profile_audited_security_definer_owner_guard.sql",
        "status": "added",
        "head_sha": "e07cf0467b6ac5bdc44ea98005355e3e84284be7",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "56d57ddad3725fb37cef1b3a3aed751f4cabc7c0",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "src/pos-payment-policy.mjs",
        "status": "modified",
        "head_sha": "6126bb426e6a4923738742c33eb8005825896d0d",
        "staging_sha": "e5421ebae87dc74f6e91d735081f6d7747e76c91"
      },
      {
        "path": "src/supabase-pos-workflow-adapter.mjs",
        "status": "modified",
        "head_sha": "10b0136f124c0be71b4d4136f5435d723c204675",
        "staging_sha": "0775b26029681ee27d9e1630f23ec4948258b0e0"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "064d55203c464dc0bbcdcde21d1b219533e5dcb9",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions.ts",
        "status": "modified",
        "head_sha": "f7e001a657be3a44900703a4c6a7dcdf0354d9ed",
        "staging_sha": "077bde431e3b1e4663108e21d704d933cb1ebd02"
      },
      {
        "path": "supabase/functions/pos-midtrans-payment/index.ts",
        "status": "modified",
        "head_sha": "043c5c5f2ae2448cc3fb6b79c03014ef8de4d36e",
        "staging_sha": "4af3b97ca7686743cb0172d580c3f35d2707abb3"
      },
      {
        "path": "supabase/functions/pos-midtrans-payment/index_test.ts",
        "status": "added",
        "head_sha": "5428323869b1e4934c28ed11cc367db9e0a92a14",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/pos-midtrans-payment/retired.ts",
        "status": "added",
        "head_sha": "0eb5aa0fd0401f7da39fa2d05b3fe4b22755131e",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128102000_executive_approval_center.sql",
        "status": "added",
        "head_sha": "2718f27ac73cb9adcb9afc222f8a7c03425a7674",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261128103500_order_state_transition_atomic.sql",
        "status": "added",
        "head_sha": "522d5b0e68c0e8e556ef5ec64832f6877ca4f37d",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129050000_menu_recipe_workflows.sql",
        "status": "added",
        "head_sha": "abffa343058a48c07e722dbb12f172540aed28a4",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261129133000_pos_single_cash_tender_allocation.sql",
        "status": "modified",
        "head_sha": "c69760fe13350d739f4b7e3d95a5f7258355b0fb",
        "staging_sha": "6a25092327c2d5889ddaa228b3b99c46728a9612"
      },
      {
        "path": "supabase/migrations/20261129153600_pos_manual_approval_atomic_tender_finalize.sql",
        "status": "added",
        "head_sha": "622999519057e4d563faf9faa44e4cb473e57b52",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130102000_pos_cash_tender_receipt_finance_finalization.sql",
        "status": "added",
        "head_sha": "8e347014fd4103b6dc43cdabc166d2bfc7e0f6f5",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130102500_kds_ticket_item_tenant_scope.sql",
        "status": "added",
        "head_sha": "89af45d083c8ab02fabac72734c47674b4fc2d2e",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130103000_admin_profile_audited_security_definer_owner_guard.sql",
        "status": "added",
        "head_sha": "5f74c3dcf8ebf7d7c92fb1b09d6d3d08a07efb34",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130110000_tenant_invite_auth_lookup_security_definer.sql",
        "status": "added",
        "head_sha": "0b7236e8ff2843f93e14ef97d10649d62b534539",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130121000_pos_midtrans_snap_v4_redirect_allowlist.sql",
        "status": "added",
        "head_sha": "d0d0423e64be5008a9b8b194e8846f5aeadda89b",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130121101_pos_hq_manual_payment_cross_tenant.sql",
        "status": "added",
        "head_sha": "321ed6c759c8f2c83dcd4a70b527f4e8a7811dcb",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130121102_harden_owner_branch_assignment_json_boolean.sql",
        "status": "added",
        "head_sha": "5e9da8de51648ad06d663a67972586956cf03195",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261130121103_pos_cash_tender_single_atomic_finalize.sql",
        "status": "added",
        "head_sha": "49e3fc3695461c6e6245c1b5edb4dde6389159a8",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_hq_manual_payment_cross_tenant.test.sql",
        "status": "added",
        "head_sha": "1dcc90c8a00a55f276ef0f5d443e45f297d445b8",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/pos_hq_manual_payment_runtime.test.sql",
        "status": "added",
        "head_sha": "64f88ad966d8ee1e74cebd0ca7bc42d5342096c8",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/service_role_jwt_guard_contract.test.sql",
        "status": "modified",
        "head_sha": "bae5bab4138a331fc4e624ceb56a557ce58039da",
        "staging_sha": "31d3d76f801aa1888d034855d6cf2904849537a8"
      },
      {
        "path": "tests/contracts/hq-manual-payment-checkout.test.mjs",
        "status": "added",
        "head_sha": "89bc2a180d2ce51edb745439cfaefce831196aaa",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-cart.test.mjs",
        "status": "modified",
        "head_sha": "f472654cc436a04f57d2216f94dade5899ee881b",
        "staging_sha": "3cd8951c460a87e9ac1348615a697740456bf1e7"
      },
      {
        "path": "tests/contracts/pos-hq-manual-payment-migration.test.mjs",
        "status": "added",
        "head_sha": "600bdc49d1de70f4d07206ac21f2b51cd9d79d54",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-payment-policy.test.mjs",
        "status": "added",
        "head_sha": "6f8ee3735208dcc2a776e3c2d3f8b69f9f260dda",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/pos-payment-provider-fail-closed.test.mjs",
        "status": "modified",
        "head_sha": "67530a874494e9b673dcb2d96d969deb32bb3ddb",
        "staging_sha": "1b14a59e28ee60252505b33857e4eed8968a8e2c"
      },
      {
        "path": "tests/contracts/pos-shift-cash-migration.test.mjs",
        "status": "modified",
        "head_sha": "67f0ba44f074717d1e97f1eb81086e2982fd3638",
        "staging_sha": "94cc58137523fab2afef4556ddbc3b5a1ae1b4de"
      },
      {
        "path": "tests/contracts/staging-migration-reconciliation-manifest.test.mjs",
        "status": "added",
        "head_sha": "6f5da5dac9f7e7748f5beb5fd283d53c1e638b9c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "14a06a901c225def48042ef6e3424cf1ced872e0",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "b545380f1a7c8d50ea09bff357ff2c3005d40697",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 161,
    "title": "feat(pos): integrate split tender checkout and offline replay",
    "head_sha": "83d4e1afb7672e77b6d59377749e4ec9df8ae217",
    "base": "feat/executive-pos-order-workflows-20261128",
    "unique_delta_count": 6,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "c66647c9ebb1ecd9b53bc7aa50ffb6da7251acfa",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "docs/audit/FNB_OS_IMPLEMENTATION_MATRIX.json",
        "status": "modified",
        "head_sha": "2f58b72d1e3378474c71f9482163d76ffdba5076",
        "staging_sha": "371cabbb0dd9ee9a3776588d354f59ae4d8cab0e"
      },
      {
        "path": "docs/audit/PRD_FEATURE_EVIDENCE_LEDGER_20261126.json",
        "status": "modified",
        "head_sha": "db68fc727ad448262aa8a8723ef867a92dc4975f",
        "staging_sha": "1850f2232937bacc99ded2b5c4bede43f4263302"
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "c8b92b2220d6de50149006e84847c94da2c1ea6e",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "c9dc9512ce226331368905784c9ee29310e28737",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/pos-split-tender-contract.test.mjs",
        "status": "added",
        "head_sha": "0f7203b8c0285dd543ea74a68a3aa315d7bb895f",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 117,
    "title": "Rebase/OIDC session broker on staging 20261120",
    "head_sha": "46a00cb6ce09c0440db2c82a5cec75ef7bda5423",
    "base": "main",
    "unique_delta_count": 56,
    "unique_deltas": [
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "44a9592b67df1936ea9d1db750fe57c84eab6366",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/internal-table-deny-policy-contract.yml",
        "status": "modified",
        "head_sha": "71daf49cf9ffe2084c0da8a7e11181e3d25321cf",
        "staging_sha": "9801cfa844c472d9c524be6f94dbdc534d05ac11"
      },
      {
        "path": ".github/workflows/procurement-receiving-contract.yml",
        "status": "modified",
        "head_sha": "927469f9870fd40f329254d739eb10fafd583bf5",
        "staging_sha": "82b27d150bdadf8aaf21e9588ab34d8394fabc76"
      },
      {
        "path": ".github/workflows/procurement-requisition-contract.yml",
        "status": "modified",
        "head_sha": "11a3a26355145049e2723064ff4623ae663d6b73",
        "staging_sha": "039ef6cda655ed693a22875e9282c5e697280509"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "27c5fbf15d596f913fbab92552af69582e6f3dfd",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-auth-tenant-negative.yml",
        "status": "added",
        "head_sha": "9ca8ec1e4fb6da00ae935802361df1a3b37aae03",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-kds-pos-stock-positive-e2e.yml",
        "status": "modified",
        "head_sha": "46bc51c2876a96fb56588b75facbc004bcba5fee",
        "staging_sha": "6ba0bde6e15e4fed34ae5f7753d8efb2ce059681"
      },
      {
        "path": ".github/workflows/staging-kitchen-kds-contract.yml",
        "status": "modified",
        "head_sha": "c1224b59cfcf48b78e1075e05a0035b09b043779",
        "staging_sha": "8ec49caf23f1783903a168419f03342e9a42023f"
      },
      {
        "path": ".github/workflows/staging-p0-http.yml",
        "status": "added",
        "head_sha": "df1f0f0f6b3f8c505dc2635fe58c4620d4f0c327",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-procurement-positive-e2e.yml",
        "status": "modified",
        "head_sha": "c513ba2b83e50fbce1a1e4cb8f639a8e99833093",
        "staging_sha": "7c6f1929b681ba42f1551937cbcaf7b8d6e87b81"
      },
      {
        "path": ".github/workflows/staging-rest-deny-runtime.yml",
        "status": "modified",
        "head_sha": "28bb75d0074fd64416768d8522691fd645431395",
        "staging_sha": "6097977aaebdf79bf9480e11a6a3e854b968ea8b"
      },
      {
        "path": ".github/workflows/staging-tenant-isolation-acceptance.yml",
        "status": "modified",
        "head_sha": "39751d017ebd6941f32b3ec4b42e255b9b170c18",
        "staging_sha": "89c1afe064a44dedd361ef3566c40da939bf7477"
      },
      {
        "path": "docs/STAGING_RELEASE_CHECKLIST.md",
        "status": "modified",
        "head_sha": "18924ed5b448197d8f55218097882a9d7c160ce0",
        "staging_sha": "77aaefd396322d7006060c7cb6a2ee46f6822928"
      },
      {
        "path": "docs/audit/FNB_OS_E2E_TEST_REPORT.md",
        "status": "modified",
        "head_sha": "15bda7ea8f0bebe9cdc97548653d6dcfa147612b",
        "staging_sha": "5a4bec9d9d9bc27cb2f5f418ca6286ec6269e5ba"
      },
      {
        "path": "docs/audit/FNB_OS_IMPLEMENTATION_AUDIT.md",
        "status": "modified",
        "head_sha": "080b1cb6a2641cfaecec6d820bf65479b7a6f9bd",
        "staging_sha": "bd24a6b3a303fa92c31554ffa5fa6247582161c8"
      },
      {
        "path": "docs/audit/FNB_OS_IMPLEMENTATION_MATRIX.json",
        "status": "modified",
        "head_sha": "0500b74b593b1b220d46d83afa7b9dc5f19b978c",
        "staging_sha": "371cabbb0dd9ee9a3776588d354f59ae4d8cab0e"
      },
      {
        "path": "docs/audit/FNB_OS_MIGRATION_RECONCILIATION.md",
        "status": "modified",
        "head_sha": "2aed8f33ed7dce7f64383724e54d0369a97cf094",
        "staging_sha": "783ba3b081283b639e6871b674118a9a3908bb21"
      },
      {
        "path": "docs/audit/FNB_OS_SECURITY_AUDIT.md",
        "status": "modified",
        "head_sha": "cd580198dd383f9f5a993e9396ad45e967311328",
        "staging_sha": "9a334baf442947b89a612960c926d8340180b7ec"
      },
      {
        "path": "docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md",
        "status": "added",
        "head_sha": "bb4d2f6324dcc5d484e6b04524de5cdeb37026f7",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "2c48110a03a8ac8943830f25b9f112a28c13d20e",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "scripts/quality-checks.mjs",
        "status": "modified",
        "head_sha": "ed844c553ad379000fa4c950e636ce1832fdc61d",
        "staging_sha": "c33877241f4e479a8beb78f1fd85f65f6849e004"
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "1aaf581fe4e2e55d3c791d9d8618dbb8214d9991",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "supabase/config.toml",
        "status": "added",
        "head_sha": "3c8b41adbc1d44294da50c2ad5b45e0c2c3e118b",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "02e466e869a6b2f66462ed8ad6776d1520d31643",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions.ts",
        "status": "modified",
        "head_sha": "6e657c98be1cb2fb166f73f61beb9f5923195416",
        "staging_sha": "077bde431e3b1e4663108e21d704d933cb1ebd02"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions_test.ts",
        "status": "modified",
        "head_sha": "93af1522dca0b52cdb7d5a4aac9752dd7fa04eec",
        "staging_sha": "378e39bf4f4863aaf3a92e0ed0e1fd4880fa1fc1"
      },
      {
        "path": "supabase/functions/staging-tenant-session/index.ts",
        "status": "added",
        "head_sha": "48e33aaa764e847bd87ac0d56d36a1d41979cb8a",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261120100000_atomic_owner_and_tenant_bootstrap.sql",
        "status": "added",
        "head_sha": "65bde11dcfad9af4fc0fe9d60fda114c3ca78cff",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261120110000_command_center_summary.sql",
        "status": "added",
        "head_sha": "920955e894434941d9d80b01870dfcdba8c42bc3",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261120120000_atomic_branch_checklist_audit.sql",
        "status": "added",
        "head_sha": "c96043d101f3ac7876b8de44c91bec7761522df4",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261120140000_staging_machine_session_issuance_audit.sql",
        "status": "added",
        "head_sha": "dab97952c1b1818c64c00b62fb0535b1894b27b8",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/branch_checklist_atomic_audit.test.sql",
        "status": "modified",
        "head_sha": "3531d5c1eb0332083412ffc82bd55fe365f95a8b",
        "staging_sha": "353322d873ff282f897468855398c0472ee292fd"
      },
      {
        "path": "supabase/tests/default_function_execute_acl.test.sql",
        "status": "modified",
        "head_sha": "f64432537781677d060d3fefba082fe7ca25dc10",
        "staging_sha": "bf5ceeae4ec2bd7211d4066e6dea41eebde5063a"
      },
      {
        "path": "supabase/tests/tenant_bootstrap_atomic.test.sql",
        "status": "modified",
        "head_sha": "95a7ab3a132d39ff467b4efc881574377944bd29",
        "staging_sha": "26ac0d43595853cd81d3c913d3cf0020e93b25ed"
      },
      {
        "path": "tests/contracts/command-center-contract.test.mjs",
        "status": "modified",
        "head_sha": "25042442cd7d71a5993574976ab31d8fc22449dd",
        "staging_sha": "da41243e7d5820c0b08d0852e2c50e023680db25"
      },
      {
        "path": "tests/contracts/kitchen-kds-offline-contract.test.mjs",
        "status": "modified",
        "head_sha": "aeaf08dd0d913114b4ec5ae5469aea1345c784c2",
        "staging_sha": "93c2eb7a0446b516491aa7ddf4feba44faad51c6"
      },
      {
        "path": "tests/contracts/migration-source-recovery-contract.test.mjs",
        "status": "modified",
        "head_sha": "54f2557b92c2061d4d873f3fc2a325ebb90a3e61",
        "staging_sha": "99caaab6e2ace4ea067f74683d905ca70aa5e893"
      },
      {
        "path": "tests/contracts/procurement-receiving-contract.mjs",
        "status": "modified",
        "head_sha": "7910369fcd370a38fdd747db9a496bbd96e45c79",
        "staging_sha": "2d651d2f4250d2de0cd2c4968908394c06b1c2c7"
      },
      {
        "path": "tests/contracts/staging-oidc-tenant-session-broker.test.mjs",
        "status": "added",
        "head_sha": "0981e22df19aca6ec61d6510453a7507b1e99227",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/staging-secret-workflow-contract.test.mjs",
        "status": "modified",
        "head_sha": "4b1be05e83e11abd2722fd93a71429674aa68de7",
        "staging_sha": "8303d61314b6aa306fcad01de9c9c4325fa5197a"
      },
      {
        "path": "tests/contracts/tenant-bootstrap-atomic-contract.test.mjs",
        "status": "modified",
        "head_sha": "a4e1163c04e3a6af70a98577fa2942dbf897e120",
        "staging_sha": "9a2826cb30267aa2100c05b8c6e8410923c94cbd"
      },
      {
        "path": "tests/contracts/tenant-fixture-discovery.test.mjs",
        "status": "added",
        "head_sha": "82436583f9875ec1d72e96fcbe7ef76fad9822b1",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-refund-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "3f10663ebac189da5d9cfdf7cef7dcadda713de8",
        "staging_sha": "2ae107e71299daef366de0b8a68f2b59956e7384"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "673a24d2f3cd515f75739f0daf101a235acc473b",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/contracts/tenant-service-role-scope-contract.test.mjs",
        "status": "modified",
        "head_sha": "f4ac258d7dac923fafcbbcdd6824a614addeef62",
        "staging_sha": "d0364bddebfaca8bc9318b2487b1cc47ebbabcd0"
      },
      {
        "path": "tests/contracts/tenant-worker-profile-role-contract.test.mjs",
        "status": "modified",
        "head_sha": "5928f28a02ddfd7814ddbb792d1d3389490ea7a3",
        "staging_sha": "917e11e7a6ea3d6f62f693b73870e0d6530fb48e"
      },
      {
        "path": "tests/runtime/dlice-tenant-jwt-isolation.mjs",
        "status": "modified",
        "head_sha": "e004e2c6d70c428f2a97a72da1dabc73c68b5d60",
        "staging_sha": "2f4a0cf51546ef8deab2e23861689d768346780d"
      },
      {
        "path": "tests/runtime/tenant-fixture-discovery.mjs",
        "status": "added",
        "head_sha": "4b87098010d923593de55835286213ba2a8ac5b4",
        "staging_sha": null
      },
      {
        "path": "tests/staging/bootstrap-qa-accounts.mjs",
        "status": "added",
        "head_sha": "03aad95965ea980d1c4451079d4067809e30e848",
        "staging_sha": null
      },
      {
        "path": "tests/staging/identity-provisioning.md",
        "status": "modified",
        "head_sha": "b88e2629ef3066aa5a9d061ee10a93183cb3ffc8",
        "staging_sha": "1a38d52d4cb7f2bcc0ebc7452a244a8d321c9b4b"
      },
      {
        "path": "tests/staging/kds-pos-stock-positive.mjs",
        "status": "modified",
        "head_sha": "ad7b05d33a475e1dfa1fe59aaa0430ee74c723ba",
        "staging_sha": "0a383a09614475391bb32bed6d4e6d41dc9509d7"
      },
      {
        "path": "tests/staging/procurement-receiving-positive.mjs",
        "status": "modified",
        "head_sha": "e9c6fc47c74fcc5e178eb6455204082d8859fc20",
        "staging_sha": "f933c4fa72f7d2314e6d09f6e85ddb858fd1739d"
      },
      {
        "path": "tests/staging/procurement-requisition-contract.mjs",
        "status": "modified",
        "head_sha": "fbe2590543f39df88340716e8c73ccce86d17954",
        "staging_sha": "ac4fcbce31ffe06cf88bd1bedee6e015169b12d4"
      },
      {
        "path": "tests/staging/rest-deny-policy-runtime.mjs",
        "status": "modified",
        "head_sha": "5dae5322f2a3a8eb237309e6938db47b5b2e5e52",
        "staging_sha": "081c74deff91c3b53809f26026a957659a7f79d1"
      },
      {
        "path": "tests/staging/run-p0-with-login.mjs",
        "status": "added",
        "head_sha": "0ac87f9baf046d0ace95d6426e8bf4ba45a5c4dc",
        "staging_sha": null
      },
      {
        "path": "tests/staging/tenant-isolation-existing-identity.mjs",
        "status": "added",
        "head_sha": "70c72f4f1a54b8f33b863c0760faf1ec3886f37f",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 225,
    "title": "Complete integrated supplier procure-to-pay and PO approval",
    "head_sha": "6909a4284549701bccd3f01aa3da64914443f5df",
    "base": "staging",
    "unique_delta_count": 25,
    "unique_deltas": [
      {
        "path": ".github/workflows/disposable-migration-replay.yml",
        "status": "modified",
        "head_sha": "9fa177523f72364847c496dfcbeaca99f9a050a5",
        "staging_sha": "399f3aad770fc86e734d5ec79ed4fff746035345"
      },
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "58849723b1efa30f77d2dcd041148a81db75e8fd",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-procurement-positive-e2e.yml",
        "status": "modified",
        "head_sha": "f998ff6901b76ccdc091296d843a872ed3e22c4e",
        "staging_sha": "7c6f1929b681ba42f1551937cbcaf7b8d6e87b81"
      },
      {
        "path": "docs/FNB_OS_PRD_FEATURE_REGISTER_2026-10-23.md",
        "status": "modified",
        "head_sha": "2d708d608053e32aac5a1bde0ff580c036410c86",
        "staging_sha": "0ec85e0cb90a088f587da5d72de38f3e1068e3b0"
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "ab30f0c8fc3c7a56a706b6e93463d2c68f191811",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "d9659924748521c4232ae2961af943c03aaf0e7f",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions.ts",
        "status": "modified",
        "head_sha": "444ae6d6055984dfeeb1c134277c6007598a7c55",
        "staging_sha": "077bde431e3b1e4663108e21d704d933cb1ebd02"
      },
      {
        "path": "supabase/functions/dlice-orders/tenant-permissions_test.ts",
        "status": "modified",
        "head_sha": "a1ec0d2586a90dc2e42c58076b00c34c04cf4ce8",
        "staging_sha": "378e39bf4f4863aaf3a92e0ed0e1fd4880fa1fc1"
      },
      {
        "path": "supabase/migrations/20261205151704_procurement_po_approval.sql",
        "status": "added",
        "head_sha": "30ef086d776352f76eaf9776001f91d90e2e0b6b",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205165400_procurement_supplier_invoice_intake.sql",
        "status": "added",
        "head_sha": "27b44a8a6832882fc05092a818f7c67147d7a034",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205173000_procurement_supplier_three_way_ap.sql",
        "status": "added",
        "head_sha": "987b2403180b20316d98105775b2952d9cf1c63b",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261205174500_procurement_supplier_payment_settlement.sql",
        "status": "added",
        "head_sha": "10990bdb8f1b5d07f0604bb05fe9cfdd2354b97d",
        "staging_sha": null
      },
      {
        "path": "supabase/tests/procurement_purchase_order_approval.test.sql",
        "status": "modified",
        "head_sha": "ce0a912e64aa74ebdcb2d16bc41117bd3c7143e5",
        "staging_sha": "829b57d0ee29f1d8a7e9d6317c04e989bd5bdda2"
      },
      {
        "path": "supabase/tests/procurement_supplier_invoice_intake.test.sql",
        "status": "modified",
        "head_sha": "d543de06852c6189424b1a61c8338ce863bfc15b",
        "staging_sha": "f6326bc8cde4daefaf523e166c5212831dc8fc1e"
      },
      {
        "path": "supabase/tests/procurement_supplier_payment_settlement.test.sql",
        "status": "modified",
        "head_sha": "823ebfa17026ced235fd390a1dd720bb8a3626f5",
        "staging_sha": "3acb14eaf6aa47f94841e75df99f78852e2e9580"
      },
      {
        "path": "supabase/tests/procurement_supplier_three_way_ap.test.sql",
        "status": "modified",
        "head_sha": "573521b7b7cad61cdf0258eba46b48b8d8122d5b",
        "staging_sha": "c38ef8a4ffc4f693d2d2ba3f4bc0b9163eff56eb"
      },
      {
        "path": "tests/contracts/procurement-supplier-invoice-intake-contract.test.mjs",
        "status": "modified",
        "head_sha": "c14f1f8659eddde192124ac42bba291a06ff2518",
        "staging_sha": "ebf8f706087256a93bb7e64eca9714300c8d81d0"
      },
      {
        "path": "tests/contracts/procurement-tenant-isolation-contract.test.mjs",
        "status": "modified",
        "head_sha": "1578ff2d95882b809d0eff0fdd060ef9557a9efd",
        "staging_sha": "ccd8ad63e174a9636750ecf35c97baa96c6fb6f5"
      },
      {
        "path": "tests/contracts/staging-passwordless-e2e-contract.test.mjs",
        "status": "modified",
        "head_sha": "997b1112a03573005c7de44f39be694dc821dc88",
        "staging_sha": "115f9340094bd766668e6341ee9da5fb6fac7c57"
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "f11427eb0ffb56bb4ec532061379fd475f4f402f",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "3e487c8db9226d0865229cb180b83b1ba843263c",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      },
      {
        "path": "tests/runtime/dlice-orders-procurement-tenant-isolation.mjs",
        "status": "modified",
        "head_sha": "2cb627d2223f7aa361670e2c18ebe11971eaefff",
        "staging_sha": "ddebfdcbbaf4110d582421a74140d9a6dcb46202"
      },
      {
        "path": "tests/runtime/procurement-supplier-invoice-intake-local.mjs",
        "status": "modified",
        "head_sha": "4b786d189e1f3eb3de6a0178e24aec8b85c11db7",
        "staging_sha": "e1e6d266b6e2214ac851b125db83738dfe6f2576"
      },
      {
        "path": "tests/staging/procurement-receiving-positive.mjs",
        "status": "modified",
        "head_sha": "ee8fe97d2838c9d149e07443344d79b1a3548f47",
        "staging_sha": "f933c4fa72f7d2314e6d09f6e85ddb858fd1739d"
      },
      {
        "path": "tests/staging/procurement-requisition-contract.mjs",
        "status": "modified",
        "head_sha": "3151df96d6203b103f8de13cba11674e64480a43",
        "staging_sha": "ac4fcbce31ffe06cf88bd1bedee6e015169b12d4"
      }
    ]
  },
  {
    "pr": 222,
    "title": "test(security): add pgTAP coverage for audited Tenant B profile activation",
    "head_sha": "e4f7eaa7e76d56c2caea79f84195b401283e4913",
    "base": "staging",
    "unique_delta_count": 1,
    "unique_deltas": [
      {
        "path": "supabase/tests/tenant_b_profile_activation.test.sql",
        "status": "added",
        "head_sha": "596c9c0593cf18750983c5f5b41105e9bbff1078",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 223,
    "title": "fix(payments): track read-only Midtrans status audit source",
    "head_sha": "d003089b64a4163558ccd0e475c2e0dc2f63545d",
    "base": "staging",
    "unique_delta_count": 3,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "42c2bd9e3027331ad77c052674def8a02c779b73",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": "supabase/functions/midtrans-status-audit/index.ts",
        "status": "added",
        "head_sha": "d363599e1352175b5a8c6633176fb4b6a10784f0",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/midtrans-status-audit-contract.test.mjs",
        "status": "added",
        "head_sha": "7de35fe55dc50f94801edb41a10edc024d57d00d",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 177,
    "title": "docs(audit): enforce six-gate evidence acceptance across PRD features",
    "head_sha": "c2dd036883963b8320e6745eeaab422ee27af246",
    "base": "main",
    "unique_delta_count": 1,
    "unique_deltas": [
      {
        "path": "docs/audit/FEATURE_ACCEPTANCE_EVIDENCE_MATRIX_20261129.json",
        "status": "modified",
        "head_sha": "b4a6cf78ffd578725576b1a038a768b4e55eed0f",
        "staging_sha": "81111b6ae896356811f27c3ec0e4f05ccbc3622c"
      }
    ]
  },
  {
    "pr": 167,
    "title": "Add manually gated staging Executive approval E6 acceptance",
    "head_sha": "d4fb2381644b53cabc59b86f9a5dee0d3e42f1e1",
    "base": "main",
    "unique_delta_count": 4,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-apply-pr164-migrations.yml",
        "status": "added",
        "head_sha": "b55bf8fc0dd421500dfe84787f7f69e5ad51ead7",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-executive-approval-e6.yml",
        "status": "added",
        "head_sha": "0f35156824250e0430cfcab5109745fba40b9066",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/staging-passwordless-auth.mjs",
        "status": "modified",
        "head_sha": "49220b461913d17ae2cdc1bdea68ff0f727aba92",
        "staging_sha": "e5423c1ef9ec047896eff25ba7d7574dc735f63e"
      },
      {
        "path": "tests/staging/executive-approval-positive.mjs",
        "status": "added",
        "head_sha": "3c54c5102fcb57a0a2e1100027c5cf5a36e0a64f",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 150,
    "title": "feat(quality): start food safety, recall and supplier CAPA workflows",
    "head_sha": "1814db492b21fc9c8eee06d258fedbc4d9a0f8d4",
    "base": "feat/eight-domain-transactional-workflows-20261125",
    "unique_delta_count": 17,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-disposable-db.yml",
        "status": "added",
        "head_sha": "5ea1663a7f9382e9abcdcdf8f32e582eaf676933",
        "staging_sha": null
      },
      {
        "path": "docs/audit/PRD_GAP_REMEDIATION_PROGRESS_20261126.md",
        "status": "added",
        "head_sha": "f2bbfe8151dd88e73186063036f586f5aa9b8c71",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/QUALITY_COMPLIANCE_WORKFLOWS.md",
        "status": "added",
        "head_sha": "7fbe3695b48afb554601f8b7c57cdeb971987756",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/QUALITY_COMPLIANCE_ADAPTERS_EXTENSION_DRAFT.sql",
        "status": "added",
        "head_sha": "e1d703b0f5020ead5f919b30c7081d6347650d9c",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/QUALITY_COMPLIANCE_PGTAP_DRAFT.sql",
        "status": "added",
        "head_sha": "19a688f4a6e582d7fe406e403bee746461bf2977",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/QUALITY_COMPLIANCE_SCHEMA_DRAFT.sql",
        "status": "added",
        "head_sha": "7ac225b1db5036dd6a443de8fba7927c7bcbc886",
        "staging_sha": null
      },
      {
        "path": "docs/implementation/sql/QUALITY_SOURCE_TRACEABILITY_EXTENSION_DRAFT.sql",
        "status": "added",
        "head_sha": "acff88010f69355515bce822ba0ecaad0c9aed25",
        "staging_sha": null
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "7b8265fcf9bfdadb6435c839a7b55bc86f195684",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "src/fnb-transactional-workflows.mjs",
        "status": "modified",
        "head_sha": "1af0451928a8e8e97d4a2572869608dd79c207a2",
        "staging_sha": "89fe9f25c3d373b7addd25a6cce53253c994217b"
      },
      {
        "path": "src/quality-compliance-workflows.mjs",
        "status": "added",
        "head_sha": "f62587e9a5a4d6ed0947ca6b4b3624d6ad9036a8",
        "staging_sha": null
      },
      {
        "path": "src/supabase-quality-compliance-adapter.mjs",
        "status": "added",
        "head_sha": "3dd24a46cdbd2024926b0edab2b5d2e27d64aa79",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "f4405204a75b417324acf867dcb533caf3a7a3d2",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/quality-compliance-sql-contract.test.mjs",
        "status": "added",
        "head_sha": "25d2eaacf5d65f8c40bf46d5c505d19a088d963c",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/quality-compliance-workflows.test.mjs",
        "status": "added",
        "head_sha": "7614f04709d744a4c24bae5d5fb5dff965c77ea2",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/supabase-quality-compliance-adapter.test.mjs",
        "status": "added",
        "head_sha": "5a46540720f878043c4ef44161e97c839d78d702",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "6c00956676bdeaf6a5066295891f79316e69ef1a",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-orders-auth-action-probes.mjs",
        "status": "modified",
        "head_sha": "9fb715a00604f8870371169c5b269c375142ce35",
        "staging_sha": "1956e0630f551894d951cb45be58ef32bbe3ef94"
      }
    ]
  },
  {
    "pr": 111,
    "title": "security(ci): replace staging tenant test passwords with GitHub OIDC sessions",
    "head_sha": "016715bfa00d6c400d8320cbd0d2001ff3335ee8",
    "base": "staging",
    "unique_delta_count": 11,
    "unique_deltas": [
      {
        "path": ".github/workflows/quality-checks.yml",
        "status": "modified",
        "head_sha": "7c16d0a918a202d427aaede8d4de57f5ff683b34",
        "staging_sha": "f433d6eb05c9c123a6799f4add7b3f52fa77c037"
      },
      {
        "path": ".github/workflows/staging-tenant-isolation-acceptance.yml",
        "status": "modified",
        "head_sha": "39751d017ebd6941f32b3ec4b42e255b9b170c18",
        "staging_sha": "89c1afe064a44dedd361ef3566c40da939bf7477"
      },
      {
        "path": "docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md",
        "status": "added",
        "head_sha": "9d620cec8dc16ae8e7c012775674691a69fd7aa8",
        "staging_sha": null
      },
      {
        "path": "supabase/config.toml",
        "status": "added",
        "head_sha": "3c8b41adbc1d44294da50c2ad5b45e0c2c3e118b",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/staging-tenant-session/claims.ts",
        "status": "added",
        "head_sha": "1b3b72b393b14f2837de93926a46e1e73fecffa0",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/staging-tenant-session/claims_test.ts",
        "status": "added",
        "head_sha": "a9384694a994d3a5c09d7388ee2a9256640f65e7",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/staging-tenant-session/index.ts",
        "status": "added",
        "head_sha": "c739d8753f8137531f0fe1b94715d049b3cea1fa",
        "staging_sha": null
      },
      {
        "path": "supabase/migrations/20261120140000_staging_machine_session_issuance_audit.sql",
        "status": "added",
        "head_sha": "dab97952c1b1818c64c00b62fb0535b1894b27b8",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/staging-oidc-tenant-session-broker.test.mjs",
        "status": "added",
        "head_sha": "a4715380540ef9f787fec614e97c6a176a62e151",
        "staging_sha": null
      },
      {
        "path": "tests/contracts/tenant-runtime-probe-contract.test.mjs",
        "status": "modified",
        "head_sha": "691e16d6b01e73365b2bce9cb5082b3d3e12c886",
        "staging_sha": "673677f6dc3e1c4e776282af8add2597b739ad9e"
      },
      {
        "path": "tests/runtime/dlice-tenant-jwt-isolation.mjs",
        "status": "modified",
        "head_sha": "e004e2c6d70c428f2a97a72da1dabc73c68b5d60",
        "staging_sha": "2f4a0cf51546ef8deab2e23861689d768346780d"
      }
    ]
  },
  {
    "pr": 71,
    "title": "ci(security): externalize and validate staging tenant fixtures",
    "head_sha": "d8bc78dcb4ff1c86ca3207cf608d57785a00b765",
    "base": "staging",
    "unique_delta_count": 8,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-runtime-tenant-isolation.yml",
        "status": "added",
        "head_sha": "d1c01fa3e4422b733c13bf02ffad734293af3652",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/tenant-isolation-static.yml",
        "status": "added",
        "head_sha": "e58732b34a4bf37b9104e3e4d2af547e3f71d2db",
        "staging_sha": null
      },
      {
        "path": "docs/runbooks/staging-tenant-b-owner-bootstrap.md",
        "status": "added",
        "head_sha": "0c354f7ca2bc8dc86dffe4a46e976520b4a0525b",
        "staging_sha": null
      },
      {
        "path": "scripts/staging-release-contract-tests.mjs",
        "status": "modified",
        "head_sha": "53bd13db7ae878b228321381ef4d4de98b84cfa8",
        "staging_sha": "de463e267204e99c9743d4a961ebb18d7ff199bc"
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "358adcdcf8612bbdc64fa37f5feaa43b86335eb9",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "supabase/migrations/20261108090000_atomic_tenant_audit_operations.sql",
        "status": "added",
        "head_sha": "d33f0bda2fa0ebd1ec58a8884e307d6ecfaf298d",
        "staging_sha": null
      },
      {
        "path": "tests/runtime/dlice-tenant-jwt-isolation.mjs",
        "status": "modified",
        "head_sha": "c68b2b20de4b20d9e653d13ad140f92d41841321",
        "staging_sha": "2f4a0cf51546ef8deab2e23861689d768346780d"
      },
      {
        "path": "tests/security/tenant-b-owner-bootstrap-static.mjs",
        "status": "added",
        "head_sha": "65428ecea9fb9d6ec59cb66af947d593420156f4",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 107,
    "title": "feat(frontend): use environment-validated Supabase runtime config",
    "head_sha": "db6c5fe2ab7d4539b9e119b172e2f309aec4303e",
    "base": "staging",
    "unique_delta_count": 6,
    "unique_deltas": [
      {
        "path": ".github/workflows/staging-runtime-config-smoke.yml",
        "status": "added",
        "head_sha": "3704fe26720b992881a5b5021ce4743580587fdb",
        "staging_sha": null
      },
      {
        "path": ".github/workflows/staging-runtime-cors-probes.yml",
        "status": "modified",
        "head_sha": "0cfb1e49f6485d18a963f806c93d588c16c11e76",
        "staging_sha": "c66be27affa67475ca9ff7339b7a3b07f7a326d9"
      },
      {
        "path": "api/runtime-config.js",
        "status": "added",
        "head_sha": "3c47cbf15531ccb0c33cf14806661b922423aec1",
        "staging_sha": null
      },
      {
        "path": "erp.html",
        "status": "modified",
        "head_sha": "ade5823c98a6aa9e5e9799b032a912e300a80667",
        "staging_sha": "4c0fa79eb10840dea7692e6e5a40ae1536971ceb"
      },
      {
        "path": "index.html",
        "status": "modified",
        "head_sha": "26259bbb3f8736ecd8af8ab9ab61d933e19d0c27",
        "staging_sha": "64aa680d47f0ea9f136929eaf5b47dd94a235fcf"
      },
      {
        "path": "tests/staging/runtime-config-smoke.mjs",
        "status": "added",
        "head_sha": "99bf3c61129b8d8ab1ab59895a23a03eb1535355",
        "staging_sha": null
      }
    ]
  },
  {
    "pr": 104,
    "title": "security(cors): track production Edge Function source and fail-closed contract",
    "head_sha": "a510f349b29c257942cb0c5ce418c14c64ebbb88",
    "base": "main",
    "unique_delta_count": 4,
    "unique_deltas": [
      {
        "path": ".github/workflows/verify-superpowers.yml",
        "status": "added",
        "head_sha": "87375e4825e263e828a6703213897b5c1218fbab",
        "staging_sha": null
      },
      {
        "path": "docs/security/PRODUCTION_CORS_RELEASE_GATE.md",
        "status": "added",
        "head_sha": "11ff0f157c729319315cf4e60d255eef1252a19c",
        "staging_sha": null
      },
      {
        "path": "supabase/functions/dlice-orders/index.ts",
        "status": "modified",
        "head_sha": "fbfa91717edf96601e78fd9d8cf59010ffe41dfa",
        "staging_sha": "78b310ad1ed05362a0be1400789783662d4c822e"
      },
      {
        "path": "tests/contracts/production-cors-contract.test.mjs",
        "status": "added",
        "head_sha": "c6110b0d507988329aac61adebb99f99178cc7b4",
        "staging_sha": null
      }
    ]
  }
]
```



## Live reconciliation refresh — 16 Dec 2026

### GitHub inventory
- Open PR count read directly from GitHub: 34.
- Staging branch HEAD: 41dc101d5217ba6f4c758f031bbd214ac9cc390c.
- The original 51-PR changed-file manifest is retained; 34 open PRs are not equivalent to 34 canonical domain owners.
- #314/#317/#318/#319/#320 are merged; #321 is new and not yet independently reviewed or accepted. #246 is a Staging→main promotion envelope, not a domain PR.

### Live Staging database snapshot — read-only
Project higoadrzxnhzbbwhdbmh, ACTIVE_HEALTHY.
- Applied migrations: 157.
- Repository Staging migration source files: 157.
- Version/source parity: 157/157; source-only 0; applied-without-source 0; duplicate version prefixes 0.
- 252 public tables; all 252 RLS-enabled. RLS-enabled does not prove every table has a policy or that its policy is correct.
- Branches 156; tenants 3; tenant memberships 74; branch assignments 40; job positions 17.

### Measured business records and reconciliation
| Table / measure | Rows | Amount (IDR) |
|---|---:|---:|
| POS sales | 130 | 7,141,100 |
| Paid POS sales | 107 | 5,761,100 |
| Pending POS sales | 23 | 1,380,000 |
| POS tenders | 100 | 5,760,400 |
| Immutable receipts | 100 | — |
| Fulfillments | 123 | — |
| Fulfillment events | 246 | — |
| Payment settlements | 66 | 3,960,000 net |
| Finance journal entries | 166 | 9,720,400 |
| Purchase requisitions | 0 | — |
| Purchase orders | 0 | — |
| Goods receipts | 0 | — |
| Supplier invoices | 0 | — |
| AP postings | 0 | — |
| Production batches | 0 | — |
| Production consumptions | 0 | — |
| Finished Goods movements | 0 | — |
| Inventory v2 ledger | 0 | — |
| Stock transfers / counts | 0 / 0 | — |
| CRM customers / loyalty entries | 0 / 0 | — |
| HR employee records | 0 | — |

Payment/Finance:
- Settlement: 66 matched; gross Rp3,960,000; fee Rp0; net Rp3,960,000; received Rp3,960,000; all 66 reconciled.
- Finance journal: 100 POS payment postings Rp5,760,400 + 66 manual settlement postings Rp3,960,000 = Rp9,720,400.
- 30 POS sales have no tender and no receipt. Seven of these are marked paid; seven paid rows lack tender/receipt and represent Rp700. Do not backfill by inference.
- Seven sales have no fulfillment.
- The missing paid-sale tender/receipt rows remain a POS E6 blocker even though existing tender/settlement journals reconcile to each other.

### Security blockers
- Three RLS-enabled tables have no policies: procurement_purchase_order_approval_policies, procurement_purchase_order_transitions, products.
- public.pos_resolve_tenant_account_type(uuid) is executable by authenticated; review/restrict through a reviewed least-privilege migration and negative tests.
- Leaked-password protection remains disabled; retain as visible warning.

### Exact-head CI evidence for PR #321
Seven queried workflow runs completed successfully:
- Disposable local Supabase migration replay, run 49688339401: PASS.
- QA Finance provisioning contract tests, run 49688339451: PASS; actual guarded provisioning job SKIPPED in pull_request context.
- Staging workflow mutation policy audit, run 49688339416: PASS.
- Feature acceptance and Midtrans contracts, run 49688339477: PASS.
- Kitchen KDS offline contract tests, run 49688339478: PASS.
- Free quality checks, run 49688339457: PASS.
- Free CRM disposable database replay, run 49688339449: PASS.
No shared Staging P01-P09 run, actual QA Finance identity provisioning, or business transaction E6 is established by these CI runs. PR #321 has no independent review at this refresh.

### Next merge/apply controls
1. Refresh the 51→18 crosswalk with the exact current 34-open-PR inventory and PR #321's 19 changed paths.
2. Port unique files/migrations into one owner PR per domain; do not merge old-base or stacked PRs wholesale.
3. Fix/justify the 3 RLS-policy gaps and resolver EXECUTE grant before related shared Staging migrations.
4. Reconcile POS's 7 paid sales lacking tender/receipt with source evidence; no guessed historical backfill.
5. Run positive Procurement, Production/Finished Goods, Inventory, CRM and HR lifecycles; zero-row data means NOT PROVEN, not PASS.
6. Run P01-P09, exact-head E2E and an authorized migration window only after the above gates.

Release gates remain TENANT_ISOLATION_RELEASED=false and PUBLIC_TENANT_ROUTING_RELEASED=false. Production remains audit-only.


## Documentation-only HEAD advancement

The Staging code/runtime base at the start of this refresh was 41dc101d5217ba6f4c758f031bbd214ac9cc390c. Subsequent commits in this refresh changed audit documentation only; re-query the staging branch ref for the current documentation tip. These commits do not alter SQL migration sources or business data. Supabase migration history remains 157 applied versions; source/history parity was rechecked at 157/157.


## Exact migration collision disposition — 35-PR refresh (16 Dec 2026)

- #216 migration `20261205100000_pos_historical_cash_finance_approval_gate.sql` has exact blob SHA `a2f56e7f82ecf89b6984b36ae1d30ae7080a02da`, identical to already-applied #279/Staging version `20261212063333_20261211220300_pos_historical_cash_finance_approval_gate.sql`. Do not replay #216's older version.
- #215 and #278 both contain identical #215 source migration `20261205120000_harden_historical_cash_backfill_source_evidence.sql`, blob SHA `096ff7715546cf97e3442e4dfd0def1b259524a8`. It is not applied in Staging. It has been ported once, forward-only, as #341 `20261216100000_harden_historical_cash_backfill_source_evidence.sql`. #278 must drop the duplicate source copy from its eventual disposition.
- #215's default privilege migration `20261205130000` and #285's `20261212210000` both revoke default privileges for PUBLIC/anon/authenticated on tables and sequences. Same functional effect, different SQL formatting/transaction wrapper. Canonical home is Domain 15 Admin & Access Control (#336); select one after review, never apply both.
- #225's supplier invoice, three-way AP, and settlement migrations (versions `20261205165400`, `20261205173000`, `20261205174500`) are not byte-identical to #279's corresponding applied versions (`20261212063325`, `20261212063328`, `20261212063330`). The applied #279 versions add invoice object MIME/size validation and stricter separation-of-duties checks. Treat #225's older SQL as superseded; do not replay it.
- #279's versions `20261212063325`, `20261212063328`, `20261212063330`, `20261212063333`, `20261212063335`, `20261212070155` are all in Staging migration history (6/6).
- #284 repeats several #279 Procurement and shared ACL paths; keep them out of the Order Management owner port. Its own unique Order migrations are `20261214120000`, `20261214123000`, `20261214133000`, and `20261214140000`; those still require their own exact-head/replay and dependency validation.
- #217 (657 changed files, base main) and #117 (180 changed files, base main) are broad historical snapshot/rebase envelopes, not safe domain PRs. #246 is the Staging→main promotion envelope, not a feature-owner PR. Do not merge any of these as if they were a single owner-domain delta.

PR #341 exact-head CI at `1d026bbd20a8ee63463c90cc5e1d471af70c6206`: runs 49842026339, 49842026345, 49842026273, 49842026284, 49842026370, 49842026198 completed. Quality, Feature/Midtrans, KDS, disposable migration replay, and CRM disposable replay passed. The protected QA Finance provisioning job was skipped by the pull_request trigger and requires a separately confirmed manual staging action. PR #341 has no independent review yet.

Current staging migration history: 157 versions, latest `20261215190335`. No migration from #341 was applied.


## PR36 adjudication and canonical ownership addendum — 19 Dec 2026

Baseline for this addendum: `553e0b4e69da60b8de4a4d6d0d90176637a963ec`. The 29 occurrence semantic ledger is recorded separately in `docs/audit/provenance/PR36_29_FILE_SEMANTIC_ADJUDICATION_553E0B4E_20261219.md`; this section integrates its disposition and canonical domain ownership into the PR36 master reconciliation.

### Canonical ownership model — 18 workflow domains

Ownership attaches to the business capability and its canonical domain PR, not to the historical source PR that happened to carry the blob. Broad historical envelopes (#217, #117) and promotion envelope (#246) are provenance sources only; they are not canonical owners. Each file has one primary owner; cross-domain dependencies remain explicit and do not create duplicate migration owners.

| Domain | Canonical ownership boundary |
|---|---|
| 1. Executive Command Center | Owner/HQ executive dashboards, sales monitoring, approvals and command-center aggregates |
| 2. POS & Checkout | POS checkout, tenders, shifts, receipts, cash close and cashier transaction authorization |
| 3. Order Management | Order lifecycle, queue/keyset, routing/failover, idempotency, status transitions and notifications |
| 4. Kitchen & Production | KDS, kitchen stations, production planning/output and production execution |
| 5. Menu & Recipe | Menu catalog, recipe/BOM definition, versioning and recipe-to-product mapping |
| 6. Inventory & Warehouse | Stock ledger, UOM, bins, inventory movements and finished-goods stock effects |
| 7. Procurement & Supplier | Requisitions, purchase orders, supplier approvals, receiving, invoices and AP |
| 8. Branch Operations | Branch configuration, operating controls and branch lifecycle |
| 9. Delivery & Fulfillment | Dispatch, courier handover, delivery events and fulfillment execution |
| 10. CRM & Loyalty | Customer segmentation, loyalty and customer lifecycle |
| 11. Finance & Accounting | Settlement, refund/finance evidence, journals, cash reconciliation and financial close |
| 12. HR & Workforce | Employee lifecycle, workforce assignment, job positions and HR operations |
| 13. Franchise & Expansion | Franchise onboarding, expansion pipeline and franchise governance |
| 14. BI & Analytics | Cross-domain analytical models, metrics and reporting semantics |
| 15. Admin & Access Control | Platform administration, privileged profiles, role/permission administration and ACL governance |
| 16. SaaS Tenant Management | Tenant lifecycle, tenant membership, tenant/branch authorization boundaries and tenant invitations |
| 17. Integrations & Automation | Payment-provider contracts, webhooks, external integrations and automation orchestration |
| 18. Quality / Compliance / Security | Shared CI, disposable replay, release gates, audit evidence, security controls and recovery tests |

### Canonical owner assignment for the 29 adjudicated occurrences

| Occurrence | Source PR | Canonical domain owner | Disposition |
|---:|---:|---|---|
| 1 | #217 | Quality / Compliance / Security | SUPERSEDED |
| 2 | #217 | Executive Command Center | ABSORB |
| 3 | #217 | Executive Command Center | ABSORB |
| 4 | #217 | POS & Checkout | ABSORB |
| 5 | #217 | Order Management | REPLACE |
| 6 | #217 | POS & Checkout | ABSORB |
| 7 | #217 | Menu & Recipe | ABSORB |
| 8 | #217 | Kitchen & Production | ABSORB |
| 9 | #217 | POS & Checkout | ABSORB |
| 10 | #217 | Finance & Accounting | ABSORB |
| 11 | #217 | Kitchen & Production | ABSORB |
| 12 | #217 | Admin & Access Control | ABSORB |
| 13 | #217 | SaaS Tenant Management | ABSORB |
| 14 | #217 | CRM & Loyalty | ABSORB |
| 15 | #217 | Integrations & Automation | ABSORB |
| 16 | #217 | Finance & Accounting | ABSORB |
| 17 | #217 | POS & Checkout | ABSORB |
| 18 | #217 | Menu & Recipe | ABSORB |
| 19 | #217 | POS & Checkout | REPLACE |
| 20 | #217 | SaaS Tenant Management | ABSORB |
| 21 | #217 | Quality / Compliance / Security | SUPERSEDED |
| 22 | #225 | Procurement & Supplier | ABSORB |
| 23 | #278 | Finance & Accounting | ABSORB |
| 24 | #278 | Finance & Accounting | ABSORB |
| 25 | #284 | Finance & Accounting | ABSORB |
| 26 | #284 | Order Management | ABSORB |
| 27 | #284 | Order Management | ABSORB |
| 28 | #284 | Order Management | ABSORB |
| 29 | #284 | Order Management | ABSORB |

The primary owner is accountable for the canonical migration/API/UI/test contract. For cross-domain effects, the owner must list dependent domains and include their contract tests; dependency does not authorize a second copy of the migration.

### PR36 disposition roll-up

- 29 source occurrences: 25 ABSORB, 2 SUPERSEDED, 2 REPLACE; zero KEEP and zero DROP.
- The 2 REPLACE items remain runtime-blocked until the dedicated exact-head disposable replay, dependency/ACL/RLS checks and forced-failure rollback probe pass.
- The dedicated verification harness is proposed in draft PR #360 and must not merge until its disposable workflow reports SUCCESS.
- This addendum does not assert that the 36 PRs have been merged, that the 18 domain owner PRs are all created, or that Staging has been migrated. It records canonical ownership of the adjudicated 29-occurrence subset only.
- The 36-open-PR snapshot above remains the intake/provenance inventory. Porting is sequential by canonical owner domain after all overlapping file and SQL migration occurrences have a final disposition; historical source PRs close only after every unique delta has a destination or documented retirement.


## Live PR ownership intake refresh — 19 Dec 2026

GitHub API snapshot at this refresh: **43 open PRs**. The prior 36-open-PR intake cohort has 34 still open; #342 and #343 are no longer open. Nine additional audit, evidence, security and verification PRs are now open, including this verification PR #360. Therefore the original “36-open-PR” count is a historical intake snapshot, not the live open count. The 18-domain ownership ceiling applies to canonical capability-owner PRs; audit/evidence/verification PRs are supporting work and do not create extra business-domain owners.

| Open PR | Primary domain / disposition class | Review state | Base |
|---:|---|---|---|
| #360 | Quality / Compliance / Security — disposable replay and rollback verification | Draft | [object Object] |
| #359 | Quality / Compliance / Security — guarded QA identity acceptance | Draft | [object Object] |
| #358 | Admin & Access Control — least-privilege Auth/ordering ACLs | Draft | [object Object] |
| #357 | Quality / Compliance / Security — file disposition audit | Draft | [object Object] |
| #356 | Quality / Compliance / Security — file manifest rebuild | Draft | [object Object] |
| #355 | Quality / Compliance / Security — SQL occurrence/provenance ledger | Draft | [object Object] |
| #353 | Quality / Compliance / Security — exact-head provenance audit | Draft | [object Object] |
| #352 | Order Management — migration parity (audit-only support) | Ready for review | [object Object] |
| #345 | Quality / Compliance / Security — Staging audit checkpoint | Draft | [object Object] |
| #321 | SaaS Tenant Management — OIDC tenant sessions and P01–P09 | Ready for review | [object Object] |
| #306 | Quality / Compliance / Security — tenant probe test expansion | Draft | [object Object] |
| #288 | Procurement & Supplier — supplier settlement evidence | Draft | [object Object] |
| #287 | Inventory & Warehouse — tenant inventory catalog mapping | Ready for review | [object Object] |
| #285 | Admin & Access Control — default ACL hardening | Draft | [object Object] |
| #284 | Order Management — order lifecycle/queue/routing/refund/notifications | Draft | [object Object] |
| #280 | Order Management — reseller H-2 date validation | Draft | [object Object] |
| #279 | Procurement & Supplier — invoice/three-way match/settlement | Draft | [object Object] |
| #278 | Finance & Accounting / Procurement — historical cash + procurement port envelope (noncanonical) | Draft | [object Object] |
| #246 | Release / promotion envelope — noncanonical | Ready for review | [object Object] |
| #238 | HR & Workforce — expose guarded HR E2E workflow | Draft | [object Object] |
| #225 | Procurement & Supplier — procure-to-pay and PO approval | Draft | [object Object] |
| #222 | SaaS Tenant Management — Tenant B profile activation tests | Draft | [object Object] |
| #221 | Quality / Compliance / Security — PRD-to-runtime evidence audit | Draft | [object Object] |
| #217 | Finance & Accounting — historical cash materiality guard (historical broad branch; split ownership) | Draft | [object Object] |
| #216 | Finance & Accounting — historical cash Finance Controller gate | Draft | [object Object] |
| #215 | Finance & Accounting — guarded historical cash backfill | Draft | [object Object] |
| #181 | POS & Checkout — HQ manual payment/tender operations | Draft | [object Object] |
| #177 | Quality / Compliance / Security — six-gate evidence contracts | Draft | [object Object] |
| #167 | Executive Command Center — executive approval E6 harness | Draft | [object Object] |
| #164 | Multi-domain historical feature envelope — noncanonical source; split by capability | Draft | [object Object] |
| #163 | Executive Command Center — sales monitor and approval contracts | Draft | [object Object] |
| #162 | Executive Command Center / POS & Checkout — broad foundations; split by capability | Draft | [object Object] |
| #161 | POS & Checkout — split tender and offline replay | Ready for review | [object Object] |
| #160 | Quality / Compliance / Security — NOT VERIFIED remediation tracking | Draft | [object Object] |
| #150 | Quality / Compliance / Security — food safety/recall/CAPA (Quality domain) | Draft | [object Object] |
| #146 | Integrations & Automation — Xendit payroll payout adapter (HR/Finance dependencies) | Draft | [object Object] |
| #127 | POS & Checkout — payment-proof atomicity | Draft | [object Object] |
| #123 | Order Management — public online checkout idempotency | Draft | [object Object] |
| #117 | SaaS Tenant Management — historical OIDC rebase envelope (noncanonical until split) | Ready for review | [object Object] |
| #111 | SaaS Tenant Management — OIDC tenant test sessions | Draft | [object Object] |
| #107 | Integrations & Automation — environment-validated Supabase runtime config | Draft | [object Object] |
| #104 | Integrations & Automation — production CORS contract (production remains audit-only) | Draft | [object Object] |
| #71 | SaaS Tenant Management — staging tenant fixtures (legacy source; reconcile with current OIDC) | Draft | [object Object] |

### Canonical owner convergence rules

- Keep one canonical capability-owner PR per business domain. Supporting audit/test PRs are merged or closed only after their evidence has been absorbed into the relevant domain owner PR or the master evidence ledger.
- Historical umbrella/source envelopes #217, #164, #162, #117, #278 and release promotion #246 are not canonical domain owners; split their unique deltas by file/SQL ownership before closure.
- Stacked PRs #163 and #161 target #164's feature branch; they are not mergeable as independent staging owners until rebased/ported against the exact Staging base and their inherited changes are deduplicated.
- #288 is stacked on #279's procurement branch; preserve its supplier settlement delta under Procurement & Supplier, not as a separate domain owner.
- The nine audit/verification PRs (#345, #352, #353, #355, #356, #357, #358, #359, #360) are supporting governance work. They do not alter the 18-domain capability ownership limit.
- Domains without a distinct current canonical owner candidate must remain GAP/NOT BUILT or be assigned in a future owner PR; do not force unrelated files into another domain merely to reach 18.


## Exact Staging refresh — 2026-12-19

### Baseline and live migration history

- GitHub `staging` HEAD: `7e7db806b407091eee8894b3c55ea7e3c48fd6f5`.
- Supabase Staging project: `higoadrzxnhzbbwhdbmh`, status `ACTIVE_HEALTHY`.
- Applied migration history: **164 rows**, latest version `20261218134320`.
- Current source migration directory at the original baseline: **165 SQL migration files**. The HR scoped-permissions migration was subsequently applied to shared Staging by Supabase as version `20261219034616`; this follow-up branch renames the source file to that exact applied version without changing SQL content.
- The earlier 36-PR file manifest and 614 SQL occurrence manifest remain tied to the older baseline `553e0b4e69da60b8de4a4d6d0d90176637a963ec`; they are not represented as refreshed at this newer HEAD by this addendum.

### Current migration pair evidence

| Area | Applied version | Other historical version | Live conclusion |
|---|---:|---:|---|
| POS cash tender / receipt / Finance | `20261129171431` | `20261129172425` | Only `20261129171431` is applied and source-present. The second version is absent from current source and applied history. |
| KDS tenant scope | `20261129171529` | `20261129172429` | Only `20261129171529` is applied and source-present. The second version is absent from current source and applied history. |
| Admin profile security guard | `20261129172109` | `20261129172431` | Only `20261129172109` is applied and source-present. The second version is absent from current source and applied history. |

There are not two applied versions in any of these pairs in the current live history. Do not edit `schema_migrations` or synthesize missing duplicate rows. Exact source blobs still need to be compared before assigning final semantic duplicate/supersession classifications.

### Previously un-applied migration evidence

- `20261129133000_pos_single_cash_tender_allocation` is now present in Staging applied history and its matching source migration exists.
- `20261205150000_audited_branch_manager_sales_admin_activation` is absent from applied history and intentionally archived at `docs/migration-source-archive/20261208/20261205150000_audited_branch_manager_sales_admin_activation.sql`, not in the executable migration directory.
- Exact semantic review shows the archived file defines `dlice_activate_branch_manager_sales_admin_audited` for a fixed QA-TENANT-B activation path. Current source/applied migration `20261210140511_owner_audited_existing_branch_manager_provisioning` defines `dlice_provision_existing_branch_manager_audited`, and the current `dlice-orders` Edge Function calls the new provisioning RPC; there are zero active Edge references to the archived RPC.
- Classification: the archived `20261205150000` capability is **SUPERSEDED**, not an unexplained missing executable migration. Do not replay the archived migration or edit migration history.

### Replay and release posture

- The PR36 replacement migration replay harness is attached to this exact-head branch and must pass on the full 164-migration current Staging source plus the harness-only additions.
- No shared Staging migration or data mutation was made by this audit refresh.
- Production remains audit-only.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until P01–P09 and public routing probes actually execute and pass with zero skipped or blocked probes.


## HR scoped-permissions migration application and source alignment

- Applied to Supabase Staging project `higoadrzxnhzbbwhdbmh` after exact-head disposable replay success.
- Supabase recorded version `20261219034616`, name `hr_employee_scoped_permissions_only`.
- The original source file was named `20261219191000_hr_employee_scoped_permissions_only.sql`. The Supabase migration API generated the applied timestamp, so the source filename is being aligned to `20261219034616_hr_employee_scoped_permissions_only.sql` in a follow-up PR.
- No SQL content was changed; only the source filename/version is reconciled. No direct edit to `schema_migrations` was made.
- Post-apply checks: 165 applied rows; 1 active HR employee; the employee's tenant membership permissions match the assigned job position; the HR onboarding RPC is not SECURITY DEFINER; EXECUTE is denied to anon/authenticated and granted to service_role.
