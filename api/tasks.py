import json, os, random, time
import psycopg

MAX_ATTEMPTS = 3

def log(event, **fields):
    print(json.dumps({"ts": round(time.time(), 3), "event": event, **fields}), flush=True)

def db():
    return psycopg.connect(os.environ["DATABASE_URL"])

def act_as(conn, user):
    """Tell row level security whose rows this transaction may touch."""
    conn.execute("SELECT set_config('app.user_id', %s, true)", (user,))

def finish(job_id, status, error=None, user=None):
    """Move a job to done/failed once, and settle its credit in the same transaction."""
    with db() as conn:
        if user:
            act_as(conn, user)
        row = conn.execute(
            "UPDATE jobs SET status=%s, error=%s, updated_at=now() "
            "WHERE id=%s AND status IN ('queued','running') RETURNING user_id",
            (status, error, job_id)).fetchone()
        if not row:
            return  # already settled, so never charge or release twice
        charge = 1 if status == "done" else 0
        spend = "credits=credits-1, " if charge else ""  # the API role cannot change credits
        conn.execute(f"UPDATE users SET {spend}reserved=reserved-1 WHERE id=%s", (row[0],))
    log("job_settled", job_id=str(job_id), status=status, charged=charge, error=error)

def generate(job_id, fail=False):
    with db() as conn:
        row = conn.execute(
            "UPDATE jobs SET status='running', attempts=attempts+1, updated_at=now() "
            "WHERE id=%s AND status IN ('queued','running') RETURNING attempts",
            (job_id,)).fetchone()
    if not row:
        return
    log("job_started", job_id=job_id, attempt=row[0])
    try:
        time.sleep(random.randint(30, 90))  # simulated video generation
        if fail:
            raise RuntimeError("simulated failure")
    except Exception as exc:
        log("job_attempt_failed", job_id=job_id, attempt=row[0], error=str(exc))
        if row[0] >= MAX_ATTEMPTS:
            finish(job_id, "failed", str(exc))
        raise  # lets RQ retry
    finish(job_id, "done")

def reap_forever():
    """Release credits held by abandoned jobs."""
    while True:
        try:
            with db() as conn:
                rows = conn.execute(
                    "SELECT id FROM jobs WHERE "
                    "(status='running' AND updated_at < now() - interval '5 minutes') OR "
                    "(status='queued' AND updated_at < now() - interval '2 hours')").fetchall()
            for (job_id,) in rows:
                finish(job_id, "failed", "abandoned")
        except Exception as exc:
            print("reaper error:", exc, flush=True)
        time.sleep(60)
