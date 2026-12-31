#!/usr/bin/env bash
# Usage: bash loadtest.sh <workers>   (test data only)
set -e
W=${1:-1}
source .env
mkdir -p loadtest
cat > loadtest/load.js <<'JS'
import http from 'k6/http';
import { check } from 'k6';
export const options = { scenarios: { burst: { executor: 'per-vu-iterations', vus: 50, iterations: 1 } } };
export default function () {
  const r = http.post('http://localhost:8000/api/generate', JSON.stringify({ prompt: 'load test' }),
    { headers: { 'Content-Type': 'application/json', 'X-API-Key': __ENV.ALICE_KEY } });
  check(r, { 'job accepted (202)': (x) => x.status === 202 });
}
JS
sql(){ sudo docker compose exec -T db psql -U postgres -tAc "$1"; }

echo "=== Reset test data ==="
sudo docker compose stop worker
sudo docker compose exec -T redis redis-cli FLUSHDB
sql "UPDATE jobs SET status='failed', error='cleared before load test' WHERE status IN ('queued','running')"
sql "UPDATE users SET credits=1000, reserved=0 WHERE id='alice'"
sudo docker compose up -d --scale worker=$W worker
sleep 5

echo "=== Environment: $(nproc) vCPU, $(free -h | awk '/Mem/{print $2}') RAM, workers=$W ==="
START=$(sql "SELECT now()")
sudo docker run --rm --network host -e ALICE_KEY="$ALICE_KEY" -v "$PWD/loadtest:/t:ro" grafana/k6:1.2.0 run /t/load.js

echo "=== Queue behaviour over 5 minutes ==="
for m in 1 2 3 4 5; do
  sleep 60
  echo "minute $m: $(sql "SELECT 'done='||count(*) FILTER (WHERE status='done' AND updated_at>'$START')||' running='||count(*) FILTER (WHERE status='running')||' queued='||count(*) FILTER (WHERE status='queued') FROM jobs")"
done
