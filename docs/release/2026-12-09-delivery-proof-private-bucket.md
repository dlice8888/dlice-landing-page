# Delivery proof private bucket

## Scope

Provision the private Supabase Storage bucket required by the existing
`erp-upload-delivery-proof` Edge Function action.

- Bucket: `delivery-proof`
- Visibility: private
- Maximum object size: 5 MiB
- MIME allowlist: JPEG, PNG, WebP
- Object path: tenant / branch / dispatch / random object ID
- Upload authority: authenticated `dlice-orders` handler using the service-role
  Storage client, after `branchAccess(dispatch.branch_id)` succeeds.
- Evidence metadata: `delivery_storage_evidence`, service-role-only.
- Audit: `admin_audit_logs` event after successful object and evidence writes.

No client Storage policies are added. Direct anon/authenticated object access
remains denied by Storage RLS; private proof retrieval must use the approved
server-side signed-URL path.

## Verification

- Disposable migration replay must apply
  `20261208150000_delivery_proof_private_bucket.sql`.
- pgTAP verifies bucket existence, private visibility, five MiB limit, and
  JPEG/PNG/WebP allowlist.
- Node contract verifies the bucket identifier and MIME allowlist match the
  deployed Edge Function source.
- Staging acceptance must upload a proof through the authenticated UI/API,
  verify metadata + audit event, verify the object is private, and confirm
  unauthorized branch access is denied.

## Rollout and recovery

This migration creates or converges the bucket configuration only. It does not
write business transactions or alter existing objects. Do not apply it to
staging until exact-head CI, independent review, and the approved staging
migration window are complete.

Do not drop the bucket as an automatic rollback. If rollout must be reversed,
disable the upload action through a reviewed code rollback and preserve any
existing evidence objects and metadata for audit. Bucket deletion requires a
separate retention review and explicit approval.
