import { useState } from 'react';
import api, { errorMessage } from '../api';
import { TASK_STATUS_LABEL } from '../taskConfig';
import Modal from './Modal';

// Après la validation d'un compte : tâches du Kanban confiées à ce nom « sans compte », à rattacher au membre
export default function LinkTasksDialog({ member, tasks, onClose }) {
  const [selected, setSelected] = useState(() => new Set(tasks.map((t) => t.id)));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const toggle = (id) =>
    setSelected((prev) => {
      const next = new Set(prev);
      if (!next.delete(id)) next.add(id);
      return next;
    });

  const handleSubmit = async (e) => {
    e.preventDefault();
    setBusy(true);
    setError('');
    try {
      await api.post(`/annuaire/members/${member.id}/link-tasks`, { taskIds: [...selected] });
      onClose();
    } catch (err) {
      setError(errorMessage(err, 'Impossible de rattacher les tâches'));
      setBusy(false);
    }
  };

  return (
    <Modal onClose={onClose} busy={busy} labelledBy="link-tasks-title" describedBy="link-tasks-desc">
      <h2 id="link-tasks-title">Rattacher ses tâches</h2>
      <p id="link-tasks-desc">
        Le compte de <strong>{member.fullName}</strong> est validé. Ces tâches du Kanban sont à son nom, mais sans compte.
        Décoche celles qui concernent quelqu’un d’autre. Aucun mail ne sera envoyé.
      </p>
      <form className="form" onSubmit={handleSubmit}>
        {tasks.map((t) => (
          <label key={t.id} className="checkbox-line">
            <input type="checkbox" checked={selected.has(t.id)} onChange={() => toggle(t.id)} disabled={busy} />
            <span>
              {t.title}{' '}
              <span className="muted small">
                {TASK_STATUS_LABEL[t.status]} · au nom de « {t.name} »
              </span>
            </span>
          </label>
        ))}
        {error && <div role="alert" className="alert alert-error">{error}</div>}
        <div className="modal-actions">
          <span className="spacer" />
          <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
            Ne pas rattacher
          </button>
          <button type="submit" className="btn btn-primary" disabled={busy || selected.size === 0}>
            {busy ? 'Rattachement…' : `Rattacher (${selected.size})`}
          </button>
        </div>
      </form>
    </Modal>
  );
}
