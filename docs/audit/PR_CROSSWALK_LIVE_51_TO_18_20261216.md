
## Live refresh addendum — 16 Dec 2026

This addendum supersedes the earlier "Current 33 open PRs" snapshot. GitHub was re-queried; 34 PRs are currently open. The original 51-PR file-level manifest remains intact and is the source for exact changed paths, migrations, workflow YAML and test paths. This addendum records the current branch/SHA inventory and post-inventory PR #321.

### Current open PRs — exact branch and SHA snapshot

| PR | Domain / disposition | Base | Head branch | Head SHA | Base SHA |
|---:|---|---|---|---|---|
| #321 | SaaS Tenant Management — OIDC broker, new post-inventory PR | staging | forward/saas-tenant-management-oidc-20261216 | dfb9d0b684bb52a19b9c568b4ea492f110028cb6 | 41dc101d5217ba6f4c758f031bbd214ac9cc390c |
| #306 | SaaS Tenant / Security acceptance | staging | test/staging-role-authorization-probes-20261215 | 5c3d70976fa59b5eb29f667d3c05490134d78720 | 68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b |
| #288 | Procurement — settlement proof bytes | forward/staging-6abb78ef-finance-procurement-pos-20261211 | forward/procurement-settlement-proof-bytes-20261212 | ed2dd99010346373666a3f99ff56af86524a871b | 3ebd2c1afadb255a02f813b611a8defbc08d80b4 |
| #287 | Inventory — Owner-authorized tenant catalog mapping | staging | forward/inventory-owner-tenant-catalog-mapping-20261212 | bc8d3c84314c74078ca344d1fb4709e82636a0b7 | 025072999bc84e23d5fa2509485ab709e45fae9b |
| #285 | Admin & Access Control — default ACL hardening | staging | forward/admin-default-acl-hardening-20261212 | c2c7afa950cb00d6685669417864b15358ccb218 | 025072999bc84e23d5fa2509485ab709e45fae9b |
| #284 | Order Management — queue, capacity, routing, concurrency, refunds | staging | forward/order-cancellation-refund-lifecycle-20261212 | 4231cd8c7f89c4d4c7b48a7446e5371cd033c104 | 68f9a876b7d7162ebfd31edd0e1d3f83ed195e8b |
| #280 | Order Management — reseller H-2 validation | staging | fix/reseller-fulfillment-date-regex-20261211 | ddc3280d3912af926e90e62b4fb023d682ab48ce | 6abb78ef2a6dc88a01280eabead9db81ad66bc66 |
| #279 | Procurement & Supplier — invoice/AP/settlement | staging | forward/staging-6abb78ef-finance-procurement-pos-20261211 | 3ebd2c1afadb255a02f813b611a8defbc08d80b4 | 6abb78ef2a6dc88a01280eabead9db81ad66 |
| #278 | Migration & Reconciliation — unapplied Cash/procurement source port | staging | reconcile/staging-baseline-6abb78ef-20261211 | 23b28236ed42be331c134c5c763e8ff54b13ed36 | 6abb78ef2a6dc88a01280eabead9db81ad66 |
| #246 | Staging→main promotion envelope, not a domain PR | main | staging | 41dc101d5217ba6f4c758f031bbd214ac9cc390c | c45e9959f82c4fd5bf150b519c44773824cd692d |
| #238 | HR & Workforce — protected HR E2E workflow on main | main | fix/expose-staging-hr-e2e-workflow-main-20261206 | 9c2017b0332c23467b5d79408eba6f36e90e7076 | c45e9959f82c4fd5bf150b519c44773824cd692d |
| #225 | Procurement & Supplier — integrated procure-to-pay | staging | feat/procurement-supplier-invoice-intake-20261205 | 6909a4284549701bccd3f01aa3da64914443f5df | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #222 | SaaS Tenant Management — Tenant B activation pgTAP | staging | test/tenant-b-profile-activation-pgtap-20261205 | e4f7eaa7e76d56c2caea79f84195b401283e4913 | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #221 | Quality / Compliance / Security — audit evidence | staging | audit/20261205-total-fnb-os-evidence | 0f09bf8b437f9fdb9217d538cb5c563fe71ca784 | 158ab9904a76479fc76f5d9aa30dd50623766014 |
| #217 | Finance & Accounting — historical cash guard, main-based | main | fix/historical-cash-materiality-sql-guard-20261205 | 004f644027f99a17f38a744a4db3e3d613dcb980 | 1aea499be2ea827b69f1afb555d26d20a1c8c854 |
| #216 | Finance & Accounting — Finance Controller approval gate | staging | fix/pos-historical-cash-finance-approval-gate-20261205 | 56893043df4fdf5dcaa625de56bd387c957c0324 | 8fa41da0bd2fde282ea20aba725184345752e47d |
| #215 | Finance & Accounting — guarded historical Cash workflow | staging | fix/staging-historical-cash-backfill-workflow-20261204 | dbabbfbb8d126d074737e61923cc5807eadcece5 | 8fa41da0bd2fde282ea20aba725184345752e47d |
| #181 | POS & Checkout — HQ bank transfer/QRIS manual payment | staging | feat/hq-manual-payment-pos-20261130 | 29807a503aa8606e81342de96a16b6a0ff2097a8 | df0aa3a9e6131f1599f00c60b21de6596c37ebc4 |
| #177 | Quality / Compliance / Security — six-gate evidence, main-based | main | feat/feature-evidence-six-gate-contract-20261129 | c2dd036883963b8320e6745eeaab422ee27af246 | 22686ddee612789fbef9ef4c996695ef273b56bd |
| #167 | Executive Command Center — E6 approval harness, main-based | main | chore/staging-executive-approval-e6-harness | d4fb2381644b53cabc59b86f9a5dee0d3e42f1e1 | a0e6ba78b18a6d81cde539aa8d3ff2d4abf9bd55 |
| #164 | Multi-domain source parent; split unique changes, never merge wholesale | staging | feat/executive-pos-order-workflows-20261128 | 80080ea7c21dca746915d4d2d3a6dfe08b44fffb | 692e209ccdf8e0853f17e53769e32cb33c5035a4 |
| #163 | Executive Command Center — approval child of #164 | feat/executive-pos-order-workflows-20261128 | feat/executive-pos-approval-workflows-20261128 | 3d471ea92a715387bb1590eab3e63f11e427e654 | e80cc2569b331d1bb0538b0a3ad99d10ee4ec415 |
| #162 | Executive Command Center — POS foundation child | feat/executive-pos-workflows-20261128 | 7413af0a9aa5dfce22103e4e209fffe61a2f8543 | b691d4acc583a7ad15db84310b8b893170e53f1b |
| #161 | POS & Checkout — split tender/offline child | feat/pos-split-tender-ui-20261128 | 83d4e1afb7672e77b6d59377749e4ec9df8ae217 | 88c4c027ae03b30c6897eeee39761657465af081 |
| #160 | Quality / Compliance / Security — NOT VERIFIED register | staging | work/not-verified-65-remediation-20261128 | 444ebedf3572c583f41b869a6ac19c8c6939b882 | 692e209ccdf8e0853f17e53769e32cb33c5035a4 |
| #150 | Quality / Compliance / Security — food safety/CAPA | feat/eight-domain-transactional-workflows-20261125 | feat/quality-food-safety-supplier-capa-20261126 | 1814db492b21fc9c8eee06d258fedbc4d9a0f8d4 | e0f31cb5350a7f6777028a64b24414e820925b72 |
| #146 | HR & Workforce — payroll provider adapter | feat/eight-domain-transactional-workflows-20261125 | feat/xendit-payroll-payout-adapter-20261125 | f0a9678a01cb619e8e996b8810ba15c60c45b8ab | e0f31cb5350a7f6777028a64b24414e820925b72 |
| #127 | Order Management — Standard buyer payment-proof lifecycle | staging | feat/atomic-payment-proof-upload-20261121 | e52ea75a218eedecc513ec52311adaee25f241ba | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #123 | Order Management — Standard buyer checkout idempotency | staging | feat/online-order-idempotency-20261121 | 9024f2ce6067fe4252f5110942017e27ac1ed7b5 | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #117 | SaaS Tenant Management — stale main-based OIDC broker | main | rebase/oidc-session-broker-on-staging-20261120 | 46a00cb6ce09c0440db2c82a5cec75ef7bda5423 | 2964ae7e1585988eae233ec0ee303430b718311b |
| #111 | SaaS Tenant Management — OIDC broker predecessor | staging | feat/staging-oidc-tenant-session-broker-20261120 | 016715bfa00d6c400d8320cbd0d2001ff3335ee8 | 78f929dac2b05f436aaa7f50005310166f8a4779 |
| #107 | Integrations & Automation — runtime config residual | staging | feat/staging-runtime-config-smoke-20261118 | db6c5fe2ab7d4539b9e119b172e2f309aec4303e | 39a9c96156b5c0af8b70e689da10cdd9b3b10122 |
| #104 | Quality / Compliance / Security — production CORS contract, main-based | main | security/production-cors-contract-main-20261120 | a510f349b29c257942cb0c5ce418c14c64ebbb88 | 2bb254bfb06baa8a3847b9112552f9413420b9f0 |
| #71 | SaaS Tenant Management — tenant fixture source | staging | fix/staging-tenant-fixtures-20261103 | d8bc78dcb4ff1c86ca3207cf608d57785a00b765 | 010fd39b37717d0c29a4f123e94a22ff02eae036 |

### PR #321 exact changed paths (19 total)

1. .github/workflows/crm-disposable-db.yml
2. .github/workflows/quality-checks.yml
3. .github/workflows/staging-tenant-isolation-acceptance.yml
4. docs/security/STAGING_GITHUB_OIDC_SESSION_BROKER.md
5. supabase/config.toml
6. supabase/functions/staging-tenant-session/claims.ts
7. supabase/functions/staging-tenant-session/claims_test.ts
8. supabase/functions/staging-tenant-session/index.ts
9. supabase/migrations/20261216005000_staging_machine_session_issuance_audit.sql
10. supabase/tests/branch_manager_provisioning_contract.test.sql
11. tests/contracts/migration-source-recovery-contract.test.mjs
12. tests/contracts/no-legacy-staging-fixture-automation.test.mjs
13. tests/contracts/staging-oidc-tenant-session-broker.test.mjs
14. tests/contracts/staging-passwordless-e2e-contract.test.mjs
15. tests/contracts/staging-secret-workflow-contract.test.mjs
16. tests/contracts/staging-tenant-gate-deploy-acceptance-contract.test.mjs
17. tests/contracts/tenant-runtime-probe-contract.test.mjs
18. tests/runtime/dlice-tenant-jwt-isolation.mjs
19. tests/runtime/tenant-fixture-discovery.mjs

### Disposition and dependency decisions

- #314/#317/#318/#319/#320 are merged to Staging; #311/#312/#313 restore/normalize migration source provenance.
- #321 is the current SaaS Tenant candidate; it may absorb only proven unique OIDC broker changes from #111/#117 and tenant fixture/acceptance deltas from #71/#222/#306. It is not merge-ready: independent review absent, P01-P09 not run against shared Staging, guarded provisioning job skipped in PR context.
- #246 is a Staging→main promotion envelope, not a domain PR; do not merge it to reduce PR count.
- #163/#162/#161 are stacked under #164; #288 depends on #279; #280 is an Order child; #278 is a source-port helper; #217 is main-based. Rebase and port unique deltas before any merge/close.
- #215/#216/#217 historical cash work requires Finance Controller approval and evidence; do not execute historical backfill by inference.
- #285 includes Admin ACL plus reseller fixtures and multiple migrations; split by semantic owner.
- #284 includes Order code, Procurement migrations and shared security changes; split each migration by domain before porting.
- #279/#225 overlap Procurement/AP migrations; compare full SQL bodies and semantic effects, then retain one canonical invoice→three-way match→settlement→AP chain. Port proof verification bytes from #288 separately.
- #287 must be compared against merged #314 before any inventory catalog changes are ported.
- #107 is Integration runtime config; #238 is HR workflow exposure.
- Franchise & Expansion, BI & Analytics, Branch Operations, Delivery & Fulfillment and CRM & Loyalty still need explicit canonical owner PRs or unique-delta extraction from umbrella work.

Do not close any PR solely to reach 18. The target is 18 canonical business-domain owners; all unique files, migrations, workflows, tests and dependencies must be ported and exact-head retested first.
