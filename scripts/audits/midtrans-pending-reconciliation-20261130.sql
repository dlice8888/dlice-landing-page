-- D'Lice staging Midtrans legacy reconciliation (read-only).
-- Scope: QA transactions created 2026-11-29 UTC through 2026-11-30 UTC.
-- Run with: psql -X -v ON_ERROR_STOP=1 "$STAGING_DATABASE_URL" -f scripts/audits/midtrans-pending-reconciliation-20261130.sql
-- This script never calls Midtrans, creates payment requests, or mutates database rows.
-- It only reports local intent/sale/event/tender/receipt evidence. A missing event is
-- NOT proof that Midtrans never created a transaction; classify it as unverified.

BEGIN TRANSACTION READ ONLY;

-- 1) Provider intents in the QA window, including the 18 unresolved pending intents.
WITH event_counts AS (
  SELECT payment_intent_id,
         count(*) AS event_count,
         count(*) FILTER (WHERE signature_verified) AS signature_verified_event_count,
         count(*) FILTER (WHERE applied) AS applied_event_count
  FROM public.pos_provider_events
  GROUP BY payment_intent_id
),
tender_counts AS (
  SELECT sale_id, count(*) AS tender_count,
         coalesce(sum(amount_idr), 0) AS tender_amount_idr
  FROM public.pos_sale_tenders
  GROUP BY sale_id
),
receipt_counts AS (
  SELECT sale_id, count(*) AS receipt_count
  FROM public.pos_sale_receipts
  GROUP BY sale_id
)
SELECT
  pi.provider_order_id AS order_id,
  pi.id AS payment_intent_id,
  pi.sale_id,
  s.transaction_code,
  pi.provider_id,
  pi.amount_idr AS expected_amount_idr,
  pi.currency,
  pi.status AS intent_status,
  s.payment_status AS sale_payment_status,
  pi.created_at AS intent_created_at,
  pi.updated_at AS intent_updated_at,
  (pi.snap_token IS NOT NULL) AS has_snap_token,
  (pi.redirect_url IS NOT NULL) AS has_redirect_url,
  coalesce(ec.event_count, 0) AS provider_event_count,
  coalesce(ec.signature_verified_event_count, 0) AS signature_verified_event_count,
  coalesce(ec.applied_event_count, 0) AS applied_event_count,
  coalesce(tc.tender_count, 0) AS tender_count,
  coalesce(tc.tender_amount_idr, 0) AS tender_amount_idr,
  coalesce(rc.receipt_count, 0) AS receipt_count,
  CASE
    WHEN pi.status = 'paid'
      AND s.payment_status = 'paid'
      AND coalesce(ec.signature_verified_event_count, 0) > 0
      AND coalesce(tc.tender_amount_idr, 0) = pi.amount_idr
      THEN 'LOCAL_PAYMENT_EVIDENCE_RECONCILED'
    WHEN pi.status = 'pending' AND pi.snap_token IS NOT NULL
      THEN 'UNVERIFIED_EXTERNAL_STATUS_SNAP_METADATA_PRESENT'
    WHEN pi.status = 'pending' AND pi.snap_token IS NULL
      THEN 'UNVERIFIED_EXTERNAL_STATUS_NO_SNAP_METADATA'
    ELSE 'REQUIRES_MANUAL_REVIEW'
  END AS reconciliation_disposition
FROM public.pos_payment_intents pi
JOIN public.pos_sales s ON s.id = pi.sale_id
LEFT JOIN event_counts ec ON ec.payment_intent_id = pi.id
LEFT JOIN tender_counts tc ON tc.sale_id = pi.sale_id
LEFT JOIN receipt_counts rc ON rc.sale_id = pi.sale_id
WHERE pi.provider_id = 'midtrans'
  AND pi.created_at >= timestamptz '2026-11-29 00:00:00+00'
  AND pi.created_at <  timestamptz '2026-12-01 00:00:00+00'
ORDER BY pi.created_at, pi.provider_order_id;

-- 2) Orphan Midtrans sales in the same window: no payment intent exists.
-- These need QA/bank evidence; do not infer a provider order ID or cancel them.
SELECT
  s.id AS sale_id,
  s.transaction_code,
  s.branch_id,
  s.total_idr,
  s.payment_method,
  s.payment_status,
  s.created_at,
  (SELECT count(*) FROM public.pos_provider_events pe
    WHERE pe.sale_id = s.id) AS provider_event_count,
  (SELECT count(*) FROM public.pos_sale_tenders t
    WHERE t.sale_id = s.id) AS tender_count,
  (SELECT coalesce(sum(t.amount_idr), 0) FROM public.pos_sale_tenders t
    WHERE t.sale_id = s.id) AS tender_amount_idr,
  (SELECT count(*) FROM public.pos_sale_receipts r
    WHERE r.sale_id = s.id) AS receipt_count,
  'ORPHAN_SALE_REQUIRES_QA_BANK_EVIDENCE'::text AS reconciliation_disposition
FROM public.pos_sales s
WHERE s.payment_method = 'midtrans'
  AND s.payment_status = 'pending'
  AND s.created_at >= timestamptz '2026-11-29 00:00:00+00'
  AND s.created_at <  timestamptz '2026-12-01 00:00:00+00'
  AND NOT EXISTS (
    SELECT 1 FROM public.pos_payment_intents pi WHERE pi.sale_id = s.id
  )
ORDER BY s.created_at, s.transaction_code;

-- 3) Compact totals for a quick completeness check.
SELECT
  count(*) AS pending_midtrans_intents,
  coalesce(sum(pi.amount_idr), 0) AS pending_intent_amount_idr,
  count(*) FILTER (WHERE pi.snap_token IS NOT NULL) AS intents_with_snap_token,
  count(*) FILTER (WHERE pi.snap_token IS NULL) AS intents_without_snap_token,
  count(*) FILTER (
    WHERE NOT EXISTS (
      SELECT 1 FROM public.pos_provider_events pe
      WHERE pe.payment_intent_id = pi.id
    )
  ) AS intents_without_provider_events
FROM public.pos_payment_intents pi
WHERE pi.provider_id = 'midtrans'
  AND pi.status = 'pending'
  AND pi.created_at >= timestamptz '2026-11-29 00:00:00+00'
  AND pi.created_at <  timestamptz '2026-12-01 00:00:00+00';

ROLLBACK;
