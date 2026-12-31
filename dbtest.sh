#!/usr/bin/env bash
# Database isolation test: runs queries with the API container's own login
sudo docker compose exec -T api python - <<'PY'
import tasks
def run(label, q):
    try:
        with tasks.db() as c:
            cur = c.execute(q)
            print(label, "->", cur.fetchall() if cur.description else "ALLOWED")
            c.rollback()
    except Exception as e:
        print(label, "-> BLOCKED:", str(e).splitlines()[0])
run("login, superuser", "SELECT current_user, rolsuper FROM pg_roles WHERE rolname=current_user")
run("users visible without API key", "SELECT count(*) FROM users")
run("jobs visible without API key", "SELECT count(*) FROM jobs")
run("give myself credits", "UPDATE users SET credits=999999")
run("delete jobs", "DELETE FROM jobs")
PY
