# Master Staging migration inventory transition — 2026-12-28

Rebased on Staging SHA `630bc8789696f5423fb71ed0e53557a4319e49fc`.

## Recognized source/remote baselines

The master workflow now accepts only two audited exact Staging snapshots during the Domain 07 forward migration transition:

| Candidate source | Remote applied | Pending | Remote-only | Exact pending source-only versions |
|---:|---:|---:|---:|---|
| 184 | 180 | 4 | 0 | `20261129170000`, `20261223160000`, `20261224120000`, `20261227162100` |
| 185 | 180 | 5 | 0 | The same four plus `20261228120000` |

The 185-version candidate includes Domain 07's forward-only verified supplier-settlement evidence migration `20261228120000`. The redundant second ACL pin candidate `20261228190000` is archived outside `supabase/migrations/` and is explicitly excluded.

DLC-HQ shared daily SKU capacity `20261222144721` remains a canonical source migration and is already applied remotely; it is not part of either pending set. Finance reseller lifecycle #474 and Delivery/POD #478 remain preserved.

## Workflow behavior

- Source counts other than 184 or 185 are rejected as unsupported.
- The 184-version baseline can apply only its exact four pending versions.
- The 185-version baseline can apply only its exact five pending versions.
- Both require remote applied count 180, zero remote-only versions, zero missing required source versions, disposable replay PASS, PostgreSQL 17 backup/restore PASS, 150-branch concurrency PASS, and a remote dry-run containing only the exact selected pending set.
- Hosted apply remains a separate required input defaulting false.
- Read-only migration reconciliation remains independent from apply.
- P01–P15 remains read-only/manual; authenticated E6 remains gated on exact source/remote parity and its own mutation confirmation.

## Safety

This is workflow acceptance and documentation only. It does not run `supabase db push`, edit remote migration history, create transactions, mutate Auth identities, open release gates, or change Production. The five-version baseline remains pending until separate explicit Staging approval.
