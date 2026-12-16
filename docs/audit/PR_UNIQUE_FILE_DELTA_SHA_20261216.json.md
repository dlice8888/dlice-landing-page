# Exact file-level PR delta ledger — 34 open PRs vs Staging

Baseline Staging commit: `2f884582d8c7825cbfbec937642c551e1596d86b`. Each record is computed by comparing the Git blob SHA at the current PR head with the blob SHA at the baseline Staging tree for every path in the fully paginated 51-PR file manifest. This removes merge-base noise from old/diverged branches. A path with the same blob SHA as Staging is not a unique delta. Migration duplicate SHA groups are computed across all candidate PR deltas after all batches are collected.

```json
[]
```
