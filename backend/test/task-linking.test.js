// Rattachement des tâches « sans compte » à un nouveau membre : qui est reconnu comme la même personne
const test = require('node:test');
const assert = require('node:assert/strict');
const { isSamePerson, linkTasks } = require('../src/taskLinking');

test('nom complet : casse, accents, espaces et ordre ignorés', () => {
  assert.equal(isSamePerson('Pauline Bereau', 'Pauline BEREAU'), true);
  assert.equal(isSamePerson('clement  tirilly', 'Clément Tirilly'), true);
  assert.equal(isSamePerson('HIROU Briac', 'Briac Hirou'), true);
  assert.equal(isSamePerson('Pauline Martin', 'Pauline BEREAU'), false);
  assert.equal(isSamePerson('', 'Pauline BEREAU'), false);
});

test('prénom seul : seulement si aucun autre compte ne le porte', () => {
  assert.equal(isSamePerson('Briac', 'Briac Hirou', ['Pauline BEREAU']), true);
  assert.equal(isSamePerson('Pierre', 'Pierre Vuillemin', ['Pierre SIMOND']), false);
  assert.equal(isSamePerson('Hirou', 'Briac Hirou'), false);
  assert.equal(isSamePerson('Jean', 'Jean-Baptiste Petit'), false);
});

test('une tâche non choisie n’est pas touchée, un doublon ne donne qu’une ligne', async () => {
  const writes = [];
  const client = {
    query: async (sql, params) => {
      if (sql.startsWith('SELECT full_name')) return { rows: [] };
      if (sql.startsWith('SELECT a.id')) {
        return {
          rows: [
            { assignee_id: 1, name: 'Briac', id: 10 },
            { assignee_id: 2, name: 'Briac Hirou', id: 10 },
            { assignee_id: 3, name: 'Briac', id: 11 },
            { assignee_id: 4, name: 'Maelle', id: 10 },
          ],
        };
      }
      writes.push([sql.split(' ')[0], params[0]]);
      return { rowCount: 1 };
    },
  };
  assert.equal(await linkTasks(client, { id: 39, full_name: 'Briac Hirou' }, [10]), 1);
  assert.deepEqual(writes, [['UPDATE', 1], ['DELETE', 2]]);
});
