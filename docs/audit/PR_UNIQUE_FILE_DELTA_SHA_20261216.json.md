# Exact file-level PR delta ledger — 34 open PRs vs Staging

Baseline Staging commit: `2f884582d8c7825cbfbec937642c551e1596d86b`. Each record compares Git blob SHA at current PR head with baseline Staging tree for every path in the fully paginated 51-PR file manifest. Same blob SHA is not a unique delta. Candidate deltas require path-level review; migration blob duplicates are calculated across all records.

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
  }
]
```
