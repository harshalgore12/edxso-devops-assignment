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
| Job records | Cross-user read | Ownership check | Bob gets 404 | RLS trusts the API to set the user |
| API | Scraping, abuse | 5 req/s per IP, burst 20 | 80 of 100 blocked | Many IPs bypass it |
| Internal pages | Information leak | Nginx returns 404 | 200 before, 404 after | Open inside the Docker network |
| Secrets | Committed to Git | .gitignore, Gitleaks | CI pass | Keys do not expire |
| Credits | Double charge | Single settlement, idempotency | Task 1 output | Redis is not persisted |
