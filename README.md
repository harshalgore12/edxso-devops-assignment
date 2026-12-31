# AI Video Studio: reliability and security assignment (fictional demo, test data only)

FastAPI, Redis/RQ worker, Postgres, Nginx, Prometheus and Grafana on one AWS EC2 server (Mumbai) with Docker Compose. Generation is simulated with a 30-90 s sleep.

## Documents
- [Architecture and trust boundaries](docs/architecture.md)
- [Security findings and test method](docs/security.md)
- [Load test report](docs/load-test.md)
- [Incident postmortem](docs/postmortem.md)
- [Runbooks and known limitations](docs/runbooks.md)


## Credit handling
A credit is reserved when a job is created, charged only on success and released on final failure (3 attempts). A job can be settled only once, and an Idempotency-Key stops duplicate jobs. A reaper releases abandoned jobs (running over 5 minutes, queued over 2 hours).

## AI tool disclosure
I used Claude (Anthropic) to plan the work and to generate the application code, configuration, scripts and drafts of these documents. I created the AWS server, deployed the stack and ran the job, alert, load and security tests myself. Results quoted here come from those runs.
