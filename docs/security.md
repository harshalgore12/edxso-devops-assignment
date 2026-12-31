# Security findings and test method
Scope: my own demo only. Method: `sectest.sh` run before and after fixes, a 100-request burst against my own API, source review of the web page and config (only the API base URL is exposed; no secrets or prompts), and CI scans. There is no file storage and Supabase is not used.

Attack surface: `/`, `/config.js`, `/health`, `/api/*` (users alice and bob, no admin role), Grafana, Prometheus, SSH. No third-party integrations in the running app.

| ID | Severity | Asset | Finding and evidence | Impact | Fix | Owner | Retest |
|---|---|---|---|---|---|---|---|
| F1 | Medium | API | /metrics, /docs, /openapi.json returned 200 | Reveals internals | Nginx blocks them | Me | Fixed: 404 |
| F2 | Medium | API | 100 of 100 rapid requests allowed | Bulk extraction | Nginx rate limit | Me | Fixed: 20 allowed, 80 got 429 |
| F3 | High | Database | App connected as Postgres superuser, no RLS | One app bug exposes all rows | Separate API and worker roles, column grants, RLS, superuser password removed from app containers | Me | Fixed: see evidence/db-before.txt and db-after.txt |
| F4 | High | Network | Plain HTTP | Keys can be intercepted | Domain and TLS | Me | Open, limited by IP rule |
| F5 | High | GitHub token | Token visible in a screen photo shared during setup | Repository write access | Revoke and reissue, never photograph tokens | Me | Fixed: token revoked |
| F6 | Medium | API keys | Static keys, no expiry or rotation | Long-lived access | Sessions or rotation | Me | Open |

## CI release gates
Blocks: detected secrets, any pip-audit vulnerability, fixable critical image vulnerabilities. Warns: fixable high image vulnerabilities.

## Edge controls
Cloudflare was not used because I had no domain. Nginx cannot run bot challenges or managed WAF rules, and a per-IP limit does not stop a distributed scraper.

## Security alerts
AuthFailures (over 20 responses with 401 in a minute) and AbnormalVolume (over 120 requests in a minute).

## Database access
The API role sees only the current user's rows. The worker role can read all rows because it settles any job. RLS relies on the API setting the user per transaction, so it limits query bugs but not full code execution inside the API container.

## Risk heatmap
Likelihood is a judgement, not a measurement. 🟢 fixed, 🔴 open.

| Severity / Likelihood | Low | Medium | High |
|---|---|---|---|
| High | 🟢 F3 database | 🔴 F4 plain HTTP, 🟢 F5 token | |
| Medium | | 🔴 F6 static keys | 🟢 F1 internal pages, 🟢 F2 scraping |
