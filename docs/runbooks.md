# Runbooks
## Setup and deploy (Ubuntu)
    sudo apt update && sudo apt install -y docker.io docker-compose-v2 git
    git clone <repo> && cd edxso-devops-assignment
    cp .env.example .env    # set every value to a long random string
    sudo docker compose up -d --build

## Configuration
POSTGRES_PASSWORD, API_DB_PASSWORD, WORKER_DB_PASSWORD (hex only), ALICE_KEY, BOB_KEY, GRAFANA_PASSWORD, FRONTEND_API_URL (default /api).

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
- No TLS, RBAC or login sessions.
- Redis queue is not persisted; retries have no delay.
- The frontend check does not click the button in a real browser.
- Alerts show in Prometheus but send no notification.
- Metrics counters reset when the API restarts.
- Single server, single point of failure.
- After a rebuild ,if Nginx returns 502, run : sudo docker compose restart nginx
