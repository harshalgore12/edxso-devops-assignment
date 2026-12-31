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
