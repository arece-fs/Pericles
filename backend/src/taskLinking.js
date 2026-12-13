// Tâches confiées à un nom saisi à la main (« sans compte ») : les rattacher au compte de cette personne une fois inscrite.
const norm = (s) => String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().trim();
const wordsKey = (s) => norm(s).split(/[\s-]+/).sort().join(' ');
const firstName = (s) => norm(s).split(/\s+/)[0];

// Même personne : nom complet (casse, accents et ordre ignorés), ou prénom seul s'il ne désigne aucun autre compte
function isSamePerson(name, fullName, otherNames = []) {
  if (!norm(name)) return false;
  if (wordsKey(name) === wordsKey(fullName)) return true;
  return norm(name) === firstName(fullName) && !otherNames.some((o) => firstName(o) === norm(name));
}

// Responsables « sans compte » qui portent le nom du membre (hors tâches où son compte est déjà responsable)
async function findTaskMatches(db, user) {
  const { rows: others } = await db.query('SELECT full_name FROM users WHERE id <> $1', [user.id]);
  const { rows } = await db.query(
    `SELECT a.id AS assignee_id, a.name, t.id, t.title, t.status
       FROM task_assignees a JOIN tasks t ON t.id = a.task_id
      WHERE a.user_id IS NULL
        AND NOT EXISTS (SELECT 1 FROM task_assignees x WHERE x.task_id = t.id AND x.user_id = $1)
      ORDER BY (t.status = 'done'), t.id, a.position`,
    [user.id]
  );
  const otherNames = others.map((o) => o.full_name);
  return rows.filter((r) => isSamePerson(r.name, user.full_name, otherNames));
}

// Rattache les tâches choisies, sans mail d'assignation ; renvoie leur nombre
async function linkTasks(client, user, taskIds) {
  const matches = (await findTaskMatches(client, user)).filter((m) => taskIds.includes(m.id));
  let linked = 0;
  const seen = new Set();
  for (const m of matches) {
    if (seen.has(m.id)) {
      // Deux fois la même personne sur la tâche (« Briac » et « Briac Hirou ») : une seule ligne par compte
      await client.query('DELETE FROM task_assignees WHERE id = $1 AND user_id IS NULL', [m.assignee_id]);
      continue;
    }
    seen.add(m.id);
    const { rowCount } = await client.query(
      'UPDATE task_assignees SET user_id = $2, name = NULL WHERE id = $1 AND user_id IS NULL',
      [m.assignee_id, user.id]
    );
    linked += rowCount;
  }
  return linked;
}

module.exports = { isSamePerson, findTaskMatches, linkTasks };
