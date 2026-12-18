#!/usr/bin/env bash
set -euo pipefail

: "${LOCAL_DB_URL:?LOCAL_DB_URL is required}"

psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 <<'SQL'
DO $rollback_probe$
BEGIN
  BEGIN
    CREATE TABLE public.__dlice_migration_rollback_probe (
      id integer primary key,
      marker text not null
    );
    INSERT INTO public.__dlice_migration_rollback_probe(id, marker)
    VALUES (1, 'must-not-persist');
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORCED_ROLLBACK_PROBE';
  EXCEPTION
    WHEN raise_exception THEN
      IF SQLERRM <> 'FORCED_ROLLBACK_PROBE' THEN
        RAISE;
      END IF;
      IF to_regclass('public.__dlice_migration_rollback_probe') IS NOT NULL THEN
        RAISE EXCEPTION 'ROLLBACK_PROBE_OBJECT_PERSISTED';
      END IF;
  END;
END
$rollback_probe$;

DO $verify_rollback$
BEGIN
  IF to_regclass('public.__dlice_migration_rollback_probe') IS NOT NULL THEN
    RAISE EXCEPTION 'ROLLBACK_PROBE_OBJECT_PRESENT_AFTER_ABORT';
  END IF;
END
$verify_rollback$;
SQL

echo "PASS: forced DDL/DML failure rolled back the table and row in a PostgreSQL subtransaction."
