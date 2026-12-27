#!/usr/bin/env bash
set -euo pipefail

: "${PGHOST:?PGHOST is required}"
: "${PGPORT:=5432}"
: "${PGUSER:=postgres}"
: "${PGPASSWORD:?PGPASSWORD is required}"

DB="dlice_150_branch_load"
TENANT_A="00000000-0000-4000-8000-000000000001"
TENANT_B="00000000-0000-4000-8000-000000000002"
LOG_DIR="$(mktemp -d /tmp/dlice-150-branch-XXXXXX)"
cleanup() {
  dropdb --if-exists "$DB" >/dev/null 2>&1 || true
  rm -rf "$LOG_DIR"
}
trap cleanup EXIT
export PGHOST PGPORT PGUSER PGPASSWORD

if ! command -v pgbench >/dev/null 2>&1; then
  apt-get update
  apt-get install -y --no-install-recommends postgresql-contrib-17
fi

psql -qv ON_ERROR_STOP=1 -d postgres <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='authenticated') THEN
    CREATE ROLE authenticated LOGIN PASSWORD 'local-only';
  ELSE
    ALTER ROLE authenticated LOGIN PASSWORD 'local-only';
  END IF;
END
$$;
SQL

dropdb --if-exists "$DB"
createdb "$DB"
psql -qv ON_ERROR_STOP=1 -d "$DB" <<SQL
CREATE TABLE public.tenants(id uuid PRIMARY KEY,tenant_code text NOT NULL UNIQUE);
CREATE TABLE public.branches(
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL REFERENCES public.tenants(id),
  branch_code text NOT NULL,
  UNIQUE(tenant_id,id),
  UNIQUE(tenant_id,branch_code)
);
CREATE INDEX branches_tenant_branch_code_idx ON public.branches(tenant_id,branch_code);
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
CREATE POLICY branch_tenant_isolation ON public.branches
  FOR SELECT TO authenticated
  USING (tenant_id=nullif(current_setting('app.tenant_id',true),'')::uuid);
GRANT SELECT ON public.branches TO authenticated;
CREATE OR REPLACE FUNCTION public.assert_branch_tenant_scope(expected_tenant uuid, expected_count bigint, forbidden_tenant uuid)
RETURNS boolean LANGUAGE plpgsql AS \$\$
DECLARE visible_count bigint;
DECLARE forbidden_count bigint;
BEGIN
  IF current_user <> 'authenticated' OR current_setting('app.tenant_id',true) IS DISTINCT FROM expected_tenant::text THEN
    RAISE EXCEPTION 'authenticated role or tenant context mismatch';
  END IF;
  SELECT count(*) INTO visible_count FROM public.branches;
  SELECT count(*) INTO forbidden_count FROM public.branches WHERE tenant_id=forbidden_tenant;
  IF visible_count <> expected_count OR forbidden_count <> 0 THEN
    RAISE EXCEPTION 'tenant visibility mismatch: visible %, forbidden %', visible_count, forbidden_count;
  END IF;
  RETURN true;
END \$\$;
GRANT EXECUTE ON FUNCTION public.assert_branch_tenant_scope(uuid,bigint,uuid) TO authenticated;
INSERT INTO public.tenants(id,tenant_code) VALUES
  ('$TENANT_A','TENANT-A'),('$TENANT_B','TENANT-B');
INSERT INTO public.branches(tenant_id,branch_code)
SELECT '$TENANT_A','A-'||lpad(n::text,3,'0') FROM generate_series(1,150) n;
INSERT INTO public.branches(tenant_id,branch_code) VALUES ('$TENANT_B','B-001');
SQL

BRANCHES="$(psql -qAt -d "$DB" -c 'SELECT count(*) FROM public.branches')"
A_BRANCHES="$(psql -qAt -d "$DB" -c "SELECT count(*) FROM public.branches WHERE tenant_id='$TENANT_A'")"
B_BRANCHES="$(psql -qAt -d "$DB" -c "SELECT count(*) FROM public.branches WHERE tenant_id='$TENANT_B'")"
[[ "$BRANCHES" == "151" && "$A_BRANCHES" == "150" && "$B_BRANCHES" == "1" ]]

cat > "$LOG_DIR/tenant-a.sql" <<SQL
SELECT public.assert_branch_tenant_scope('$TENANT_A',150,'$TENANT_B');
SQL
cat > "$LOG_DIR/tenant-b.sql" <<SQL
SELECT public.assert_branch_tenant_scope('$TENANT_B',1,'$TENANT_A');
SQL

TENANT_A_FAILED_TRANSACTIONS=0
TENANT_A_TRANSACTION_SAMPLES=0
TENANT_A_P95_LATENCY_MS=0
TENANT_A_P99_LATENCY_MS=0
TENANT_B_FAILED_TRANSACTIONS=0
TENANT_B_TRANSACTION_SAMPLES=0
TENANT_B_P95_LATENCY_MS=0
TENANT_B_P99_LATENCY_MS=0

run_probe() {
  local tenant="$1" file="$2"
  local output="$LOG_DIR/$tenant.out"
  local tenant_id
  if [[ "$tenant" == "tenant-a" ]]; then tenant_id="$TENANT_A"; else tenant_id="$TENANT_B"; fi
  printf 'probe=%s expected_tenant=%s\n' "$tenant" "$tenant_id"
  PGOPTIONS="-c app.tenant_id=$tenant_id" PGPASSWORD=local-only \
    psql -v ON_ERROR_STOP=1 -h "$PGHOST" -p "$PGPORT" -U authenticated -d "$DB" -At \
    -c "SELECT current_user || '|' || session_user || '|' || current_setting('app.tenant_id') || '|' || count(*) FROM public.branches;"
  (
    cd "$LOG_DIR"
    PGOPTIONS="-c app.tenant_id=$tenant_id" PGPASSWORD=local-only \
      pgbench -h "$PGHOST" -p "$PGPORT" -U authenticated -d "$DB" \
      -n -c 50 -j 4 -T 10 -r -l --log-prefix="$tenant" -f "$file"
  ) | tee "$output"
  local failed
  failed="$(awk -F: '/number of failed transactions/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}' "$output" | awk '{print $1}')"
  if [[ -z "$failed" || "$failed" != "0" ]]; then
    printf 'LOAD_ASSERT_FAILED tenant=%s failed_transactions=%s\n' "$tenant" "${failed:-missing}" >&2
    return 1
  fi
  if [[ "$tenant" == "tenant-a" ]]; then
    TENANT_A_FAILED_TRANSACTIONS="$failed"
  else
    TENANT_B_FAILED_TRANSACTIONS="$failed"
  fi
  shopt -s nullglob
  local log_files=("$LOG_DIR/$tenant".[0-9]*)
  local latency_file="$LOG_DIR/$tenant-latencies.txt"
  if [[ "${#log_files[@]}" -eq 0 ]]; then
    printf 'LOAD_ASSERT_FAILED tenant=%s pgbench_transaction_logs_missing\\n' "$tenant" >&2
    return 1
  fi
  awk 'NF >= 3 && $3 ~ /^[0-9]+([.][0-9]+)?$/ { print $3 }' "${log_files[@]}" > "$latency_file"
  sort -n "$latency_file" -o "$latency_file"
  local samples p95_index p99_index p95_us p99_us p95_ms p99_ms
  samples="$(wc -l < "$latency_file" | tr -d ' ')"
  if [[ "$samples" -lt 1 ]]; then
    printf 'LOAD_ASSERT_FAILED tenant=%s pgbench_latency_samples_missing\\n' "$tenant" >&2
    return 1
  fi
  p95_index="$(((samples * 95 + 99) / 100))"
  p99_index="$(((samples * 99 + 99) / 100))"
  p95_us="$(sed -n "${p95_index}p" "$latency_file")"
  p99_us="$(sed -n "${p99_index}p" "$latency_file")"
  p95_ms="$(awk -v us="$p95_us" 'BEGIN { printf "%.3f", us/1000 }')"
  p99_ms="$(awk -v us="$p99_us" 'BEGIN { printf "%.3f", us/1000 }')"
  printf 'tenant=%s transaction_samples=%s p95_latency_ms=%s p99_latency_ms=%s\\n' "$tenant" "$samples" "$p95_ms" "$p99_ms"
  if [[ "$tenant" == "tenant-a" ]]; then
    TENANT_A_TRANSACTION_SAMPLES="$samples"
    TENANT_A_P95_LATENCY_MS="$p95_ms"
    TENANT_A_P99_LATENCY_MS="$p99_ms"
  else
    TENANT_B_TRANSACTION_SAMPLES="$samples"
    TENANT_B_P95_LATENCY_MS="$p95_ms"
    TENANT_B_P99_LATENCY_MS="$p99_ms"
  fi
}

DRILL_START_MS="$(date +%s%3N)"
run_probe tenant-a "$LOG_DIR/tenant-a.sql"
run_probe tenant-b "$LOG_DIR/tenant-b.sql"
DRILL_END_MS="$(date +%s%3N)"
DRILL_DURATION_MS="$((DRILL_END_MS-DRILL_START_MS))"

# Save sanitized machine-readable isolation and latency evidence.
mkdir -p artifacts
printf '{"schema_version":1,"result":"PASS","postgres_version":"%s","branch_rows":%s,"tenant_a_branches":%s,"tenant_b_branches":%s,"concurrent_clients":50,"threads":4,"duration_per_tenant_seconds":10,"tenant_a_failed_transactions":%s,"tenant_a_transaction_samples":%s,"tenant_a_p95_latency_ms":%s,"tenant_a_p99_latency_ms":%s,"tenant_b_failed_transactions":%s,"tenant_b_transaction_samples":%s,"tenant_b_p95_latency_ms":%s,"tenant_b_p99_latency_ms":%s,"total_drill_duration_ms":%s,"managed_application_performance_certification":false}\n' \
  "$(psql -qAt -d "$DB" -c 'SHOW server_version')" "$BRANCHES" "$A_BRANCHES" "$B_BRANCHES" \
  "$TENANT_A_FAILED_TRANSACTIONS" "$TENANT_A_TRANSACTION_SAMPLES" "$TENANT_A_P95_LATENCY_MS" "$TENANT_A_P99_LATENCY_MS" \
  "$TENANT_B_FAILED_TRANSACTIONS" "$TENANT_B_TRANSACTION_SAMPLES" "$TENANT_B_P95_LATENCY_MS" "$TENANT_B_P99_LATENCY_MS" "$DRILL_DURATION_MS" \
  > artifacts/150-branch-concurrency-evidence.json
EVIDENCE_SHA256="$(sha256sum artifacts/150-branch-concurrency-evidence.json | awk '{print $1}')"
printf '%s  %s\n' "$EVIDENCE_SHA256" "150-branch-concurrency-evidence.json" \
  > artifacts/150-branch-concurrency-evidence.json.sha256

printf 'BRANCH_CONCURRENCY_DRILL=PASS\n'
printf 'postgres_version=%s\n' "$(psql -qAt -d "$DB" -c 'SHOW server_version')"
printf 'branch_rows=%s tenant_a_branches=%s tenant_b_branches=%s\n' "$BRANCHES" "$A_BRANCHES" "$B_BRANCHES"
printf 'concurrent_clients=50 threads=4 duration_per_tenant_seconds=10\n'
printf 'NOTE=This is a local database read/isolation load probe, not a full 150-branch application or API performance certification.\n'
