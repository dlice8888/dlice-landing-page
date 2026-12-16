# Exact file-level PR delta ledger — 34 open PRs vs Staging

Baseline Staging commit: `2f884582d8c7825cbfbec937642c551e1596d86b`. Same Git blob SHA is not a unique delta. Candidate deltas are exact file-level differences to Staging.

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
  }
]
```
