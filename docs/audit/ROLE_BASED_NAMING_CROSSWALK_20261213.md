# D’Lice canonical tenant and role naming crosswalk — 13 December 2026

## Scope and safety
Read-only inspection of Supabase Staging project `higoadrzxnhzbbwhdbmh` and repository `dlice8888/dlice-landing-page`, branch `staging`, commit `025072999bc84e23d5fa2509485ab709e45fae9b`. This candidate changes source only. No database, Auth, membership, assignment, RLS, production, or release-gate mutation has been performed.

## Canonical rules
- Business tenants: **D’Lice Internal** and **D’Lice Reseller**.
- Test-only tenant: **D’Lice QA Isolation**. Keep it separate to preserve negative cross-tenant acceptance; it is not Reseller.
- Accounts follow job/channel names: **Owner**, **Branch Manager**, **Reseller**, **Cashier**, **Finance**, **IT**.
- Reseller is a customer sales channel, not an employee job position.
- IT is a technical Auth identity only: no operational profile, membership, branch assignment, or business permission.
- Branches use actual branch names or explicit QA purpose, never Tenant A/B labels.

## Verified Staging tenant crosswalk
| Current DB legal name | Canonical display name | Stable slug (unchanged) | Immutable tenant UUID | Purpose |
|---|---|---|---|---|
| D’Lice FnB | D’Lice Internal | `dlice-default` | `00000000-0000-4000-8000-000000000001` | Standard/internal; 154 branches |
| D’Lice Staging Isolation | D’Lice QA Isolation | `staging-isolation` | `00000000-0000-4000-8000-000000000002` | Trial QA tenant; cross-tenant isolation only |
| D’Lice Reseller Staging | D’Lice Reseller | `staging-reseller` | `aa712d6a-ffc5-44c5-a15b-11054b83b26c` | Trial reseller channel; account_type=reseller |

**Important:** historical Tenant B / QA-TENANT-B maps to D’Lice QA Isolation, not D’Lice Reseller. The reseller tenant is a separate row identified by slug `staging-reseller` and `account_type='reseller'`. Preserve all three UUIDs.

## Branch crosswalk
| Current label | Canonical label | Stable code | Tenant |
|---|---|---|---|
| Staging Isolation Branch | QA Isolation Branch | `STAGING-ISOLATION-01` | D’Lice QA Isolation |
| Staging Reseller Branch | QA Reseller Branch | `STAGING-RESELLER-01` | D’Lice Reseller |
| Staging Operations 01/02/03 | Staging Operations 01/02/03 | `STAGING-OPS-01/02/03` | D’Lice Internal |
| D’Lice Head Office | D’Lice Head Office | `DLC-HQ` | D’Lice Internal |

The 150 `DLC-B001`–`DLC-B150` records are generic `Slot Cabang NNN` master labels, not A/B aliases. Do not invent actual outlet names; replace only from an owner-approved branch master list.

## Legacy alias crosswalk
| Legacy label / variable | Canonical replacement |
|---|---|
| Tenant A / Tenant B | D’Lice Internal / D’Lice QA Isolation (historical isolation tests only) |
| QA-DLICE-A/B/C | STAGING-OPS-01/02/03 |
| QA-TENANT-B | STAGING-ISOLATION-01 |
| QA-RESELLER-E6 | STAGING-RESELLER-01 |
| STAGING_TENANT_A_USER_ID | Explicit role identity, e.g. STAGING_BRANCH_MANAGER_USER_ID |
| STAGING_TENANT_B_USER_ID | STAGING_ISOLATION_QA_USER_ID only for second-tenant negative probes |
| STAGING_TENANT_A/B_* | Role-specific user IDs plus explicit tenant/branch scope |

Legacy strings may remain in historical audit documents and regression tests whose purpose is to assert their retirement. They must not be active user-facing labels.

## Repository inspection — current Staging source
- `.github/workflows/staging-tenant-isolation-acceptance.yml` already consumes role-based Owner, Reseller, Branch Manager, Cashier, Finance and IT user IDs; it is manual/read-only and keeps release flags false.
- `tests/staging/kds-pos-stock-positive.mjs` discovers Cashier membership and branch assignment dynamically; requires active Cashier membership and POS-only permission.
- `tests/staging/procurement-receiving-positive.mjs` derives Branch Manager and Finance scopes from live assignments; Finance approver must be Finance Controller at HQ.
- `tests/staging/identity-provisioning.md` defines role-based identities; Reseller onboarding is separate from employee onboarding; IT remains Auth-only.
- `.github/workflows/staging-provision-it-identity.yml` and `tests/staging/provision-it-auth-only.mjs` provision IT manually in Staging only, with explicit confirmation and no operational access.
- `supabase/migrations/20261210172847_retire_legacy_staging_tenant_branch_labels.sql` is already applied in Staging. It retired old QA branch aliases while preserving UUIDs. Never replay or edit it.
- `.github/workflows/reseller-e6-staging.yml` now invokes `scripts/qa/reseller-e6-staging-role-based.mjs`, which uses existing Auth UUIDs, passwordless magic-link sessions, dynamically discovered tenant/branch/job IDs, and read-only Cashier/Finance preflight. The old password-based `scripts/qa/reseller-e6-staging.mjs` entrypoint is disabled.
- `scripts/qa/reseller-sales-order-staging.mjs` now resolves its Reseller tenant and branch IDs through the same canonical Staging fixture resolver; it already used passwordless existing-user authentication.
- Contract tests enforce dynamic fixture discovery, distinct identities, passwordless authentication, and no automatic permission grants.

## Live account preflight
- Owner and Branch Manager login were confirmed by the owner.
- Branch Manager has active `branch_manager` membership in D’Lice Internal and an active assignment to `STAGING-OPS-01`.
- Reseller Auth identity exists but has no profile, membership or branch assignment. Onboard it as a customer-channel Reseller in D’Lice Reseller.
- Cashier Auth identity exists but has no profile, membership or assignment. Target: `branch_worker` profile, `cashier` job position, exactly one effective branch assignment in the tenant where the cashier works, and active membership role `cashier` with `["pos"]` only. For the Reseller POS E2E fixture, this is the dedicated `STAGING-RESELLER-01` branch; do not assume every Cashier belongs to D’Lice Internal.
- Finance Auth identity exists but has no profile, membership or assignment. Target: Finance Controller at `DLC-HQ`, `branch_worker` profile with Finance/Reports/Audit permissions, and active Finance membership scoped to the workflow being approved. For the Reseller payment E2E, that means a separate Reseller-tenant Finance membership with `["finance"]` only, in addition to the Internal HQ membership. Keep approver distinct from Owner and requester.
- IT Auth identity exists but has no profile, membership or assignment. Keep Auth-only; test operational denial. Login does not imply operational dashboard access.

## Candidate Staging migration
`20261212192430_canonical_tenant_display_names.sql` was applied to Staging in a guarded transaction after disposable replay passed. It changes tenant `legal_name` and the two QA branch display names only. It preserves slugs, UUIDs, memberships, assignments and all FKs; it does not touch the 154 internal branch master records. The repository source timestamp matches the recorded Staging migration version.

## Acceptance before account activation
1. Exact-head quality and disposable migration replay passed for the previous candidate; rerun CI after the migration source timestamp synchronization.
2. Applied Staging migration `20261212192430_canonical_tenant_display_names`; post-apply read-only checks verified canonical labels and unchanged tenant/branch UUIDs. The four test identities still have zero profiles, memberships and assignments.
3. Complete Owner-authorized onboarding outside the E2E runners: Reseller customer-channel membership; Cashier POS-only membership and one effective assignment in its correct tenant; Finance Controller HQ assignment plus workflow-scoped Finance membership.
4. Set protected staging readiness variables only after read-only DB checks confirm the exact scopes. Runners must refuse to infer or grant missing access.
5. Onboard Reseller through the Reseller customer-channel workflow; never give it an employee job position.
6. Keep IT Auth-only.
7. Run P01–P09 and role-based positive E2E plus cross-tenant/branch denials. Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until full release evidence passes.

## Status
- Naming standard: APPROVED.
- Live Staging mapping: READ-ONLY VERIFIED.
- Canonical display migration: APPLIED TO STAGING; source synchronized to applied migration version.
- Reseller E6: RUNNER REFACTORED; authenticated E2E BLOCKED pending Owner-authorized provisioning.
- Cashier / Finance activation: BLOCKED pending Owner-authorized setup and acceptance.
- IT: Auth identity present; retain Auth-only.
- Production: READ-ONLY.
