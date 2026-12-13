#!/usr/bin/env bash
# Rattachement des tâches « sans compte » à un nouveau membre, sur la PREVIEW
cd ~/arece-preview
C="docker compose -p arece-preview -f docker-compose.preview.yml"
sql() { $C exec -T postgres psql -U arece -d arece_db -qtAc "$1" </dev/null; }
H=http://127.0.0.1:8081/api
jwt() { $C exec -T backend node -e "require('./src/auth').issueToken($1).then(t=>{console.log(t);process.exit(0)})" </dev/null; }
api() { curl -s -X "$2" "$H$3" -H "Authorization: Bearer $1" -H 'content-type: application/json' ${4:+-d "$4"}; }
code() { curl -s -o /dev/null -w '%{http_code}' -X "$2" "$H$3" -H "Authorization: Bearer $1" -H 'content-type: application/json' ${4:+-d "$4"}; }
idof() { python3 -c "import sys,json;print(json.load(sys.stdin)['task']['id'])"; }
show() { sql "SELECT string_agg(COALESCE('compte ' || (user_id = $N)::text, name), ' ; ' ORDER BY position) FROM task_assignees WHERE task_id=$1"; }

echo "--- tests automatiques"
$C exec -T backend npm test 2>&1 </dev/null | grep -E "^# (tests|pass|fail)|^not ok|ℹ (tests|pass|fail)"

B=$(sql "SELECT id FROM users WHERE is_bureau AND status <> 'prospect' ORDER BY id LIMIT 1")
M=$(sql "SELECT id FROM users WHERE status='active' AND NOT is_bureau ORDER BY id LIMIT 1")
sql "DELETE FROM users WHERE email='zelie.rattache@example.org'"
N=$(sql "INSERT INTO users (email, password_hash, full_name, status) VALUES ('zelie.rattache@example.org', 'x', 'Zélie TESTRATTACHE', 'prospect') RETURNING id")
JB=$(jwt $B); JM=$(jwt $M)
T1=$(api "$JB" POST /tasks "{\"title\":\"TEST rat 1\",\"assignees\":[{\"userId\":$M},{\"name\":\"zelie testrattache\"}]}" | idof)
T2=$(api "$JB" POST /tasks '{"title":"TEST rat 2 doublon","assignees":[{"name":"Zélie"},{"name":"Zélie Testrattache"}]}' | idof)
T3=$(api "$JB" POST /tasks '{"title":"TEST rat 3 décochée","assignees":[{"name":"Zélie"}]}' | idof)
T4=$(api "$JB" POST /tasks '{"title":"TEST rat 4 autre personne","assignees":[{"name":"Zélie Autre"}]}' | idof)
P=/annuaire/members/$N
echo "--- refus (attendu 403 403 409 400 400 404 401)"
echo "   $(code "$JM" GET $P/task-matches) $(code "$JM" POST $P/link-tasks "{\"taskIds\":[$T1]}") $(code "$JB" POST $P/link-tasks "{\"taskIds\":[$T1]}") $(code "$JB" POST $P/link-tasks '{"taskIds":[]}') $(code "$JB" POST $P/link-tasks '{"taskIds":["1 OR 1=1"]}') $(code "$JB" GET /annuaire/members/99999999/task-matches) $(code x GET $P/task-matches)"
echo "--- validation : HTTP $(code "$JB" PATCH $P/access '{"status":"active","level":1}')"
echo "   proposées (attendu 1, 2, 3) : $(api "$JB" GET $P/task-matches | python3 -c "import sys,json;print([t['title'] for t in json.load(sys.stdin)['tasks']])")"
OTHERS="SELECT md5(string_agg(a::text, '|' ORDER BY id)) FROM task_assignees a WHERE task_id NOT IN ($T1,$T2)"
AVANT=$(sql "$OTHERS")
echo "--- rattacher 1 et 2, plus 4 qui n'est pas à son nom : $(api "$JB" POST $P/link-tasks "{\"taskIds\":[$T1,$T2,$T4]}") (attendu 2)"
echo "   1 : $(show $T1)"; echo "   2 : $(show $T2)"; echo "   3 : $(show $T3)"; echo "   4 : $(show $T4)"
[ "$AVANT" = "$(sql "$OTHERS")" ] && echo "   autres responsables : INCHANGES" || echo "   autres responsables : MODIFIES"
echo "   le membre (niveau 1) voit : $(api "$(jwt $N)" GET /tasks | python3 -c "import sys,json;print([t['title'] for t in json.load(sys.stdin)['tasks']])")"
echo "--- prénom seul partagé par un autre compte"
sql "INSERT INTO users (email, password_hash, full_name, status) VALUES ('zelie.autre@example.org', 'x', 'Zélie Homonyme', 'active')"
echo "   proposées (attendu aucune) : $(api "$JB" GET $P/task-matches)"
echo "--- nettoyage"
for t in $T1 $T2 $T3 $T4; do api "$JB" DELETE /tasks/$t >/dev/null; done
sql "DELETE FROM users WHERE email IN ('zelie.rattache@example.org','zelie.autre@example.org')"
echo "   restes : $(sql "SELECT COUNT(*) FROM tasks WHERE title LIKE 'TEST rat%'") tâche, $(sql "SELECT COUNT(*) FROM users WHERE email LIKE 'zelie.%@example.org'") compte"
$C logs --since 2m backend 2>&1 | grep -iE "error|erreur" | tail -3
echo "TEST TERMINE"
