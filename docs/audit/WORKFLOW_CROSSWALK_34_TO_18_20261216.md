# Workflow CI crosswalk — 34 current Staging workflows → 18 business domains

Snapshot branch: `staging`; source HEAD before this inventory: `2bf0e3a09fceb9d2e09911caab6f49e8387e5026`. Goal: consolidate ownership without losing trigger semantics, required check names, permissions, environments, secrets, concurrency, reusable-workflow contracts or mutation interlocks. This is an evidence inventory, not permission to delete workflows.

## Consolidation policy

- Keep one canonical business-domain workflow owner per each of the 18 business domains.
- Shared quality, migration replay, security and E6 workflows may be invoked by domain workflows as reusable jobs, but must not silently disappear.
- Preserve the current check/job IDs until branch protection and all PR callers have been migrated and verified.
- Do not combine manual destructive or authenticated E6 workflows into automatic push/PR execution.
- Current Staging workflow count is 34; target 18 has not been achieved.

## Workflow evidence

## `.github/workflows/150-branch-concurrency.yml`

- Domain owner: Shared Quality / scale test
- Purpose: Shared test; preserve exact 150-branch concurrency probe
- Workflow name: `Free 150-branch PostgreSQL concurrency probe`
- Job IDs: `branch-concurrency`
- Reusable workflow calls: uses: ./.github/workflows/reusable-postgres-qa-script.yml

```yaml
name: Free 150-branch PostgreSQL concurrency probe
on:
  push:
    branches:
      - "qa/150-branch-concurrency-20261125"
  pull_request:
    paths:
      - "scripts/qa/150-branch-concurrency.sh"
      - ".github/workflows/150-branch-concurrency.yml"
      - "docs/implementation/150_BRANCH_CONCURRENCY_DRILL.md"
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: 150-branch-concurrency-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: true

```

## `.github/workflows/branch-operations-disposable-replay.yml`

- Domain owner: Branch Operations
- Purpose: Branch Ops domain test; no Branch Operations owner PR yet
- Workflow name: `Branch Operations disposable migration replay`
- Job IDs: `disposable-replay`
- Reusable workflow calls: none

```yaml
name: Branch Operations disposable migration replay

on:
  pull_request:
    paths:
      - "docs/implementation/sql/BRANCH_OPERATIONS_CONCRETE_PERSISTENCE_DRAFT.sql"
      - "supabase/migrations/20261128030033_20261128024514_branch_operations_persistence.sql"
      - "supabase/tests/branch_operations.test.sql"
      - "scripts/prepare-branch-operations-migration.sh"
      - ".github/workflows/branch-operations-disposable-replay.yml"
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: fnb-os-disposable-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: false

```

## `.github/workflows/crm-disposable-db.yml`

- Domain owner: CRM & Loyalty
- Purpose: CRM domain replay; no CRM owner PR yet
- Workflow name: `Free CRM disposable database replay`
- Job IDs: `replay-and-security`
- Reusable workflow calls: none

```yaml
name: Free CRM disposable database replay
on:
  # Run CRM disposable replay on every candidate branch that changes database sources.
  push:
    branches: ["**"]
    paths:
      - "supabase/**"
      - "tests/fixtures/canonical-tenant-replay.sql"
      - ".github/workflows/crm-disposable-db.yml"
  pull_request:
    paths:
      - "supabase/**"
      - "docs/implementation/sql/CRM_LOYALTY_SCHEMA_DRAFT.sql"
      - "docs/implementation/sql/CRM_FINANCIAL_CLOSE_REVIEW_EXTENSION_DRAFT.sql"
      - "docs/implementation/sql/CRM_LOYALTY_ADAPTERS_EXTENSION_DRAFT.sql"
      - "docs/implementation/sql/CRM_LOYALTY_EXPIRY_EXTENSION_DRAFT.sql"
      - "docs/implementation/sql/CRM_LOYALTY_PGTAP_DRAFT.sql"
      - ".github/workflows/crm-disposable-db.yml"
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: crm-disposable-db-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: false

```

## `.github/workflows/disposable-backup-restore-drill.yml`

- Domain owner: Quality / Compliance / Security
- Purpose: Shared recovery/backup governance test
- Workflow name: `Free disposable backup restore drill`
- Job IDs: `backup-restore`
- Reusable workflow calls: uses: ./.github/workflows/reusable-postgres-qa-script.yml

```yaml
name: Free disposable backup restore drill
on:
  push:
    branches:
      - "qa/backup-restore-drill-20261125"
  pull_request:
    paths:
      - "scripts/qa/backup-restore-drill.sh"
      - ".github/workflows/disposable-backup-restore-drill.yml"
      - "docs/implementation/BACKUP_RESTORE_DRILL.md"
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: backup-restore-drill-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: true

```

## `.github/workflows/disposable-migration-replay.yml`

- Domain owner: Quality / Migration Governance
- Purpose: Shared disposable full migration replay
- Workflow name: `Disposable local Supabase migration replay`
- Job IDs: `migration-replay`
- Reusable workflow calls: none

```yaml
name: Disposable local Supabase migration replay
on:
  # Manual dispatch is safe: this workflow uses only an isolated local Supabase stack.
  workflow_dispatch:
  pull_request:
    branches: [staging]
    paths:
      - "supabase/migrations/**"
      - "supabase/tests/**"
      - "supabase/functions/**"
      - "scripts/qa/pos-cash-concurrency.sh"
      - "scripts/qa/pos-cash-forward-fix-replay.sh"
      - "scripts/qa/pos-tenant-bom-consumption.sh"
      - "tests/runtime/dlice-orders-procurement-tenant-isolation.mjs"
      - "tests/runtime/procurement-supplier-invoice-intake-local.mjs"
      - "tests/fixtures/canonical-tenant-replay.sql"
      - ".github/workflows/disposable-migration-replay.yml"
  # Replay candidate migrations on every branch push; this uses only a disposable local database.
  push:
    branches: ["**"]
    paths:
      - "supabase/migrations/**"
      - "supabase/tests/**"
      - "supabase/functions/**"
      - "scripts/qa/pos-cash-concurrency.sh"
      - "scripts/qa/pos-tenant-bom-consumption.sh"
      - "tests/runtime/dlice-orders-procurement-tenant-isolation.mjs"
      - "tests/runtime/procurement-supplier-invoice-intake-local.mjs"
      - "tests/fixtures/canonical-tenant-replay.sql"
      - ".github/workflows/disposable-migration-replay.yml"

permissions:
  contents: read

concurrency:
  group: disposable-migration-replay-${{ github.ref }}
  cancel-in-progress: true

```


## `.github/workflows/feature-acceptance-midtrans.yml`

- Domain owner: Integrations & Automation / POS
- Purpose: Shared Feature and Midtrans contract validation
- Workflow name: `Feature acceptance and Midtrans contracts`
- Job IDs: `reusable-feature-evidence`, `feature-evidence-acceptance`, `reusable-midtrans-provider`, `midtrans-provider-contracts`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml, uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Feature acceptance and Midtrans contracts
on:
  pull_request:
  push:
    branches:
      - staging
      - main
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: feature-acceptance-midtrans-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

## `.github/workflows/internal-table-deny-policy-contract.yml`

- Domain owner: Admin & Access Control
- Purpose: Server-only table deny-policy contract
- Workflow name: `Server-only table deny-policy contract`
- Job IDs: `reusable-contract`, `contract`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Server-only table deny-policy contract

on:
  push:
    branches: [staging]
    paths:
      - "tests/staging/internal-table-deny-policy-contract.mjs"
      - "supabase/migrations/20261027112330_explicit_deny_policies_server_only_tables.sql"
      - ".github/workflows/internal-table-deny-policy-contract.yml"
  pull_request:
    branches: [staging]
    paths:
      - "tests/staging/internal-table-deny-policy-contract.mjs"
      - "supabase/migrations/20261027112330_explicit_deny_policies_server_only_tables.sql"
      - ".github/workflows/internal-table-deny-policy-contract.yml"

permissions:
  contents: read

```

## `.github/workflows/procurement-receiving-contract.yml`

- Domain owner: Procurement & Supplier
- Purpose: Receiving and Inventory v2 posting contracts
- Workflow name: `Procurement receiving contract`
- Job IDs: `reusable-contract`, `contract`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Procurement receiving contract
on:
  pull_request:
    branches: [staging]
    paths:
      - supabase/functions/dlice-orders/index.ts
      - erp.html
      - tests/contracts/procurement-receiving-contract.mjs
      - .github/workflows/procurement-receiving-contract.yml
  push:
    branches: [staging]
    paths:
      - supabase/functions/dlice-orders/index.ts
      - erp.html
      - tests/contracts/procurement-receiving-contract.mjs
      - .github/workflows/procurement-receiving-contract.yml
permissions:
  contents: read
concurrency:
  group: procurement-receiving-contract
  cancel-in-progress: false
```

## `.github/workflows/procurement-requisition-contract.yml`

- Domain owner: Procurement & Supplier
- Purpose: Tenant-scoped requisition contract
- Workflow name: `Procurement requisition contract`
- Job IDs: `reusable-contract`, `contract`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Procurement requisition contract

on:
  push:
    branches: [feat/staging-purchase-requisitions-20261023]
    paths:
      - "tests/staging/procurement-requisition-contract.mjs"
      - "tests/staging/procurement-receiving-positive.mjs"
      - "supabase/migrations/20261023160257_purchase_requisitions.sql"
      - "supabase/migrations/20261023160440_purchase_requisition_conversion_index.sql"
      - "supabase/functions/dlice-orders/index.ts"
      - "erp.html"
      - ".github/workflows/procurement-requisition-contract.yml"
  pull_request:
    branches: [staging]
    paths:
      - "tests/staging/procurement-requisition-contract.mjs"
      - "supabase/migrations/20261023160257_purchase_requisitions.sql"
      - "supabase/migrations/20261023160440_purchase_requisition_conversion_index.sql"
      - "supabase/functions/dlice-orders/index.ts"
      - "erp.html"
      - ".github/workflows/procurement-requisition-contract.yml"

permissions:
  contents: read

```

## `.github/workflows/quality-checks.yml`

- Domain owner: Quality / Compliance / Security
- Purpose: Repository-wide static, contract and security checks
- Workflow name: `Free quality checks`
- Job IDs: `static-checks`
- Reusable calls: none

```yaml
name: Free quality checks
on:
  push:
    branches:
      - "**"
  pull_request:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: quality-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

```


## `.github/workflows/reseller-e6-staging.yml`

- Domain owner: Order Management / Reseller
- Purpose: Manual reseller authenticated E6 journey
- Workflow name: `Reseller authenticated POS E6 staging`
- Job IDs: `authenticated-reseller-e6`
- Reusable calls: none

```yaml
name: Reseller authenticated POS E6 staging
on:
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Explicitly authorize the staging-only Reseller E6 E2E"
        required: true
        type: boolean
        default: false
permissions:
  contents: read
concurrency:
  group: reseller-e6-staging-${{ github.ref }}
  cancel-in-progress: true
```

## `.github/workflows/reusable-node-contract.yml`

- Domain owner: Shared Quality / CI
- Purpose: Reusable Node contract runner
- Workflow name: `Reusable Node contract job`
- Job IDs: `run-contract`
- Reusable calls: none

```yaml
name: Reusable Node contract job

on:
  workflow_call:
    inputs:
      check_name:
        description: Stable check name retained by the calling workflow job.
        required: true
        type: string
      test_command:
        description: Repository-owned Node command to execute.
        required: true
        type: string
      node_version:
        description: Node.js version used by the contract.
        required: false
        default: '22'
        type: string
      timeout_minutes:
        description: Maximum execution time for the contract job.
        required: false
        default: 10
        type: number
      persist_credentials:
        description: Whether checkout persists its token in the local git config.
        required: false
        default: true
        type: boolean
      staging_supabase_url:
        description: Optional staging Supabase URL for read-only runtime probes.
        required: false
        default: ''
        type: string
      staging_supabase_public_key:
        description: Optional Supabase publishable key for read-only runtime probes.
        required: false
        default: ''
        type: string
      checkout_ref:
        description: Exact caller commit to check out; defaults to the caller SHA.
        required: false
        default: ''
        type: string

permissions:
```

## `.github/workflows/reusable-postgres-qa-script.yml`

- Domain owner: Shared Quality / CI
- Purpose: Reusable Postgres/QA script runner
- Workflow name: `Reusable PostgreSQL QA script`
- Job IDs: `postgres-qa`
- Reusable calls: none

```yaml
name: Reusable PostgreSQL QA script

on:
  workflow_call:
    inputs:
      script_path:
        description: Repository-relative QA script path
        required: true
        type: string
      job_label:
        description: Human-readable QA drill label
        required: true
        type: string

permissions:
  contents: read

```

## `.github/workflows/staging-cashier-access-acceptance.yml`

- Domain owner: POS & Checkout / Admin
- Purpose: Cashier authorization acceptance
- Workflow name: `Staging Cashier Auth and POS-Only Access Verification`
- Job IDs: `cashier-access-verification`
- Reusable calls: none

```yaml
name: Staging Cashier Auth and POS-Only Access Verification

on:
  workflow_dispatch:
    inputs:
      confirm_staging_access_verification:
        description: "Confirm passwordless Auth sessions and read-only Cashier access probes against staging; no business data or assignments are changed"
        required: true
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: staging-pos-acceptance
  cancel-in-progress: false

```

## `.github/workflows/staging-cashier-pos-e6.yml`

- Domain owner: POS & Checkout
- Purpose: Authenticated cashier POS E6 acceptance
- Workflow name: `Staging Cashier POS E6 Acceptance`
- Job IDs: `cashier-pos-e6`
- Reusable calls: none

```yaml
name: Staging Cashier POS E6 Acceptance

on:
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Confirm existing-user Cashier assignment and QA POS/KDS/stock/cash mutations in staging only"
        required: true
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: staging-pos-acceptance
  cancel-in-progress: false

```


## `.github/workflows/staging-e6-fixture-cleanup.yml`

- Domain owner: Quality / E6 Governance
- Purpose: Manual-only cleanup; destructive Auth deletion hard-gated
- Workflow name: `Staging E6 Fixture Account Cleanup`
- Job IDs: `cleanup`
- Reusable calls: none

```yaml
name: Staging E6 Fixture Account Cleanup

on:
  workflow_dispatch:
    inputs:
      action:
        description: "dry_run menampilkan dampak; delete_accounts menghapus hanya jika semua FK RESTRICT sudah bersih"
        required: true
        type: choice
        options:
          - dry_run
          - delete_accounts
      confirmation:
        description: "Ketik DELETE-72-E6-STAGING hanya untuk delete_accounts"
        required: false
        type: string

permissions:
  contents: read

concurrency:
  group: staging-e6-fixture-cleanup
  cancel-in-progress: false

```

## `.github/workflows/staging-hr-onboarding-e2e.yml`

- Domain owner: HR & Workforce
- Purpose: Authenticated HR onboarding E2E
- Workflow name: `Staging HR Authenticated Onboarding E2E`
- Job IDs: `hr-onboarding-e2e`
- Reusable calls: none

```yaml
name: Staging HR Authenticated Onboarding E2E

on:
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Confirm creation of one persistent QA employee/Auth identity in the active branch assigned to STAGING_CASHIER"
        required: true
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: staging-hr-onboarding-e2e
  cancel-in-progress: false

```

## `.github/workflows/staging-kds-pos-stock-positive-e2e.yml`

- Domain owner: Kitchen / POS / Inventory
- Purpose: Manual positive production-to-Finished-Goods/POS journey
- Workflow name: `Staging KDS POS Stock and Offline Recovery E2E`
- Job IDs: `kds-pos-stock`
- Reusable calls: none

```yaml
name: Staging KDS POS Stock and Offline Recovery E2E
on:
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Confirm QA-only Cashier POS/KDS/stock and cash-drawer mutations in staging; cashier assignment acceptance must already pass"
        required: true
        type: boolean
        default: false
permissions:
  contents: read
concurrency:
  group: staging-pos-acceptance
  cancel-in-progress: false
```

## `.github/workflows/staging-kitchen-kds-contract.yml`

- Domain owner: Kitchen & Production
- Purpose: KDS offline and kitchen contracts
- Workflow name: `Staging Kitchen KDS Offline Contract Tests`
- Job IDs: `reusable-contract`, `kitchen-kds-offline-contract`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Staging Kitchen KDS Offline Contract Tests

on:
  pull_request:
    branches: [staging]
    paths:
      - 'supabase/migrations/**'
      - 'supabase/functions/dlice-orders/index.ts'
      - 'tests/contracts/kitchen-kds-offline-contract.test.mjs'
      - '.github/workflows/staging-kitchen-kds-contract.yml'
  push:
    branches: [staging]
    paths:
      - 'supabase/migrations/**'
      - 'supabase/functions/dlice-orders/index.ts'
      - 'tests/contracts/kitchen-kds-offline-contract.test.mjs'

permissions:
  contents: read

```

## `.github/workflows/staging-migration-history-repair.yml`

- Domain owner: Quality / Migration Governance
- Purpose: Manual migration-history repair workflow
- Workflow name: `Repair Staging Migration History`
- Job IDs: `repair`
- Reusable calls: none

```yaml
name: Repair Staging Migration History

on:
  workflow_dispatch:
    inputs:
      confirm_history_repair:
        description: "Confirm metadata-only retirement of five remote-only staging history entries"
        required: true
        default: false
        type: boolean

permissions:
  contents: read

concurrency:
  group: staging-migration-history-repair
  cancel-in-progress: false

```


## `.github/workflows/staging-mutation-policy-audit.yml`

- Domain owner: Quality / Compliance / Security
- Purpose: Read-only mutation-policy and release-gate audit
- Workflow name: `Staging Workflow Mutation Policy Audit`
- Job IDs: `policy-audit`
- Reusable calls: none

```yaml
name: Staging Workflow Mutation Policy Audit

on:
  workflow_dispatch:
  schedule:
    # Daily policy-only audit; this workflow never authenticates to staging or writes business data.
    - cron: "37 2 * * *"
  pull_request:
    branches:
      - staging
    paths:
      - ".github/workflows/staging-kds-pos-stock-positive-e2e.yml"
      - ".github/workflows/staging-procurement-positive-e2e.yml"
      - ".github/workflows/staging-tenant-isolation-acceptance.yml"
      - ".github/workflows/staging-mutation-policy-audit.yml"
  push:
    branches:
      - main
      - staging
    paths:
      - ".github/workflows/staging-kds-pos-stock-positive-e2e.yml"
      - ".github/workflows/staging-procurement-positive-e2e.yml"
      - ".github/workflows/staging-tenant-isolation-acceptance.yml"
      - ".github/workflows/staging-mutation-policy-audit.yml"

permissions:
  contents: read

concurrency:
  group: staging-workflow-mutation-policy-audit
  cancel-in-progress: true

```

## `.github/workflows/staging-owner-auth-repair.yml`

- Domain owner: Admin & Access Control
- Purpose: Manual Owner Auth repair; sensitive account mutation
- Workflow name: `Staging Owner Auth Admin repair`
- Job IDs: `repair-existing-owner`
- Reusable calls: none

```yaml
name: Staging Owner Auth Admin repair

on:
  workflow_dispatch:
    inputs:
      owner_user_id:
        description: UUID of the already-existing Owner verified in staging Auth Users
        required: true
        type: string
      confirm_staging_only:
        description: Confirm this run may update Auth metadata in D'Lice staging only
        required: true
        type: choice
        options:
          - "no"
          - "yes"

permissions:
  contents: read

```

## `.github/workflows/staging-p0-public.yml`

- Domain owner: Order Management / Public Checkout
- Purpose: Public route P0 acceptance; public routing remains gated
- Workflow name: `Staging public P0 HTTP checks`
- Job IDs: `public-p0`
- Reusable calls: none

```yaml
name: Staging public P0 HTTP checks

on:
  workflow_dispatch:
    inputs:
      preview_url:
        description: "Exact approved staging Preview origin; never production"
        required: true
        type: string
        default: "https://dlice-landing-page-git-staging-dlice8888-7332.vercel.app"
  push:
    branches:
      - staging
    paths:
      - .github/workflows/staging-p0-public.yml
      - tests/staging/p0-http-smoke.mjs

permissions:
  contents: read

concurrency:
  group: staging-public-p0-http
  cancel-in-progress: false

```

## `.github/workflows/staging-p0-smoke.yml`

- Domain owner: Shared Quality / Release
- Purpose: P0 smoke suite
- Workflow name: `Staging browser smoke`
- Job IDs: `browser-smoke`
- Reusable calls: none

```yaml
name: Staging browser smoke

on:
  workflow_dispatch:
    inputs:
      preview_url:
        description: "Exact Vercel Preview URL for this staging branch (never production)"
        required: true
        type: string
        default: "https://dlice-landing-page-git-staging-dlice8888-7332.vercel.app"
  push:
    branches:
      - staging
    paths:
      - .github/workflows/staging-p0-smoke.yml
      - erp.html
      - supabase/functions/dlice-orders/index.ts
      - scripts/staging-release-contract-tests.mjs
      - tests/staging/browser-smoke.mjs

permissions:
  contents: read

concurrency:
  group: staging-p0-smoke
  cancel-in-progress: true

```

## `.github/workflows/staging-pos-migration-version-reconciliation.yml`

- Domain owner: POS / Migration Governance
- Purpose: POS migration version/history reconciliation
- Workflow name: `Reconcile Staging POS Migration Version`
- Job IDs: `reconcile`
- Reusable calls: none

```yaml
name: Reconcile Staging POS Migration Version

on:
  workflow_dispatch:
    inputs:
      confirm_exact_history_reconciliation:
        description: "Confirm metadata-only reconciliation: revert generated version 20261211131231 and mark canonical source 20261129133000 applied"
        required: true
        default: false
        type: boolean

permissions:
  contents: read

concurrency:
  group: staging-pos-migration-version-reconciliation
  cancel-in-progress: false

```


## `.github/workflows/staging-pr308-readonly-tenant-acceptance.yml`

- Domain owner: SaaS Tenant Management / Procurement
- Purpose: Read-only tenant authorization acceptance
- Workflow name: `Staging PR308 Read-only Tenant Acceptance`
- Job IDs: `read-only-acceptance`
- Reusable calls: none

```yaml
name: Staging PR308 Read-only Tenant Acceptance

on:
  push:
    branches:
      - fix/procurement-platform-owner-scope-20261215

permissions:
  contents: read

concurrency:
  group: staging-pr308-readonly-tenant-acceptance
  cancel-in-progress: false

```

## `.github/workflows/staging-procurement-positive-e2e.yml`

- Domain owner: Procurement & Supplier
- Purpose: Manual positive procurement E2E
- Workflow name: `Staging procurement positive-path E2E`
- Job IDs: `purchase-to-stock`
- Reusable calls: none

```yaml
name: Staging procurement positive-path E2E
on:
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Confirm this writes QA-prefixed procurement records to the active branch assigned to STAGING_BRANCH_MANAGER in staging only"
        required: true
        type: boolean
        default: false
permissions:
  contents: read
concurrency:
  group: staging-procurement-positive-e2e
  cancel-in-progress: false
```

## `.github/workflows/staging-provision-it-identity.yml`

- Domain owner: Admin & Access Control / Test Fixtures
- Purpose: Manual test identity provisioning
- Workflow name: `Provision Staging IT Auth Identity`
- Job IDs: `provision`
- Reusable calls: none

```yaml
name: Provision Staging IT Auth Identity

on:
  workflow_dispatch:
    inputs:
      identity_email:
        description: "Unique email for the technical STAGING_IT identity"
        required: true
        type: string
      confirm_create_it_identity:
        description: "Confirm creation of an Auth-only identity in the staging Supabase project"
        required: true
        default: false
        type: boolean

permissions:
  contents: read

concurrency:
  group: staging-it-auth-identity-provisioning
  cancel-in-progress: false

```

## `.github/workflows/staging-qa-finance-controller-provisioning.yml`

- Domain owner: Finance & Accounting / Test Fixtures
- Purpose: QA Finance Controller provisioning gate
- Workflow name: `Staging QA Finance Controller Provisioning`
- Job IDs: `contract-tests`, `provision-qa-finance-controller`
- Reusable calls: none

```yaml
name: Staging QA Finance Controller Provisioning

on:
  pull_request:
    branches:
      - staging
  workflow_dispatch:
    inputs:
      confirm_qa_finance_controller_provisioning:
        description: "Confirm onboarding the existing QA Auth identity into D’Lice Standard / DLC-HQ as Finance Controller in Staging only"
        required: true
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: staging-qa-finance-controller-provisioning
  cancel-in-progress: false

```

## `.github/workflows/staging-reseller-sales-order-e2e.yml`

- Domain owner: Order Management / Reseller
- Purpose: Manual reseller sales-order E2E
- Workflow name: `Reseller sales-order authenticated staging E2E`
- Job IDs: `authenticated-reseller-order`
- Reusable calls: none

```yaml
name: Reseller sales-order authenticated staging E2E
on:
  push:
    branches: [staging]
    paths:
      - ".github/workflows/staging-reseller-sales-order-e2e.yml"
      - "scripts/qa/reseller-sales-order-staging.mjs"
  workflow_dispatch:
    inputs:
      confirm_staging_mutations:
        description: "Explicitly authorize one QA-only reseller sales order in staging"
        required: true
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: reseller-sales-order-staging-e2e
  cancel-in-progress: false

```


## `.github/workflows/staging-rest-deny-runtime.yml`

- Domain owner: Admin & Access Control
- Purpose: REST direct-client deny runtime
- Workflow name: `Staging REST direct-client deny runtime`
- Job IDs: `reusable-rest-deny`, `rest-deny`
- Reusable calls: uses: ./.github/workflows/reusable-node-contract.yml

```yaml
name: Staging REST direct-client deny runtime
on:
  pull_request:
    branches: [staging]
    paths:
      - "tests/staging/rest-deny-policy-runtime.mjs"
      - ".github/workflows/staging-rest-deny-runtime.yml"
      - "supabase/migrations/20261027112330_explicit_deny_policies_server_only_tables.sql"
  push:
    branches: [staging]
    paths:
      - "tests/staging/rest-deny-policy-runtime.mjs"
      - ".github/workflows/staging-rest-deny-runtime.yml"
      - "supabase/migrations/20261027112330_explicit_deny_policies_server_only_tables.sql"

permissions:
  contents: read

```

## `.github/workflows/staging-runtime-cors-probes.yml`

- Domain owner: Integrations & Automation / Security
- Purpose: Edge Function CORS origin probes
- Workflow name: `Staging runtime CORS probes`
- Job IDs: `cors-probes`
- Reusable calls: none

```yaml
name: Staging runtime CORS probes

on:
  push:
    branches: [staging]
    paths:
      - ".github/workflows/staging-runtime-cors-probes.yml"
      - "supabase/functions/dlice-orders/index.ts"
      - "tests/staging/procurement-requisition-contract.mjs"
      - "tests/staging/procurement-receiving-positive.mjs"
  pull_request:
    branches: [staging]
    paths:
      - ".github/workflows/staging-runtime-cors-probes.yml"
      - "supabase/functions/dlice-orders/index.ts"
      - "tests/staging/procurement-requisition-contract.mjs"
      - "tests/staging/procurement-receiving-positive.mjs"
  workflow_dispatch:

permissions:
  contents: read

```

## `.github/workflows/staging-tenant-isolation-acceptance.yml`

- Domain owner: SaaS Tenant Management
- Purpose: P01–P15 tenant/branch isolation probes
- Workflow name: `Staging Tenant Isolation Acceptance`
- Job IDs: `tenant-isolation`
- Reusable calls: none

```yaml
name: Staging Tenant Isolation Acceptance

# Manual, read-only acceptance can run against the deployed staging Edge Function from staging or this reviewed candidate branch.
on:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: staging-tenant-isolation-acceptance
  cancel-in-progress: false

```

## `.github/workflows/stock-transfer-tenant-boundary.yml`

- Domain owner: Inventory & Warehouse
- Purpose: Same-tenant / cross-tenant stock-transfer boundary
- Workflow name: `Stock transfer same-tenant boundary`
- Job IDs: `boundary-regression`
- Reusable calls: none

```yaml
name: Stock transfer same-tenant boundary

on:
  pull_request:
    branches: [staging]
    paths:
      - "supabase/functions/dlice-orders/index.ts"
      - "supabase/migrations/20261124121046_enforce_same_tenant_stock_transfers.sql"
      - "tests/sql/stock-transfer-tenant-boundary-20261120.sql"
      - "tests/contracts/stock-transfer-tenant-boundary.test.mjs"
      - ".github/workflows/stock-transfer-tenant-boundary.yml"
  push:
    branches: [staging]
    paths:
      - "supabase/functions/dlice-orders/index.ts"
      - "supabase/migrations/20261124121046_enforce_same_tenant_stock_transfers.sql"
      - "tests/sql/stock-transfer-tenant-boundary-20261120.sql"
      - "tests/contracts/stock-transfer-tenant-boundary.test.mjs"
      - ".github/workflows/stock-transfer-tenant-boundary.yml"

permissions:
  contents: read

concurrency:
  group: stock-transfer-same-tenant-boundary
  cancel-in-progress: false

```


## Live addendum — PR #341 exact-head CI mapping (16 Dec 2026)

PR #341 (Domain 11 Finance & Accounting, issue #332) changes no workflow YAML itself. Its required CI was executed through existing canonical workflows on exact head `1d026bbd20a8ee63463c90cc5e1d471af70c6206`:
- Feature acceptance and Midtrans contracts — run 49842026339 — SUCCESS.
- Staging QA Finance Controller Provisioning — run 49842026345 — contract-tests SUCCESS; protected `provision-qa-finance-controller` job SKIPPED in pull_request context (manual dispatch gate; not proof of provisioned account).
- Staging Kitchen KDS Offline Contract Tests — run 49842026273 — SUCCESS.
- Free quality checks — run 49842026284 — SUCCESS (95 steps).
- Disposable local Supabase migration replay — run 49842026370 — SUCCESS.
- Free CRM disposable database replay — run 49842026198 — SUCCESS.

The manual staging identity provisioning, P01–P09 authenticated runtime probes, and business E6 are not PR CI and remain unexecuted. No staging mutation was performed. This adds one Finance domain PR to the current inventory (35 open PRs), but does not add a new workflow YAML.


## Domain 15 owner port — PR #343 workflow mapping

PR #343 changes no workflow YAML. It must run the repository's existing quality checks, disposable full Supabase migration replay, and security/ACL contract suite on its own exact head. The source PRs #215 and #285 contain shared CI workflow changes, but these must not be duplicated into the owner port without separate workflow-level delta evidence. Any workflow dependency from those source PRs remains in the 18-domain workflow consolidation ledger.


## Current inventory refresh — 36 open PRs

The current GitHub open list is #343, #342, #181, #164, #246, #117, #217, #285, #284, #279, #225, #278, #216, #215, #71, #104, #123, #127, #146, #150, #160, #161, #162, #163, #167, #177, #221, #222, #238, #280, #306, #321, #287, #288, #111, #107. PR #342 is the canonical Finance owner candidate and PR #343 is the canonical Admin & Access Control owner candidate. Their source PRs (#215/#216/#278 for Finance; #215/#285 for Admin ACL) remain open until non-migration files, CI workflow dependencies, tests and any other unique deltas are fully dispositioned. No workflow YAML from a source PR is considered ported merely because a migration has been extracted. The exact-head CI for #342 passed its automated suite, but its manual QA identity job was skipped; #343's exact-head suite must be rerun after this crosswalk update.


### Owner-port CI refresh
- #342's earlier exact-head CI evidence is superseded after reverting the cross-domain audit files from its feature diff. Fresh quality, feature/Midtrans, KDS, disposable migration replay and CRM disposable replay are required on head `0b69484eb1f96145af6f61e66c553366ab654831`. QA Finance provisioning remains manual-only; its pull_request contract job passing does not prove an identity was provisioned.
- #343's prior run set is also superseded by the current audit-ledger commit. Run exact-head quality, feature/Midtrans, KDS, disposable migration replay and CRM disposable replay again on the final PR #343 SHA. No staging E6 workflow is treated as passed unless authenticated browser and DB evidence exists.


## Current 37-PR workflow snapshot — PR #344

Current open list: #344, #343, #342, #285, #215, #181, #164, #246, #117, #217, #284, #279, #225, #278, #216, #71, #104, #123, #127, #146, #150, #160, #161, #162, #163, #167, #177, #221, #222, #238, #280, #306, #321, #287, #288, #111, #107. PR #344 changes no workflow YAML. Exact-head CI on `ef227af88667fe7ee7744ee6127ef23411ab7f44` at snapshot:
- Runtime CORS probes: PASS.
- Kitchen KDS contracts: PASS.
- Procurement requisition and receiving contracts: PASS.
- Stock transfer same-tenant boundary: PASS.
- Feature acceptance/Midtrans: queued.
- Quality checks: in progress.
- Disposable full migration replay: pending/in progress.
- CRM disposable replay: pending/in progress.
- QA Finance workflow contract tests: PASS; protected provisioning job SKIPPED.

#344's source PR #284 workflow disposition: CRM disposable and staging runtime CORS workflow files are byte-identical to Staging. The disposable migration replay source change removes the Procurement invoice intake test from path triggers; Staging's more inclusive trigger is retained. The source workflow change is therefore not ported. No workflow YAML delta is claimed as accepted.
