import http from 'k6/http';
import { check } from 'k6';
export const options = { scenarios: { burst: { executor: 'per-vu-iterations', vus: 50, iterations: 1 } } };
export default function () {
  const r = http.post('http://localhost:8000/api/generate', JSON.stringify({ prompt: 'load test' }),
    { headers: { 'Content-Type': 'application/json', 'X-API-Key': __ENV.ALICE_KEY } });
  check(r, { 'job accepted (202)': (x) => x.status === 202 });
}
