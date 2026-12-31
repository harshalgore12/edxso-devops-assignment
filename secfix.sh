#!/usr/bin/env bash
# Run from the repository root
set -e
mkdir -p nginx
cat > nginx/default.conf <<'CONF'
limit_req_zone $binary_remote_addr zone=api:10m rate=5r/s;
limit_req_status 429;
server {
  listen 80;
  server_tokens off;
  client_max_body_size 10k;
  location ~ ^/(metrics|docs|redoc|openapi\.json) { return 404; }
  location / {
    limit_req zone=api burst=20 nodelay;
    proxy_pass http://api:8000;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $remote_addr;
  }
}
CONF
python3 - <<'PY'
p = "docker-compose.yml"
s = open(p).read()
if "  nginx:\n" not in s:
    old = '    ports: ["8000:8000"]\n'
    assert old in s and "  redis:\n    image" in s, "unexpected compose file"
    s = s.replace(old, "", 1)
    s = s.replace("  redis:\n    image", '''  nginx:
    image: nginx:1.28-alpine
    ports: ["8000:80"]
    volumes: ["./nginx/default.conf:/etc/nginx/conf.d/default.conf:ro"]
    depends_on: [api]
    restart: unless-stopped
  redis:
    image''', 1)
    open(p, "w").write(s)
a = "monitoring/alerts.yml"
s = open(a).read()
if "AuthFailures" not in s:
    s = s.rstrip() + '''
  - alert: AuthFailures
    expr: 'sum(increase(http_requests_total{status="401"}[1m])) > 20'
    labels: {severity: warning}
    annotations: {action: 'Check nginx logs for the source IP, block it, rotate keys if needed'}
  - alert: AbnormalVolume
    expr: 'sum(increase(http_requests_total[1m])) > 120'
    labels: {severity: warning}
    annotations: {action: 'Check nginx logs for scraping and tighten the rate limit'}
'''
    open(a, "w").write(s)
PY
echo "Security fixes written"
