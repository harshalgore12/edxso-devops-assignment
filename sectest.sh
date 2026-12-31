source .env
U=http://localhost:8000
code(){ curl -s -o /dev/null -w '%{http_code}' "$@"; }
ID=$(curl -s -X POST $U/api/generate -H "X-API-Key: $ALICE_KEY" -H "Content-Type: application/json" -d '{"prompt":"private"}' | cut -d'"' -f4)
echo "Alice reads her job: $(code $U/api/jobs/$ID -H "X-API-Key: $ALICE_KEY")"
echo "Bob reads Alice job: $(code $U/api/jobs/$ID -H "X-API-Key: $BOB_KEY")"
echo "Wrong key: $(code $U/api/me -H 'X-API-Key: wrong')"
for p in metrics docs openapi.json; do echo "Public /$p: $(code $U/$p)"; done
echo "100 rapid requests:"
for i in $(seq 100); do code $U/api/me -H "X-API-Key: $ALICE_KEY"; echo; done | sort | uniq -c
