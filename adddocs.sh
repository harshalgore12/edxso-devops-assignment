#!/usr/bin/env bash
set -e
mkdir -p docs evidence
cat > README.md <<'E'
# AI Video Studio: reliability and security assignment (fictional demo, test data only)

FastAPI, Redis/RQ worker, Postgres, Nginx, Prometheus and Grafana on one AWS EC2 server (Mumbai) with Docker Compose. Generation is simulated with a 30-90 s sleep.

## Documents
- [Architecture and trust boundaries](docs/architecture.md)
- [Security findings and test method](docs/security.md)
- [Load test report](docs/load-test.md)
- [Incident postmortem](docs/postmortem.md)
- [Runbooks and known limitations](docs/runbooks.md)
- Screenshots: `evidence/`

## Credit handling
A credit is reserved when a job is created, charged only on success and released on final failure (3 attempts). A job can be settled only once, and an Idempotency-Key stops duplicate jobs. A reaper releases abandoned jobs (running over 5 minutes, queued over 2 hours).

## AI tool disclosure
I used Claude (Anthropic) to plan the work and to generate the application code, configuration, scripts and drafts of these documents. I created the AWS server, deployed the stack and ran the job, alert, load and security tests myself. Results quoted here come from those runs.
E
cat > docs/architecture.md <<'E'
# Architecture
```mermaid
flowchart LR
  U[User browser] -->|HTTP 8000| N[Nginx: rate limit, path blocking]
  subgraph EC2 [EC2, security group allows my IP only]
    N --> A[API: key auth, ownership checks]
    A --> R[(Redis queue)]
    R --> W[Worker]
    A --> D[(Postgres)]
    W --> D
    Re[Reaper] --> D
    P[Probe: frontend config check] --> A
    Pr[Prometheus + alerts] --> A
    Pr --> P
    G[Grafana] --> Pr
  end
  GH[GitHub Actions: secret, dependency, image scans] -.-> Repo[(Repository)]
```
## Trust boundaries
1. Internet to security group: only my IP reaches ports 22, 8000, 3000 and 9090.
2. Nginx to API: internal pages are blocked and requests are rate limited.
3. API to data: Redis and Postgres publish no ports.

## Asset, threat, control, evidence
| Asset | Threat | Control | Evidence | Remaining risk |
|---|---|---|---|---|
| Job records | Cross-user read | Ownership check | Bob gets 404 | No row level security |
| API | Scraping, abuse | 5 req/s per IP, burst 20 | 80 of 100 blocked | Many IPs bypass it |
| Internal pages | Information leak | Nginx returns 404 | 200 before, 404 after | Open inside the Docker network |
| Secrets | Committed to Git | .gitignore, Gitleaks | CI pass | Keys do not expire |
| Credits | Double charge | Single settlement, idempotency | Task 1 output | Redis is not persisted |
E
cat > docs/security.md <<'E'
# Security findings and test method
Scope: my own demo only. Method: `sectest.sh` run before and after fixes, a 100-request burst against my own API, source review of the web page and config (only the API base URL is exposed; no secrets or prompts), and CI scans. There is no file storage and Supabase is not used.

Attack surface: `/`, `/config.js`, `/health`, `/api/*` (users alice and bob, no admin role), Grafana, Prometheus, SSH. No third-party integrations in the running app.

| ID | Severity | Asset | Finding and evidence | Impact | Fix | Owner | Retest |
|---|---|---|---|---|---|---|---|
| F1 | Medium | API | /metrics, /docs, /openapi.json returned 200 | Reveals internals | Nginx blocks them | Me | Fixed: 404 |
| F2 | Medium | API | 100 of 100 rapid requests allowed | Bulk extraction | Nginx rate limit | Me | Fixed: 20 allowed, 80 got 429 |
| F3 | High | Database | App connects as Postgres superuser, no RLS | One app bug exposes all rows | Least-privilege role and RLS | Me | Open |
| F4 | High | Network | Plain HTTP | Keys can be intercepted | Domain and TLS | Me | Open, limited by IP rule |
| F5 | High | GitHub token | Token visible in a screen photo shared during setup | Repository write access | Revoke and reissue, never photograph tokens | Me | Revoke and confirm in GitHub |
| F6 | Medium | API keys | Static keys, no expiry or rotation | Long-lived access | Sessions or rotation | Me | Open |

## CI release gates
Blocks: detected secrets, any pip-audit vulnerability, fixable critical image vulnerabilities. Warns: fixable high image vulnerabilities.

## Edge controls
Cloudflare was not used because I had no domain. Nginx cannot run bot challenges or managed WAF rules, and a per-IP limit does not stop a distributed scraper.

## Security alerts
AuthFailures (over 20 responses with 401 in a minute) and AbnormalVolume (over 120 requests in a minute).
E
cat > docs/load-test.md <<'E'
# Load test
Tool: k6 1.2.0, 50 virtual users, one job each. Environment: one EC2 server, 2 vCPU, about 8 GB RAM, Docker Compose; k6 ran on the same server. Run before the Nginx rate limit was added.

| Measure | 1 worker | 10 workers |
|---|---|---|
| Accepted | 50 of 50 | 50 of 50 |
| HTTP failures | 0% | 0% |
| Average response time | 429 ms | 953 ms |
| Requests per second | 93 | 42 |
| Jobs done at minute 3 | 2 | 22 |
| Queued at minute 3 | 47 | 18 |
| Jobs done at minute 5 | see load-before.txt | 45 (queue 0, 5 running) |

What broke first: the single worker; the queue grew and QueueBacklog fired. Change: 10 workers. Trade-off: throughput of job processing improved, but API response time was higher in the second run. I did not isolate the cause; sharing 2 vCPU is a possibility. Raw output: `load-before.txt`, `load-after.txt`.
E
cat > docs/postmortem.md <<'E'
# Blameless postmortem: Generate Video failures (fictional incident)

## Summary
A Friday frontend deploy pointed production at http://localhost:8000/api. Sign-ups worked, but every Generate Video click failed and credits were still deducted.

## Impact
312 failed generations, credits not yet refunded, about 3 h 50 min from first failures (10:20) to restore (14:10).

## Timeline (IST)
| Time | Event |
|---|---|
| 10:05 | Frontend deployed manually |
| 10:20 | Every generation fails; credits deducted |
| 12:40 | First customer complaint on WhatsApp |
| 13:30 | Developer finds the localhost URL |
| 14:10 | Old version restored manually |

## Root cause
A development API URL reached production. Contributing: manual deploy, no validation of production config, no post-deploy test of the user journey, and credit deduction not tied to successful generation.

Open question: if the browser called localhost, the production API should not have received the request. I assume credits were deducted by a separate call to another service. This must be confirmed from that service's logs.

## Detection gap
2 h 20 min passed before a customer told us. Server error rates can stay normal when requests never arrive.

## Corrective actions
| Priority | Action | Owner (fictional roles) |
|---|---|---|
| P0 | Identify affected users and refund | Backend lead |
| P0 | Charge only on successful generation, in one transaction | Backend lead |
| P1 | Fail the build if production config contains localhost | DevOps |
| P1 | Automated deploy with a post-deploy smoke test and one-step rollback | DevOps |
| P1 | Alert on the frontend's configured API failing | DevOps |
| P2 | Browser-based synthetic test of the Generate button | QA |
| P2 | No Friday deploys without an on-call owner | Engineering manager |

## Reconciliation and refunds
1. Freeze a copy of credit and generation records for 10:05 to 14:10.
2. List deductions with no successful generation and compare the count with 312.
3. Refund each once, keyed by the original deduction ID so a rerun cannot pay twice.
4. Verify totals, then tell affected users what happened and what was returned.

## What would have prevented or shortened it
The build check and smoke test would have stopped the release. In this demo, the FrontendCannotReachAPI alert fired when I set the same localhost URL, and cleared after I removed it.
E
cat > docs/runbooks.md <<'E'
# Runbooks
## Setup and deploy (Ubuntu)
    sudo apt update && sudo apt install -y docker.io docker-compose-v2 git
    git clone <repo> && cd edxso-devops-assignment
    cp .env.example .env    # set every value to a long random string
    sudo docker compose up -d --build

## Configuration
POSTGRES_PASSWORD, ALICE_KEY, BOB_KEY, GRAFANA_PASSWORD, FRONTEND_API_URL (default /api).

## Rollback
    git log --oneline
    git checkout <last-good-commit>
    sudo docker compose up -d --build
Return with `git checkout main`. Database changes are not rolled back.

## Incident response
1. Triage: check alerts, `docker compose ps`, and logs by job_id or request_id.
2. Contain: restrict the security group, stop the affected service, rotate exposed keys.
3. Preserve: save `docker compose logs` and a database dump before changing data.
4. Remediate and recover: fix or roll back, then run `demo.sh` and `sectest.sh`.
5. Communicate: tell the owner, then affected users, with facts and next update time.

## Failed or abandoned jobs
Failures release the reserved credit after 3 attempts. The reaper handles abandoned jobs.

## Known limitations
- No TLS, RLS, RBAC or login sessions.
- Redis queue is not persisted; retries have no delay.
- The frontend check does not click the button in a real browser.
- Alerts show in Prometheus but send no notification.
- Metrics counters reset when the API restarts.
- Single server, single point of failure.
E
echo "Documents written"
