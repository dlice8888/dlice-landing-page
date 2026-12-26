# D'Lice operating-set reconciliation: 18 issues / 18 PRs / 1 workflow

Audit date: 2026-12-25
Repository: `dlice8888/dlice-landing-page`
Target branch for this report: `chore/staging-master-acceptance-orchestrator`
Environment boundary: Staging only; Production remains untouched.

## Required operating set

- Exactly 18 canonical domain issues: #322–#339.
- Exactly 18 canonical domain PRs: one accountable integration PR per issue/domain.
- Exactly one workflow YAML under `.github/workflows/`: the master Staging acceptance entrypoint.
- A domain PR is not accepted merely because it exists or its static CI is green. It must have traceable source deltas, migration provenance, tests, exact-head evidence, and domain acceptance.

## Canonical issue register

| Domain | Canonical issue |
|---|---:|
| 01 Executive Command Center | #322 |
| 02 POS & Checkout | #323 |
| 03 Order Management | #324 |
| 04 Kitchen & Production | #325 |
| 05 Menu & Recipe | #326 |
| 06 Inventory & Warehouse | #327 |
| 07 Procurement & Supplier | #328 |
| 08 Branch Operations | #329 |
| 09 Delivery & Fulfillment | #330 |
| 10 CRM & Loyalty | #331 |
| 11 Finance & Accounting | #332 |
| 12 HR & Workforce | #333 |
| 13 Franchise & Expansion | #334 |
| 14 BI & Analytics | #335 |
| 15 Admin & Access Control | #336 |
| 16 SaaS Tenant Management | #337 |
| 17 Integrations & Automation | #338 |
| 18 Quality / Compliance / Security | #339 |

The three additional open issues discovered in the current inventory are routed into the canonical register; they are not separate domain owners:
- #475 protected, backup-gated migration apply -> #339 (migration governance), with schema changes owned by the affected domain PR.
- #476 reseller revenue recognition and balanced Finance posting -> #332.
- #477 tenant-aware public Buyer checkout -> #323.

Do not close these source issues until their complete acceptance criteria and evidence links are copied into the canonical owner issue and the dependency is represented in the owning PR.

## Current Staging workflow inventory

The Staging branch currently contains 32 workflow YAML files:

- `150-branch-concurrency.yml`
- `branch-operations-disposable-replay.yml`
- `crm-disposable-db.yml`
- `disposable-backup-restore-drill.yml`
- `disposable-migration-replay.yml`
- `executive-command-center.yml`
- `feature-acceptance-midtrans.yml`
- `internal-table-deny-policy-contract.yml`
- `pos-checkout.yml`
- `procurement-supplier.yml`
- `quality-checks.yml`
- `reseller-sales-pricing.yml`
- `reusable-node-contract.yml`
- `reusable-postgres-qa-script.yml`
- `staging-e6-fixture-cleanup.yml`
- `staging-hr-onboarding-e2e.yml`
- `staging-kds-pos-stock-positive-e2e.yml`
- `staging-kitchen-kds-contract.yml`
- `staging-migration-reconciliation.yml`
- `staging-mutation-policy-audit.yml`
- `staging-owner-auth-repair.yml`
- `staging-p0-public.yml`
- `staging-p0-smoke.yml`
- `staging-pr308-readonly-tenant-acceptance.yml`
- `staging-procurement-positive-e2e.yml`
- `staging-provision-it-identity.yml`
- `staging-qa-finance-controller-provisioning.yml`
- `staging-rest-deny-runtime.yml`
- `staging-runtime-cors-probes.yml`
- `staging-scheduled-mutation-gate.yml`
- `staging-tenant-isolation-acceptance.yml`
- `stock-transfer-tenant-boundary.yml`

## Master workflow status

PR #481 adds `.github/workflows/dlice-master-staging-acceptance.yml`, but it still calls reusable workflow files. Therefore it is a master orchestrator, not yet the requested literal one-workflow implementation. The child workflows still exist, and the master has not been dispatched on a single candidate SHA.

GitHub documents reusable workflows as separate workflow YAML files stored in `.github/workflows/`; calling them from a master does not reduce the directory to one workflow file. See [GitHub workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax) and [reusable workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows).

## PR consolidation disposition

The earlier 51-PR crosswalk and file manifest are historical snapshots, not a current merge authorization. Current PR candidates created after that snapshot (#452, #455, #458, #469–#481) and older multi-domain envelopes require fresh comparison against current Staging. Do not infer domain ownership from PR title, path overlap, or a prior snapshot alone.

For each source PR, record:
1. source head SHA and merge base against current Staging;
2. unique commits and changed paths;
3. migration filenames, blob hashes, semantic duplicates, and applied-state provenance;
4. test/workflow logic and trigger/security boundary;
5. canonical issue and canonical PR receiving each unique delta;
6. exact-head CI and runtime evidence after port;
7. disposition only after the receiving PR proves equivalence.

Do not merge or close broad promotion envelopes (#451/#453), multi-domain parents, or PRs with unique unported commits merely to force the count to 18.

## Release and mutation safety

- Preserve protected P01–P15 PASS evidence at its certified SHA; do not overwrite or relabel it.
- Expected fail-closed outcomes remain BLOCKED, not PASS and not authorization failure.
- Keep all uncertified mutation probes closed.
- Disposable migration replay and backup/restore drills must use disposable isolated databases only.
- No business payloads, Staging migration apply, schema history repair, Production mutation, or release-gate opening is authorized by this consolidation report.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false` until their complete release criteria pass.

## Exit criteria

This consolidation is complete only when all are true on a recorded candidate SHA:
- exactly 18 canonical open domain issues (#322–#339), with extra source issues safely absorbed and closed as duplicates/completed only after traceability;
- exactly 18 canonical open domain PRs, each linked to one canonical issue, with every unique source delta either ported or explicitly retained as a documented blocker;
- exactly one workflow YAML in `.github/workflows/`, with all triggers, jobs, dependencies, permissions, environments, secret boundaries, inputs, artifacts, and result semantics preserved;
- full exact-head master run reviewed job-by-job and artifact-by-artifact;
- migration source/history reconciliation, security gates, authenticated E6, and backup/restore preflight independently proven;
- no required acceptance job silently skipped; PASS / FAIL / BLOCKED / SKIPPED classifications remain semantically correct;
- no merge or release gate change before the required evidence is complete.

Current result: **NOT COMPLETE**. This file records the verified target and current blockers; it is not a claim that 18 PRs or one workflow have already been achieved.


## Live verification addendum — 2026-12-25 (fresh API read)

This addendum supersedes only the corresponding live counts above where they differ; it does not authorize merges, closures, hosted mutations, or release-gate changes.

### Verified repository state

- Open issues: **18**, exactly #322–#339. Fresh open-issue search returned these 18 canonical domain issues and no additional open issue. Earlier references to #475–#477 as open source issues are historical and must not be treated as current open issues without a new API read.
- Open pull requests: **45**, not 18. The current open set includes #481, #480, #479, #478, #474, #473, #472, #470, #469, #458, #455, #453, #452, #451 and older domain/baseline PRs. The 18-PR target is **not met**.
- Workflow YAMLs on `staging`: **32**. The PR #481 head branch contains **33** workflow YAMLs because it adds `dlice-master-staging-acceptance.yml`. Therefore the PR branch does not yet meet the literal one-file requirement.
- PR #481 remains open and Draft. Its current head at the time of this read was `739054dfea58f9c45d4670dcac9b75b7e4e9fb9d`.

### Exact-head CI snapshot

At least the following check-runs were queued or in progress at inspection: reusable Midtrans contracts (queued), reusable feature evidence (in progress), static checks (two runs in progress), and contract tests (in progress). The standalone mutation-policy check completed successfully. Vercel Preview check completed successfully. The QA Finance provisioning job was **skipped** on the PR event; that is not provisioning evidence and is not authenticated E6.

### Newly identified workflow preservation blocker

The master invokes `./.github/workflows/staging-hr-onboarding-e2e.yml` via `workflow_call`. That child file has a second trigger path: a push on `chore/staging-role-account-identifiers` can enter the HR/POS/KDS/Inventory/Finance E6 job when commit-message markers are present. It also provisions/updates a persistent QA employee/Auth identity and then runs positive-path operational E2E. This branch-specific trigger and mutation lane must be explicitly dispositioned and safely represented before deleting or inlining the child workflow. Do not broaden this lane or copy its secrets into PR jobs.

### Safety disposition

- No PR was merged or closed by this addendum.
- No workflow YAML was deleted or disabled.
- No Staging migration apply, repair, DDL, business payload, QA identity provisioning, or authenticated E6 was executed.
- Production remains untouched.
- P01–P15 evidence remains bound to its original certified SHA; it is not transferred to #481's head.
- Keep `TENANT_ISOLATION_RELEASED=false` and `PUBLIC_TENANT_ROUTING_RELEASED=false`.

### Required next actions

1. Complete a 45-PR commit/file/migration/test/workflow provenance manifest; path overlap alone is not a safe duplicate test.
2. Select one accountable PR per issue #322–#339 only after all unique commits and migrations are ported and exact-head tests prove equivalence.
3. Convert all 32 Staging workflow entrypoints to one workflow file while preserving triggers, branch filters, confirmations, protected environments, permissions, secrets, concurrency, stable check contexts, artifacts, and BLOCKED semantics. Inline jobs or move reusable implementation into non-workflow scripts/composite actions; a reusable workflow YAML still counts as another workflow file.
4. Re-run full CI on the resulting exact candidate SHA, then separately run protected Staging acceptance and E6 only with explicit QA mutation authorization and all prerequisites PASS.

Current operating-set result remains **NOT COMPLETE: 18 issues / 45 open PRs / 32 Staging workflow YAMLs** (33 on the #481 branch).


## Implementation tranche — hard enforcement of the one-workflow exit gate

Commit `ba65e39feab6d69d5f2aea819db0c670a012fafc` adds `scripts/staging/workflow-consolidation-audit.mjs`.

Commit `956d6cd25d144499208270e45c14a86b93cf4bd0` wires the audit into the master workflow's quality-contract job. The audit is designed to fail closed while:
- the workflow directory contains anything other than exactly one YAML file;
- the sole file is not `dlice-master-staging-acceptance.yml`;
- any local reusable workflow reference (`uses: ./.github/workflows/...`) remains;
- required master controls (manual dispatch, read-only permissions, concurrency, acceptance summary, and false-by-default mutation confirmation) are absent.

Commit `5beb82a550eb60222dc91855955fc929c9131d3d` corrects the audit's regular-expression matching so YAML extensions, reusable workflow references, and false-by-default confirmation are detected as intended.

This is an intentionally blocking acceptance guard, not a claim that consolidation has passed. Current live inventory remains 33 workflow YAMLs on the PR branch (32 on `staging`), so the expected audit outcome is **BLOCKED** until all workflow implementations are safely consolidated. No legacy workflow was deleted, and no workflow trigger, protected environment, credential, or mutation lane was silently discarded.

Current PR branch head after this tranche: `5beb82a550eb60222dc91855955fc929c9131d3d`.


### Audit implementation correction and syntax verification

Commit `c7a5f5b6e5eb2933ee387e991c62ff22f1793d2a` corrects the audit implementation to use executable JavaScript string concatenation and verified regular expressions. `node --check` passed against the corrected script source. This verifies syntax only; it does not certify the workflow consolidation.

Current PR branch head after the correction: `c7a5f5b6e5eb2933ee387e991c62ff22f1793d2a`.

## Eighth tranche: remote migration provenance and E6 fail-closed correction

Live read-only evidence captured 2026-12-25:

- Supabase Staging project `higoadrzxnhzbbwhdbmh` is `ACTIVE_HEALTHY` (PostgreSQL 17.11).
- Staging branch `staging` contains 179 executable migration source files.
- Remote `supabase_migrations.schema_migrations` inventory contains 180 versions.
- Exact set comparison: 179 versions are shared; there are **zero source-only versions** and one **remote-only version `20261222144721`**.
- The remote-only version is not an unexplained unknown: its exact source file `20261222144721_dlc_hq_shared_daily_sku_capacity.sql` is present in PR #473 (`fix/staging-replay-manifest-contract-20261223`). Do not run `migration repair`; restore source provenance by integrating the reviewed PR chain.

### Migration dependency chain and content identity

| PR | Base | Migration effect | Required handling |
|---:|---|---|---|
| #473 | `staging` | Restores the already-applied `20261222144721` source and introduces payment lifecycle migration `20261223160000` | First in dependency chain; verify applied migration source exactly corresponds to the deployed version before merge. |
| #474 | #473 branch | Revises the same `20261223160000` migration blob from 545 to 867 lines (blob SHA `bf1b3b5b...` → `bd81e5a8...`) and extends payment/finance semantics | This is a sequential source evolution, not a second migration version. Use #474's final content before the version is ever applied. Preserve customer-advance accounting and deferred fulfillment recognition logic. |
| #478 | #474 branch | Adds `20261224120000_reseller_delivery_pod_branch_revenue_recognition.sql` | Third migration source; keep POD/fulfillment recognition fail-closed until trusted evidence is proven. |
| #480 | `staging` | Updates migration reconciliation workflow/contracts to expect 182 source files | Integrate after #473 → #474 → #478; reconcile its overlapping workflow edits with #481 rather than merging either blindly. |

After the #473 → #474 → #478 source chain is integrated, expected source inventory is 182 versions. Against the currently observed remote history (180 applied), the expected pre-apply state is exactly two local-only pending versions: `20261223160000` and `20261224120000`, with zero remote-only versions. This is a reconciled preflight state, **not permission to apply hosted migrations**.

### Master workflow correction committed

Commit `5266c598ac4ad120928ace7131332058d97ba7fc` changes the migration job to distinguish source/history reconciliation from E6 readiness. It accepts only either (a) 182 applied, zero pending, zero remote-only; or (b) the exact expected pre-apply state of 180 applied, the two named pending versions, and zero remote-only. Any other set/count fails closed.

Commit `07134791260de6678f6e3e0802afbab68de847cc` makes the acceptance summary report the second state as **BLOCKED** for E6 with reason `hosted_migrations_pending_operator_approval`, rather than incorrectly marking it PASS or FAIL.

Commit `2de7b8e1ba789fc03079508279533500f1c11148` adds a regression test for that BLOCKED state. Commit `73d0d428fcf1e5a10961fe03290d20baf5e84eb9` updates the workflow contract to assert the 182/180/2/0 preflight contract and E6 output gate.

Authenticated E6 now requires both migration job success and `needs.migration-reconciliation.outputs.e6_ready == 'true'`. Therefore a successful read-only preflight with two pending migrations cannot accidentally authorize E6.

### Security findings remain open

Latest Supabase Security Advisor results:
- `public.branch_product_daily_capacity_policy`: RLS enabled with no policies (INFO).
- `public.pos_resolve_tenant_account_type(uuid)`: callable by `authenticated` as SECURITY DEFINER (WARN).
- Supabase Auth leaked-password protection disabled (WARN).

No database policy/function/Auth setting was mutated in this tranche. These require reviewed code/migration changes and their own acceptance tests; do not conceal them by changing advisor thresholds.

### Exact-head validation state

At SHA `73d0d428fcf1e5a10961fe03290d20baf5e84eb9`, PR #481 remains Draft and its exact-head checks were queued/in progress at the time of capture. `provision-qa-finance-controller` was skipped on the PR event and is not authenticated E6 evidence. No P01–P15 Staging run, read-only remote reconciliation workflow run, authenticated E6, or backup/restore preflight has been completed by this tranche.

No hosted migration apply/repair, database DDL, business transaction, QA identity provisioning, Production change, PR merge/closure, or legacy workflow deletion was performed.

### First child workflow safely inlined and retired

Commit `7e645ef4eb66d78e82d6abb8a4132534c0624307` inlines the HR onboarding → POS/KDS/Inventory/Finance E6 job into `dlice-master-staging-acceptance.yml` rather than calling a reusable child workflow.

Commit `7fa79dd74e10d94cfd9ffb7456df3cd1c0269008` updates the contract test to require zero reusable child workflow references and to assert preservation of the candidate-branch commit markers, HR onboarding runner, POS/KDS E6 runner, and migration readiness gate. The contract-tests check on that exact SHA completed successfully.

Commit `2f46aeba7681a0bc185f13c22a638a9a646a9201` deletes `.github/workflows/staging-hr-onboarding-e2e.yml` only after the equivalent job and candidate push lane were inlined.

Commit `661e0d589ff1cdf8246f785fedf2b080390b49ad` removes the test's dependency on the deleted child YAML and asserts the inlined confirmation, protected Staging environment, 30-minute timeout, and both sanitized evidence artifacts.

Live workflow inventory after this deletion: **32 YAML files on the PR branch** (previously 33), including the standalone master entrypoint. Staging branch remains at 32 until this PR is integrated. The one-workflow exit audit remains intentionally BLOCKED because 31 other workflow files still need safe inlining or conversion.

The candidate push lane remains restricted to `chore/staging-role-account-identifiers`, the HR/POS E6 paths, and both explicit commit-message markers. The Staging dispatch lane additionally requires the quality, mutation-policy, P01–P15, migration, and `e6_ready=true` gates.

Exact-head checks for `661e0d589ff1cdf8246f785fedf2b080390b49ad` were queued when captured; no PASS claim is made for that SHA yet.


## Live implementation addendum — 2026-12-26

### Workflow consolidation and migration source port

At candidate head `f3afc5ac5ce8647a8a4a5adbd9e51151e52e4b9c` (subsequent test-contract correction is being validated), the PR branch now contains exactly **one** workflow YAML: `.github/workflows/dlice-master-staging-acceptance.yml`. The 32 legacy workflow entrypoints have been removed from this candidate branch only after their jobs/path filters were inlined or converted into repository composite actions. The target Staging branch still has 32 workflow YAMLs until PR #481 is reviewed and integrated; no claim is made that Staging itself is already at one workflow.

Three canonical migration files were ported from the final #478 dependency-chain head into the master candidate. Git blob identities were compared and match exactly:

| Migration version | Final source blob SHA | Staging applied state |
|---|---|---|
| `20261222144721` DLC-HQ shared daily SKU capacity | `cd0b55be2fe7554b5206f57d12111b7404bcbcf3` | Applied |
| `20261223160000` reseller payment lifecycle / settlement / Finance | `bd81e5a8b34e76c90b207e5dcab3ef22b7e77534` | Pending |
| `20261224120000` reseller POD / branch revenue recognition | `d3463e17ccb76f14b3d1b8fa5b0cdb9ce8611805` | Pending |

Live read-only comparison after the port:
- Candidate source files: **182**; unique source versions: **182**.
- Supabase Staging applied versions: **180**.
- Candidate source-only pending versions: exactly `20261223160000` and `20261224120000`.
- Hosted-only versions: **0**.
- Duplicate source versions: **0**.

This is the expected pre-apply reconciliation state. It does not authorize migration apply/repair. E6 remains BLOCKED while the two hosted migrations are pending; the migration gate must report that state distinctly from an unexpected failure.

### Exact-head workflow execution evidence

Run `51938047426` at head `4b2a68d1fdc7cb543295826f38840dc294de72c1` completed the disposable backup/restore rehearsal and 150-branch concurrency preflight successfully, each with an uploaded evidence artifact. The run's static suite failed because `tests/contracts/branch-checklist-audit-contract.test.mjs` still attempted to read the retired `disposable-migration-replay.yml` path. That contract was corrected to assert the inlined master job and its repository-owned replay script.

The follow-up run at `ca507086cafe61d7577d874bc402f294583463c9` exposed a too-specific assertion on the replay job's display name. The test was corrected again to match the actual master job ID/name and script path. A fresh PR merge-queue validation was started for the subsequent candidate; its result is pending and is not yet a PASS claim.

### Remaining release and portfolio gates

- Open Issues: 18 (#322–#339), target met.
- Open PRs: 45, target 18 not met. No duplicate PR was closed and no unique implementation was discarded.
- Candidate branch workflow YAMLs: 1, target met on this branch only.
- Staging workflow YAMLs: 32, target not met until candidate integration.
- P01–P15, hosted read-only migration workflow, authenticated E6, and final E6 reconciliation have not been executed on Staging from this candidate SHA. PR-triggered runs correctly skip protected Staging-only jobs.
- Supabase Security Advisor still reports three open findings: leaked-password protection disabled; authenticated EXECUTE on public SECURITY DEFINER `pos_resolve_tenant_account_type(uuid)`; and RLS enabled without policy on `branch_product_daily_capacity_policy`.
- Production remains untouched. No hosted migration apply/repair, Staging DDL, business payload, QA identity provisioning, or release-gate opening was performed.


## Live verification addendum — 2026-12-26 (exact-head recheck)

Candidate PR: #481  
Candidate branch: `chore/staging-master-acceptance-orchestrator`  
Validated candidate SHA: `971f0f12386da471e4c9182247583db4944147af`

### Operating-set counts
- Canonical open Issues: **18** (#322–#339), verified by a fresh GitHub issue search.
- Open PRs: **42**, verified after PR #479 was closed as superseded by #481. The target of 18 canonical domain PRs is **not yet met**.
- Workflow YAML inventory: **1** on the #481 candidate branch, verified by the workflow-consolidation audit; **32** remain on the Staging branch until #481 is reviewed and integrated.
- #481 remains Draft/open. The branch has not been merged into Staging.

### Exact-head PR-event evidence
PR-event run #51946146258 on the exact SHA above completed successfully:
- Static quality suite: PASS.
- Master acceptance summary regression tests: 24/24 PASS.
- Full disposable local Supabase migration replay: PASS.
- PostgreSQL 17 disposable dump/restore rehearsal: PASS.
- 150-branch tenant-scoped concurrency preflight: PASS.
- Staging mutation-policy audit: PASS.
- One-workflow consolidation audit: PASS.

The separate push-event run on the same SHA did not execute protected/disposable jobs because its event filters skipped them; it is not used as evidence for the PASS claims above.

### Hosted Staging reconciliation and protected gates
- Source migration inventory on the candidate: **182 unique versions**.
- Hosted Staging migration ledger: **180 applied**.
- Pending hosted versions: `20261223160000` and `20261224120000`.
- Remote-only versions: **0**.
- This is the exact expected pre-apply state, not 182/182. No hosted migration apply/repair or DDL was executed.
- Protected P01–P15, hosted read-only migration reconciliation workflow, browser/public P0/CORS checks, Staging Cashier access verification, and authenticated E6 were not executed by the PR event. They remain **BLOCKED / NOT RUN**, not PASS.
- Tenant/public release flags remain false. No business payloads, QA identity provisioning, or Production changes were performed.

### Superseded source PR disposition
PR #479 was closed as superseded by #481 after:
- `tests/runtime/dlice-cross-module-negative-acceptance.mjs` was verified byte-identical between source and target branches (blob SHA `e3deb3decffb8069f0350685ed38428098639841`);
- `tests/contracts/tenant-runtime-probe-contract.test.mjs` was ported and adapted to assert the consolidated master workflow and BLOCKED semantics;
- the exact-head PR-event run passed the contract suite.

This closes only the verified superseded source PR. It does not transfer P01–P15 evidence to the candidate SHA or certify hosted Staging.

### Remaining portfolio work
The 42 remaining open PRs still require per-commit/per-file/per-hunk provenance, migration blob identity and dependency DAG, test coverage mapping, workflow trigger/security parity, and assignment to one accountable PR for each issue #322–#339. No further source PR is authorized for closure based solely on title or path overlap. The 18-PR target remains open until that reconciliation is complete.
