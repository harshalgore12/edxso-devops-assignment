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
