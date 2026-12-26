set -euo pipefail
tmp="$(mktemp -d)"
function_pid=""
cleanup() {
  if [[ -n "$function_pid" ]]; then
    kill "$function_pid" 2>/dev/null || true
    wait "$function_pid" 2>/dev/null || true
  fi
  (cd "$tmp" && supabase stop --no-backup) >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
cd "$tmp"
supabase init
# Allocate a unique project ID and port range for every disposable replay.
base_port="$(python3 - <<'PY'
import os, socket
# Keep the disposable port block below Linux's typical ephemeral range
# (32768-60999) to avoid collisions with runner outbound ephemeral sockets.
seed = 20000 + (int(os.environ["GITHUB_RUN_ID"]) % 2000) * 5
for offset in range(0, 10000, 5):
    base = 20000 + ((seed - 20000 + offset) % 10000)
    sockets = []
    try:
        for port in range(base, base + 5):
            sock = socket.socket()
            sock.bind(("0.0.0.0", port))
            sockets.append(sock)
        print(base)
        break
    except OSError:
        pass
    finally:
        for sock in sockets:
            sock.close()
else:
    raise SystemExit("No available port block for disposable Supabase")
PY
)"
sed -i \
  -e "s/^project_id = .*/project_id = \"dlice-migration-${GITHUB_RUN_ID}\"/" \
  -e "s/^port = 54321$/port = $((base_port + 1))/" \
  -e "s/^port = 54322$/port = $((base_port + 2))/" \
  -e "s/^shadow_port = 54320$/shadow_port = ${base_port}/" \
  -e "s/^port = 54323$/port = $((base_port + 3))/" \
  -e "s/^port = 54324$/port = $((base_port + 4))/" \
  supabase/config.toml
mkdir -p supabase/migrations supabase/tests supabase/functions
cp "$GITHUB_WORKSPACE"/supabase/migrations/*.sql supabase/migrations/
cp "$GITHUB_WORKSPACE"/supabase/tests/*.sql supabase/tests/
cp -R "$GITHUB_WORKSPACE"/supabase/functions/. supabase/functions/
# Inject isolated canonical tenant fixture before Supabase startup/migration replay.
cp "$GITHUB_WORKSPACE/tests/fixtures/canonical-tenant-replay.sql" \
  supabase/migrations/20261212192429_canonical_tenant_replay_fixture.sql
echo "Replay commit: $GITHUB_SHA"
echo "Migration files in disposable replay: $(find supabase/migrations -maxdepth 1 -name '*.sql' | wc -l)"
start_log="$tmp/supabase-start.log"
if ! supabase start >"$start_log" 2>&1; then
  echo "::error::Disposable Supabase failed to start."
  grep -viE '(key|secret|password|jwt|token|authorization|bearer)' "$start_log" | tail -80 || true
  exit 1
fi
rm -f "$start_log"
supabase db reset --no-seed
echo "PASS: all repository migrations applied to the disposable local database."
db_container="$(docker ps --format '{{.Names}}' | grep -E '^supabase_db_' | head -n 1)"
: "${db_container:?Supabase local database container was not found}"
docker cp "$GITHUB_WORKSPACE/scripts/qa/pr36-replace-migration-replay.sh" "$db_container:/tmp/pr36-replace-migration-replay.sh"
docker cp "$GITHUB_WORKSPACE/supabase/migrations/20261203140629_pos_cash_preallocated_tender_finalization.sql" "$db_container:/tmp/20261203140629_pos_cash_preallocated_tender_finalization.sql"
docker exec \
  -e LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:5432/postgres' \
  -e REPLACEMENT_MIGRATION_FILE='/tmp/20261203140629_pos_cash_preallocated_tender_finalization.sql' \
  "$db_container" bash /tmp/pr36-replace-migration-replay.sh
docker cp "$GITHUB_WORKSPACE/scripts/qa/pos-cash-forward-fix-replay.sh" "$db_container:/tmp/pos-cash-forward-fix-replay.sh"
docker cp "$GITHUB_WORKSPACE/supabase/migrations/20261203130700_pos_cash_tender_allocation_forward_fix.sql" "$db_container:/tmp/20261203130700_pos_cash_tender_allocation_forward_fix.sql"
docker exec \
  -e LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:5432/postgres' \
  "$db_container" bash /tmp/pos-cash-forward-fix-replay.sh
supabase test db
echo "PASS: migration and pgTAP behavior tests passed after the forward-drift repair probe."
docker cp "$GITHUB_WORKSPACE/scripts/qa/pos-cash-concurrency.sh" "$db_container:/tmp/pos-cash-concurrency.sh"
docker exec \
  -e LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:5432/postgres' \
  "$db_container" bash /tmp/pos-cash-concurrency.sh
docker cp "$GITHUB_WORKSPACE/scripts/qa/pos-tenant-bom-consumption.sh" "$db_container:/tmp/pos-tenant-bom-consumption.sh"
docker exec \
  -e LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:5432/postgres' \
  "$db_container" bash /tmp/pos-tenant-bom-consumption.sh
if [[ -f "$GITHUB_WORKSPACE/supabase/migrations/20261222144721_dlc_hq_shared_daily_sku_capacity.sql" ]]; then
  docker cp "$GITHUB_WORKSPACE/scripts/qa/pos-online-sku-capacity-concurrency.sh" "$db_container:/tmp/pos-online-sku-capacity-concurrency.sh"
  docker exec \
    -e LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:5432/postgres' \
    "$db_container" bash /tmp/pos-online-sku-capacity-concurrency.sh
else
  echo "::notice::BLOCKED: POS capacity concurrency requires Domain 02 migration 20261222144721; this candidate does not include that domain slice."
fi
# pgTAP and disposable probes may leave fixture rows behind. Recreate the empty
# post-migration database before Auth/HR runtime so bootstrap tests never inherit
# Owner identities created by pgTAP fixtures.
supabase db reset --no-seed
echo "PASS: clean post-migration runtime database recreated after pgTAP and concurrency probes."
# Restart the local stack before Auth/REST/Edge probes.
supabase start
api_url="$(supabase status -o env | sed -n 's/^API_URL="\(.*\)"/\1/p')"
: "${api_url:?Supabase API URL is unavailable after restart}"
for attempt in $(seq 1 30); do
  if curl --silent --show-error --fail "${api_url}/auth/v1/health" >/dev/null; then
    echo "PASS: local Supabase Auth/API gateway is healthy."
    break
  fi
  sleep 1
done
curl --silent --show-error --fail "${api_url}/auth/v1/health" >/dev/null
LOCAL_SUPABASE_PROJECT_DIR="$tmp" \
  LOCAL_SUPABASE_DISPOSABLE_CONFIRMED=yes \
  node "$GITHUB_WORKSPACE/tests/runtime/hr-onboarding-local.mjs"
echo "PASS: local Auth metadata grants, Owner bootstrap, atomic HR onboarding and idempotent replay completed."
supabase functions serve dlice-orders --no-verify-jwt >"$tmp/dlice-orders-functions.log" 2>&1 &
function_pid=$!
api_port=$((base_port + 1))
function_status="000"
for attempt in $(seq 1 60); do
  function_status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
    "http://127.0.0.1:${api_port}/functions/v1/dlice-orders" || true)"
  case "$function_status" in
    000|404|502|503) sleep 2 ;;
    200|400|401|403|405)
      # Require two consecutive non-gateway responses so a transient
      # API gateway 404/502 cannot race the first authenticated POST.
      sleep 2
      stable_status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
        "http://127.0.0.1:${api_port}/functions/v1/dlice-orders" || true)"
      case "$stable_status" in
        000|404|502|503) function_status="$stable_status"; sleep 2 ;;
        *) function_status="$stable_status"; break ;;
      esac
      ;;
    *) sleep 2 ;;
  esac
done
case "$function_status" in
  200|400|401|403|405) ;;
  *)
    echo "::group::D'Lice Orders Edge Function startup diagnostics"
    tail -n 120 "$tmp/dlice-orders-functions.log" || true
    echo "::endgroup::"
    echo "::error::Disposable D'Lice Orders Edge Function did not become ready; HTTP ${function_status}."
    exit 1
    ;;
esac
if ! LOCAL_SUPABASE_PROJECT_DIR="$tmp" \
  LOCAL_SUPABASE_DISPOSABLE_CONFIRMED=yes \
  node "$GITHUB_WORKSPACE/tests/runtime/procurement-supplier-invoice-intake-local.mjs"; then
  echo "::group::D'Lice Orders Edge Function runtime diagnostics"
  tail -n 160 "$tmp/dlice-orders-functions.log" || true
  echo "::endgroup::"
  exit 1
fi
echo "PASS: local supplier invoice intake, idempotency and cross-tenant denial completed."
if [[ -f "$GITHUB_WORKSPACE/supabase/migrations/20261223160000_reseller_payment_lifecycle_settlement_finance.sql" ]]; then
  if ! LOCAL_SUPABASE_PROJECT_DIR="$tmp" \
    LOCAL_SUPABASE_DISPOSABLE_CONFIRMED=yes \
    node "$GITHUB_WORKSPACE/tests/runtime/reseller-payment-lifecycle-local.mjs"; then
    echo "::group::D'Lice Orders reseller payment lifecycle diagnostics"
    tail -n 180 "$tmp/dlice-orders-functions.log" || true
    echo "::endgroup::"
    exit 1
  fi
  echo "PASS: local reseller payment, Finance settlement, immutable receipt and journal reconciliation completed."
else
  echo "::notice::BLOCKED: reseller payment runtime requires Domain 11 migration 20261223160000; this candidate does not include that domain slice."
fi
kill "$function_pid"
wait "$function_pid" 2>/dev/null || true
function_pid=""
if ! SUPABASE_PROJECT_DIR="$tmp" node "$GITHUB_WORKSPACE/tests/runtime/dlice-orders-procurement-tenant-isolation.mjs"; then
  echo "FAIL: local procurement isolation runtime probe."
  echo "=== Disposable Supabase container state ==="
  docker ps -a --format '{{.Names}} {{.Status}}' | grep -F "dlice-migration-${GITHUB_RUN_ID}" || true
  for container in $(docker ps -a --format '{{.Names}}' | grep -F "dlice-migration-${GITHUB_RUN_ID}" || true); do
    echo "=== Logs: ${container} ==="
    docker logs --tail 160 "$container" 2>&1 | sed -E \
      -e 's/(Bearer )[[:graph:]]+/\1[REDACTED]/Ig' \
      -e 's/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+/[JWT_REDACTED]/g' \
      -e 's/(SUPABASE_[A-Z0-9_]+=)[^[:space:]]+/\1[REDACTED]/g' \
      -e 's/(sb_secret_|sb_publishable_)[A-Za-z0-9_-]+/[SUPABASE_KEY_REDACTED]/g'
  done
  exit 1
fi
