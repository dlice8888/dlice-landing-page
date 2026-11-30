#!/usr/bin/env node
/**
 * Read-only Midtrans sandbox status lookup for the 18 unresolved D'Lice QA order IDs.
 *
 * Required environment variable: MIDTRANS_SERVER_KEY
 * Optional: MIDTRANS_EXPECTED_GROSS_AMOUNT=60000
 *
 * Safety:
 * - Fixed to the Midtrans SANDBOX status endpoint.
 * - GET only; never creates, cancels, expires, refunds, or mutates transactions.
 * - Sequential requests, no retries.
 * - Never prints the Server Key, Authorization header, signature_key, or raw response.
 * - A 404 means "not found at check time", not proof the transaction never existed.
 *
 * Run:
 *   MIDTRANS_SERVER_KEY="$STAGING_MIDTRANS_SERVER_KEY" \
 *     node scripts/audits/midtrans-status-check.mjs > midtrans-status-evidence.csv
 */

import { pathToFileURL } from "node:url";

export const ORDER_IDS = Object.freeze([
  "DLC-2693a73e36bf4248a5107fdc11df8478",
  "DLC-7561d83298944312b481cca27f3b52e5",
  "DLC-9273865698434d9a9d339e68f507e613",
  "DLC-353bc660a92e44fe9914a7bceeabb154",
  "DLC-82306c973ed64af59ed9a0b2aa8e5426",
  "DLC-49e749569eb84bd9857a31dc0acdd347",
  "DLC-2f4d8be74fe74b96978ccd3c472bef93",
  "DLC-ce681511a413458d9b648228f482ca5b",
  "DLC-d4bfc604d681443fa5b80c2e3ec6f3de",
  "DLC-6e3ed2a8d3844d749c7fdee5300da090",
  "DLC-1e0c32201eb94fb6b21842f005d5ee0c",
  "DLC-7afc9ef21f78465bac77f273b7225164",
  "DLC-af8de95b4c7b4846a25f5a3c3c36a124",
  "DLC-b3517caac96f446da61f13ddd75e25bd",
  "DLC-f55ecbb577df463eb59ba3ee9b35755e",
  "DLC-1e1aabd223804dd1b158aba921d3c447",
  "DLC-9ea64345196c44aead3bf8625358e5c9",
  "DLC-d6ac1b7d85e24fc28ed46c4767f95203",
]);

const STATUS_BASE_URL = "https://api.sandbox.midtrans.com/v2";
const EXPECTED_GROSS_AMOUNT = Number(process.env.MIDTRANS_EXPECTED_GROSS_AMOUNT ?? "60000");

function csvCell(value) {
  if (value === null || value === undefined || value === "") return "";
  const text = String(value);
  return /[",\r\n]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
}

function toCsvRow(row) {
  return [
    row.order_id,
    row.transaction_id,
    row.transaction_status,
    row.fraud_status,
    row.gross_amount,
    row.currency,
    row.settlement_time,
    row.checked_at,
    row.http_status,
    row.result_class,
  ].map(csvCell).join(",");
}

export async function lookupOrderStatus(orderId, serverKey, fetchImpl = fetch) {
  const checkedAt = new Date().toISOString();
  const url = `${STATUS_BASE_URL}/${encodeURIComponent(orderId)}/status`;
  const base = {
    order_id: orderId,
    transaction_id: "",
    transaction_status: "",
    fraud_status: "",
    gross_amount: "",
    currency: "",
    settlement_time: "",
    checked_at: checkedAt,
    http_status: "",
    result_class: "",
  };

  try {
    const response = await fetchImpl(url, {
      method: "GET",
      headers: {
        Accept: "application/json",
        "Content-Type": "application/json",
        Authorization: `Basic ${Buffer.from(`${serverKey}:`, "utf8").toString("base64")}`,
      },
      signal: AbortSignal.timeout(10000),
    });

    base.http_status = response.status;
    if (response.status === 404) {
      base.result_class = "NOT_FOUND_AT_CHECK_TIME";
      return base;
    }
    if (!response.ok) {
      base.result_class = response.status === 401
        ? "AUTHENTICATION_ERROR"
        : `HTTP_ERROR_${response.status}`;
      return base;
    }

    const payload = await response.json();
    const amount = Number(payload?.gross_amount);
    const amountMatches = Number.isFinite(amount) && amount === EXPECTED_GROSS_AMOUNT;
    // Midtrans status responses may omit currency; reject only an explicit conflict.
    const currency = typeof payload?.currency === "string" ? payload.currency : "";
    const currencyMatches = !currency || currency === "IDR";
    if (payload?.order_id !== orderId || !amountMatches || !currencyMatches) {
      base.result_class = "RESPONSE_MISMATCH";
      return base;
    }

    base.transaction_id = typeof payload.transaction_id === "string" ? payload.transaction_id : "";
    base.transaction_status = typeof payload.transaction_status === "string" ? payload.transaction_status : "";
    base.fraud_status = typeof payload.fraud_status === "string" ? payload.fraud_status : "";
    base.gross_amount = typeof payload.gross_amount === "string" || typeof payload.gross_amount === "number"
      ? String(payload.gross_amount)
      : "";
    base.currency = currency;
    base.settlement_time = typeof payload.settlement_time === "string" ? payload.settlement_time : "";
    base.result_class = "FOUND";
    return base;
  } catch {
    // Deliberately suppress exception details to avoid leaking request configuration or secrets.
    base.result_class = "REQUEST_ERROR";
    return base;
  }
}

export async function runStatusCheck({
  serverKey = process.env.STAGING_MIDTRANS_SERVER_KEY ?? process.env.MIDTRANS_SERVER_KEY,
  orderIds = ORDER_IDS,
  fetchImpl = fetch,
  write = (line) => process.stdout.write(line),
  pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
} = {}) {
  if (!serverKey || !serverKey.trim()) {
    throw new Error("A staging Midtrans Server Key is required via STAGING_MIDTRANS_SERVER_KEY or MIDTRANS_SERVER_KEY; never pass it as a command-line argument.");
  }
  if (process.env.MIDTRANS_ENV && process.env.MIDTRANS_ENV !== "sandbox") {
    throw new Error("This audit utility is sandbox-only; MIDTRANS_ENV must be 'sandbox'.");
  }
  if (!Number.isFinite(EXPECTED_GROSS_AMOUNT) || EXPECTED_GROSS_AMOUNT <= 0) {
    throw new Error("MIDTRANS_EXPECTED_GROSS_AMOUNT must be a positive number.");
  }

  write("order_id,transaction_id,transaction_status,fraud_status,gross_amount,currency,settlement_time,checked_at,http_status,result_class\n");
  const rows = [];
  for (const orderId of orderIds) {
    const row = await lookupOrderStatus(orderId, serverKey, fetchImpl);
    rows.push(row);
    write(`${toCsvRow(row)}\n`);
    await pause(250);
  }
  return rows;
}

const invokedPath = process.argv[1] ? pathToFileURL(process.argv[1]).href : "";
if (import.meta.url === invokedPath) {
  runStatusCheck().catch((error) => {
    // Only print static validation errors; never print headers, request payloads, or provider bodies.
    process.stderr.write(`${error.message}\n`);
    process.exitCode = 1;
  });
}
