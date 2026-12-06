#!/usr/bin/env bash
# Visibilité du Kanban sur la PREVIEW : un niveau 1 ne voit que ses tâches (responsable ou auteur), le niveau 2 et le bureau toutes
cd ~/arece-preview
C="docker compose -p arece-preview -f docker-compose.preview.yml"
sql() { $C exec -T postgres psql -U arece -d arece_db -tAc "$1" </dev/null; }
H=http://127.0.0.1:8081

echo "--- tests automatiques"
$C exec -T backend npm test 2>&1 </dev/null | grep -E "^# (tests|pass|fail)|^not ok|ℹ (tests|pass|fail)"

B=$(sql "SELECT id FROM users WHERE is_bureau AND status <> 'prospect' ORDER BY id LIMIT 1")
L1=$(sql "SELECT id FROM users WHERE status='active' AND NOT is_bureau ORDER BY id LIMIT 1")
L2=$(sql "SELECT id FROM users WHERE status='active' AND NOT is_bureau ORDER BY id OFFSET 1 LIMIT 1")
sql "UPDATE users SET level=1 WHERE id=$L1; UPDATE users SET level=2 WHERE id=$L2" >/dev/null
jwt() { $C exec -T backend node -e "require('./src/auth').issueToken($1).then(t=>{console.log(t);process.exit(0)})" </dev/null; }
JB=$(jwt $B); J1=$(jwt $L1); J2=$(jwt $L2)
api() { curl -s -X "$2" "$H/api$3" -H "Authorization: Bearer $1" -H 'content-type: application/json' ${4:+-d "$4"}; }
code() { curl -s -o /dev/null -w '%{http_code}' -X "$2" "$H/api$3" -H "Authorization: Bearer $1" -H 'content-type: application/json' ${4:+-d "$4"}; }
idof() { python3 -c "import sys,json;print(json.load(sys.stdin)['task']['id'])"; }
ids() { api "$1" GET /tasks | python3 -c "import sys,json;d=json.load(sys.stdin);print(len(d['tasks']), d['viewAll'], sorted(t['id'] for t in d['tasks'] if t['title'].startswith('TEST vis')))"; }

echo "--- tâches de test (créées par le bureau)"
X=$(api "$JB" POST /tasks '{"title":"TEST vis X : personne","status":"done"}' | idof)
W=$(api "$JB" POST /tasks "{\"title\":\"TEST vis W : échéance proche\",\"dueDate\":\"$(date -d '+2 days' +%F)\"}" | idof)
Y=$(api "$JB" POST /tasks "{\"title\":\"TEST vis Y : L1 responsable\",\"assignees\":[{\"userId\":$L1}]}" | idof)
Z=$(api "$J1" POST /tasks '{"title":"TEST vis Z : créée par L1"}' | idof)
api "$JB" POST /tasks/$X/comments '{"body":"commentaire caché"}' >/dev/null
echo "   X=$X W=$W Y=$Y Z=$Z ; total en base : $(sql "SELECT COUNT(*) FROM tasks")"

echo "--- GET /tasks (nombre, viewAll, tâches TEST visibles)"
echo "   bureau : $(ids "$JB")"
echo "   niveau 2 : $(ids "$J2")"
echo "   niveau 1 : $(ids "$J1")   (attendu : Y et Z seulement)"

echo "--- niveau 1 sur une tâche qu'il ne voit pas (attendu 404)"
echo "   PATCH : $(code "$J1" PATCH /tasks/$X '{"title":"piraté"}') ; titre en base : $(sql "SELECT title FROM tasks WHERE id=$X")"
echo "   lire les commentaires : $(code "$J1" GET /tasks/$X/comments)"
echo "   commenter : $(code "$J1" POST /tasks/$X/comments '{"body":"intrus"}') ; commentaires de X : $(sql "SELECT COUNT(*) FROM task_comments WHERE task_id=$X")"
echo "   supprimer : $(code "$J1" DELETE /tasks/$X) (403 attendu : ni auteur ni bureau)"
echo "--- niveau 1 sur ses tâches (attendu 200 / 201)"
echo "   PATCH Y : $(code "$J1" PATCH /tasks/$Y '{"status":"doing"}') ; commenter Y : $(code "$J1" POST /tasks/$Y/comments '{"body":"ok"}') ; lire : $(code "$J1" GET /tasks/$Y/comments)"
echo "--- niveau 2 modifie X : $(code "$J2" PATCH /tasks/$X '{"priority":"high"}')"

echo "--- accueil : le bureau voit W et X, le niveau 1 seulement les siennes"
api "$JB" GET /accueil | python3 -c "import sys,json;d=json.dumps(json.load(sys.stdin),ensure_ascii=False);print('   bureau voit W :', 'TEST vis W' in d, '; X :', 'TEST vis X' in d)"

api "$J1" GET /accueil | python3 -c "
import sys,json
d=json.load(sys.stdin)
def walk(o):
    if isinstance(o,dict):
        if 'title' in o and str(o.get('title','')).startswith('TEST vis'): yield o['title']
        for v in o.values(): yield from walk(v)
    elif isinstance(o,list):
        for v in o: yield from walk(v)
print('   tâches TEST vues :', sorted(set(walk(d))), '; stats :', json.dumps(d.get('stats',{}).get('tasks')))
" 2>&1 | head -3

echo "--- nettoyage"
for t in $X $W $Y $Z; do api "$JB" DELETE /tasks/$t >/dev/null; done
echo "   tâches TEST restantes : $(sql "SELECT COUNT(*) FROM tasks WHERE title LIKE 'TEST vis%'")"
$C logs --tail 80 backend 2>&1 | grep -iE "error|erreur" | tail -3
echo "TEST TERMINE"
