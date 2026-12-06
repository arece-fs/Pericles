// Kanban : le bureau et les niveaux 2 voient toutes les tâches, un niveau 1 seulement les siennes (responsable ou auteur)
const test = require('node:test');
const assert = require('node:assert/strict');
process.env.JWT_SECRET ||= 'secret_de_test';
const { canViewAllTasks, taskViewer } = require('../src/auth');

test('qui voit toutes les tâches', () => {
  assert.equal(canViewAllTasks({ id: 1, level: 1, is_bureau: true }), true);
  assert.equal(canViewAllTasks({ id: 2, level: 2, is_bureau: false }), true);
  assert.equal(canViewAllTasks({ id: 3, level: '2', is_bureau: false }), true);
  assert.equal(canViewAllTasks({ id: 4, level: 1, is_bureau: false }), false);
  assert.equal(canViewAllTasks(undefined), false);
});

test('filtre SQL : NULL pour qui voit tout, sinon son id', () => {
  assert.equal(taskViewer({ id: 2, level: 2 }), null);
  assert.equal(taskViewer({ id: 4, level: 1 }), 4);
});
