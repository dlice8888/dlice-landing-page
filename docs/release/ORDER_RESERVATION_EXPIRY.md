# Online Order Reservation Expiry and Late-Payment Guard

## Behavior

- Unpaid online orders with active reservations past `expires_at` are processed in bounded batches (maximum 1,000 orders per invocation).
- The worker locks each order first, then its routing decision and reservation rows. This matches the order-first locking used by proof submission and cancellation.
- Reservations with a payment record in `pending_verification` are not expired. A proof already held for review remains reserved even after its original reservation deadline.
- For routed orders, the worker decrements branch-product reserved quantities and releases the branch capacity slot exactly once after no active or held reservation remains.
- Each expiry is recorded in order history and the administrative audit log.
- Expiry changes only reservation status. It does not invent an `expired` payment status or silently cancel the order.
- A payment can no longer be marked paid after the order is cancelled/completed, fulfillment is failed/cancelled/fulfilled, or an existing reservation set no longer has a `held_for_verification` reservation.

## Schedule and access

The migration installs `dlice-expire-online-order-reservations` on a one-minute `pg_cron` schedule. The worker is `SECURITY DEFINER`, uses an empty search path and schema-qualified references, and is executable only by `postgres` and `service_role`. Browser roles cannot invoke it.

## Validation

The disposable database test suite covers:
- stale unpaid reservation expiry;
- preservation of proof already under review;
- reservation history/audit evidence;
- separation of reservation, operational and payment statuses;
- rejection of late payment approval for cancelled orders;
- cron schedule installation and execution ACL.

Authenticated browser fault-injection and real Staging transaction reconciliation remain release gates. No production data is changed.
