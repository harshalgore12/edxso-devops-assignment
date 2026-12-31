import json, os, time, uuid
from fastapi import FastAPI, Header, HTTPException, Request as HttpRequest, Response
from fastapi.responses import HTMLResponse
from prometheus_client import Counter, Gauge, Histogram, generate_latest, CONTENT_TYPE_LATEST
from pydantic import BaseModel, Field
from redis import Redis
from rq import Queue, Retry, Worker
import tasks

queue = Queue(connection=Redis(host="redis"))
REQUESTS = Counter("http_requests_total", "Requests", ["path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Response time", ["path"])
QUEUE_LEN = Gauge("queue_length", "Jobs waiting")
WORKERS = Gauge("rq_workers", "Registered workers")
JOBS = Gauge("jobs_by_status", "Jobs in database", ["status"])

app = FastAPI()

@app.middleware("http")
async def observe(request: HttpRequest, call_next):
    rid = str(uuid.uuid4())
    request.state.request_id = rid
    start, status = time.time(), 500
    try:
        response = await call_next(request)
        status = response.status_code
        response.headers["X-Request-ID"] = rid
        return response
    finally:
        route = request.scope.get("route")
        path = route.path if route else "unmatched"
        if path != "/metrics":
            seconds = time.time() - start
            REQUESTS.labels(path, status).inc()
            LATENCY.labels(path).observe(seconds)
            tasks.log("request", request_id=rid, path=path, status=status,
                      seconds=round(seconds, 3))

@app.get("/metrics")
def metrics():
    QUEUE_LEN.set(len(queue))
    WORKERS.set(Worker.count(connection=queue.connection))
    with tasks.db() as conn:
        counts = dict(conn.execute("SELECT * FROM job_counts()"))
    for s in ("queued", "running", "done", "failed"):
        JOBS.labels(s).set(counts.get(s, 0))
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

@app.get("/config.js")
def config():
    base = json.dumps(os.environ.get("FRONTEND_API_URL", "/api"))
    return Response(f"window.API_BASE={base};", media_type="application/javascript")

@app.get("/", response_class=HTMLResponse)
def page():
    with open("index.html") as f:
        return f.read()

@app.get("/api/health")
def api_health():
    return {"status": "ok"}

class Request(BaseModel):
    prompt: str = Field(min_length=1, max_length=500)
    fail: bool = False  # test switch for the retry and refund path

def current_user(conn, api_key):
    conn.execute("SELECT set_config('app.api_key', %s, true)", (api_key,))
    row = conn.execute("SELECT id FROM users WHERE api_key=%s", (api_key,)).fetchone()
    if not row:
        raise HTTPException(401, "invalid API key")
    tasks.act_as(conn, row[0])
    return row[0]

@app.get("/health")
def health():
    return {"status": "ok"}

@app.post("/api/generate", status_code=202)
def create_job(body: Request, http: HttpRequest, x_api_key: str = Header(),
               idempotency_key: str | None = Header(default=None)):
    job_id = uuid.uuid4()
    key = idempotency_key or str(job_id)
    with tasks.db() as conn:  # rolls back everything if an error is raised
        user = current_user(conn, x_api_key)
        new = conn.execute(
            "INSERT INTO jobs (id, user_id, idem_key) VALUES (%s,%s,%s) "
            "ON CONFLICT (user_id, idem_key) DO NOTHING RETURNING id",
            (job_id, user, key)).fetchone()
        if not new:
            old = conn.execute(
                "SELECT id FROM jobs WHERE user_id=%s AND idem_key=%s",
                (user, key)).fetchone()
            return {"job_id": str(old[0])}
        held = conn.execute(
            "UPDATE users SET reserved=reserved+1 "
            "WHERE id=%s AND credits-reserved >= 1 RETURNING id", (user,)).fetchone()
        if not held:
            raise HTTPException(402, "not enough credits")
    try:
        queue.enqueue(tasks.generate, str(job_id), body.fail,
                      retry=Retry(max=tasks.MAX_ATTEMPTS - 1), job_timeout=180)
    except Exception:
        tasks.finish(job_id, "failed", "queue unavailable", user=user)
        raise HTTPException(503, "queue unavailable")
    tasks.log("job_created", request_id=http.state.request_id, job_id=str(job_id), user=user)
    return {"job_id": str(job_id)}

@app.get("/api/jobs/{job_id}")
def get_job(job_id: uuid.UUID, x_api_key: str = Header()):
    with tasks.db() as conn:
        user = current_user(conn, x_api_key)
        row = conn.execute(
            "SELECT status, attempts, error FROM jobs WHERE id=%s AND user_id=%s",
            (job_id, user)).fetchone()
    if not row:
        raise HTTPException(404, "job not found")
    return {"status": row[0], "attempts": row[1], "error": row[2]}

@app.get("/api/me")
def me(x_api_key: str = Header()):
    with tasks.db() as conn:
        user = current_user(conn, x_api_key)
        row = conn.execute("SELECT credits, reserved FROM users WHERE id=%s",
                           (user,)).fetchone()
    return {"user": user, "credits": row[0], "reserved": row[1]}
