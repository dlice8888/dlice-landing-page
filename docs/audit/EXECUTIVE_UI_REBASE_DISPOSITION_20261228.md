# Executive workspace rebase disposition — 2026-12-28

## Source lineage

- Original Domain 01 PR #373 UI source head: `e011b66094eb9d4f625ed0dd3f85de0ee0196e9c`.
- Rebase target: current Staging SHA `630bc8789696f5423fb71ed0e53557a4319e49fc`.
- The original full ERP shell is not copied over the current Staging `erp.html`; doing so would remove the operational preview fixture selector and newer jobdesk workspace behavior.

## Features transferred into the current shell

- Branch-scoped Task Inbox and Order Notification Center are added as panels in the existing Executive workspace.
- The Edge API exposes read-only `erp-list-branch-tasks` and `erp-list-order-notifications` actions. Both use the existing permission gate and `branchIdsForActor()` scope, reject an out-of-scope requested branch, and have no insert/update/delete path.
- Executive Approval Center policy seeding is covered by the expanded contract; current Staging already contains the default-policy seed migration and unified executive approval view, so a duplicate approval-center page is not added.
- Cash reconciliation close-gate positive-path pgTAP coverage is expanded from 24 to 28 assertions.
- Integration UI redaction assertions verify that only a saved-config indicator is rendered; raw secret references/config JSON are not rendered.
- Auth action inventory is 296 after adding the two read-only actions and retaining the prior split-tender retirement.

## Features retained as a future UI enhancement, not silently discarded

The original PR #373 shell also contains global search, navigation favorites/recent shortcuts and sidebar collapse. These are not copied wholesale because the original shell predates the current preview selector and would overwrite newer workspace and security behavior. Their exact source remains identifiable by the original PR #373 head SHA above. They are not part of the current accepted UI; an additive implementation must preserve the preview fixture flow and must be tested before claiming them complete.

## Acceptance boundary

No login/auth workflow is re-enabled. Preview fixture selection remains in the current Staging shell. New task and notification APIs are read-only and branch-scoped. P01–P15 and authenticated E6 remain separate protected gates; no hosted mutation or Production change is performed by this Domain 01 rebase.
