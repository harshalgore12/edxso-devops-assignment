"""One-off setup, run as the database owner: tables, roles, grants, row level security."""
import os, time
import psycopg
from psycopg import sql

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
  id text PRIMARY KEY, api_key text UNIQUE NOT NULL,
  credits int NOT NULL CHECK (credits >= 0),
  reserved int NOT NULL DEFAULT 0 CHECK (reserved >= 0));
CREATE TABLE IF NOT EXISTS jobs (
  id uuid PRIMARY KEY, user_id text NOT NULL REFERENCES users(id),
  idem_key text NOT NULL, status text NOT NULL DEFAULT 'queued',
  attempts int NOT NULL DEFAULT 0, error text,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, idem_key));
"""

SECURITY = """
REVOKE ALL ON users, jobs FROM studio_api, studio_worker;
GRANT USAGE ON SCHEMA public TO studio_api, studio_worker;
GRANT SELECT ON users, jobs TO studio_api, studio_worker;
GRANT INSERT (id, user_id, idem_key) ON jobs TO studio_api;
GRANT UPDATE (status, error, updated_at) ON jobs TO studio_api;
GRANT UPDATE (reserved) ON users TO studio_api;
GRANT UPDATE (status, attempts, error, updated_at) ON jobs TO studio_worker;
GRANT UPDATE (credits, reserved) ON users TO studio_worker;

ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE jobs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS api_users ON users;
DROP POLICY IF EXISTS api_jobs ON jobs;
DROP POLICY IF EXISTS worker_users ON users;
DROP POLICY IF EXISTS worker_jobs ON jobs;
CREATE POLICY api_users ON users TO studio_api USING (
  api_key = current_setting('app.api_key', true) OR id = current_setting('app.user_id', true));
CREATE POLICY api_jobs ON jobs TO studio_api USING (user_id = current_setting('app.user_id', true));
CREATE POLICY worker_users ON users TO studio_worker USING (true);
CREATE POLICY worker_jobs ON jobs TO studio_worker USING (true);

-- metrics need totals only, never rows
CREATE OR REPLACE FUNCTION job_counts() RETURNS TABLE(status text, total bigint)
LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp
AS 'SELECT status, count(*) FROM jobs GROUP BY status';
REVOKE ALL ON FUNCTION job_counts() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION job_counts() TO studio_api;
"""

def migrate(conn):
    conn.execute(SCHEMA)
    for role, env in (("studio_api", "API_DB_PASSWORD"), ("studio_worker", "WORKER_DB_PASSWORD")):
        if not conn.execute("SELECT 1 FROM pg_roles WHERE rolname=%s", (role,)).fetchone():
            conn.execute(sql.SQL("CREATE ROLE {}").format(sql.Identifier(role)))
        conn.execute(sql.SQL("ALTER ROLE {} LOGIN NOSUPERUSER NOBYPASSRLS PASSWORD {}").format(
            sql.Identifier(role), sql.Literal(os.environ[env])))
    conn.execute(SECURITY)
    for user, env in (("alice", "ALICE_KEY"), ("bob", "BOB_KEY")):
        conn.execute("INSERT INTO users (id, api_key, credits) VALUES (%s,%s,100) "
                     "ON CONFLICT (id) DO NOTHING", (user, os.environ[env]))

if __name__ == "__main__":
    for _ in range(30):
        try:
            with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
                migrate(conn)
            print("database ready")
            break
        except psycopg.OperationalError as exc:
            print("waiting for database:", exc, flush=True)
            time.sleep(2)
    else:
        raise SystemExit("database not ready")
