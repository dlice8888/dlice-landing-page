# Atomic customer payment-proof submission

## Operational rule
Customer proof upload must persist the payment attempt, reservation hold, order payment state, status history and audit event in one database transaction. A retry with the same upload request UUID returns the original result; a different upload cannot overwrite proof already under review.

## Implementation
- Validate file size, MIME signature, receipt version, payment method and upload request UUID in the Edge Function.
- Upload the private object to Storage, then call the service-role-only RPC `submit_customer_payment_proof_atomic`.
- The RPC locks the order and reservations in a deterministic order, validates amount/method/instruction snapshot and reservation expiry, and writes payment/reservation/order/history/audit rows atomically.
- On RPC rejection/error, remove the newly uploaded object. On idempotent replay, remove the duplicate object and return the original committed state.
- A bounded best-effort cleanup removes only objects older than one hour that are not referenced by payment_records.
- The browser retains one upload request UUID on the active order until a successful response.
- The legacy declare-payment action becomes read-only and verifies that proof/payment/reservation state is already consistent.

## Known limit
Storage upload and PostgreSQL cannot share one transaction. A process crash after Storage upload but before the RPC may leave an orphan object. Cleanup is bounded and best-effort on subsequent successful uploads; a scheduled global orphan sweeper remains a separate acceptance item.

## Validation
- 19 pgTAP assertions cover successful proof submission, idempotent replay, overwrite denial, amount/method mismatch, expired reservation, state version, history/audit, and ACL.
- Node contract verifies the Edge Function uses the atomic RPC and browser request UUID.
- Browser network response-drop/concurrency and full customer payment/settlement E6 remain required.
- Production remains audit-only.
