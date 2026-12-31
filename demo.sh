
source .env
URL=http://localhost:8000
RUN=$(date +%s)
title(){ printf '\n\033[1;36m=== %s ===\033[0m\n' "$1"; }
balance(){ curl -s $URL/api/me -H "X-API-Key: $ALICE_KEY"; echo; }
create(){ curl -s -X POST $URL/api/generate -H "X-API-Key: $ALICE_KEY" -H "Idempotency-Key: $1" -H "Content-Type: application/json" -d "$2"; echo; }
status(){ id=$(echo "$1" | cut -d'"' -f4); curl -s $URL/api/jobs/$id -H "X-API-Key: $ALICE_KEY"; echo; }

title "1. Containers"; sudo docker compose ps --format 'table {{.Service}}\t{{.Status}}'
title "2. Balance before"; balance
title "3. Normal job"; A=$(create ok-$RUN '{"prompt":"test ad"}'); echo "$A"
title "4. Failing job"; B=$(create fail-$RUN '{"prompt":"fail test","fail":true}'); echo "$B"
title "5. Same request twice (same job_id)"; C=$(create dup-$RUN '{"prompt":"dup"}'); echo "$C"; create dup-$RUN '{"prompt":"dup"}'
title "6. Credits held"; balance
title "Waiting for jobs (up to 8 min)"
while ! balance | grep -q '"reserved":0'; do printf '.'; sleep 10; done; echo
title "7. Normal job result"; status "$A"
title "8. Failed job result"; status "$B"
title "9. Balance after (2 less than before)"; balance


