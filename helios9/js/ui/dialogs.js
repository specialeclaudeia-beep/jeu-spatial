/* ═══════════════════════════════════════════════════════════
   dialogs.js — système de modales réutilisable
   openModal({title, body, actions}) → ferme sur backdrop / Échap
   ═══════════════════════════════════════════════════════════ */

import { el, escapeHtml } from './dom.js';

const root = () => document.getElementById('modal-root');

let escHandler = null;

/**
 * @param {object} options
 *   title: string · danger?: boolean
 *   body: HTMLElement | string (HTML échappé si chaîne)
 *   actions: [{ label, kind: 'default'|'primary'|'danger', onClick(api) }]
 * @returns {{ close(): void, root: HTMLElement }}
 */
export function openModal({ title, body, actions = [], danger = false }) {
  const overlay = el('div', { class: 'modal-overlay' });
  const modal = el('div', { class: danger ? 'modal modal--danger' : 'modal', role: 'dialog', 'aria-modal': 'true', 'aria-label': title });

  const closeButton = el('button', { class: 'modal-close icon-btn', title: 'Fermer', 'aria-label': 'Fermer' });
  closeButton.innerHTML = '<svg viewBox="0 0 16 16" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" d="M4 4l8 8M12 4l-8 8"/></svg>';

  const head = el('div', { class: 'modal-head' }, [el('span', { class: 'modal-title', text: title }), closeButton]);
  const bodyEl = el('div', { class: 'modal-body' });
  if (typeof body === 'string') bodyEl.innerHTML = body;
  else if (body) bodyEl.append(body);

  const foot = el('div', { class: 'modal-foot' });
  const api = { close, root: overlay };

  for (const action of actions) {
    const btn = el('button', {
      class: `modal-btn ${action.kind === 'primary' ? 'modal-btn--primary' : action.kind === 'danger' ? 'modal-btn--danger' : ''}`,
      type: 'button',
      text: action.label,
    });
    btn.addEventListener('click', () => action.onClick?.(api));
    foot.append(btn);
  }

  modal.append(head, bodyEl, foot);
  overlay.append(modal);
  root().append(overlay);

  closeButton.addEventListener('click', close);
  overlay.addEventListener('mousedown', (event) => { if (event.target === overlay) close(); });

  escHandler = (event) => { if (event.key === 'Escape') close(); };
  document.addEventListener('keydown', escHandler);

  // Focus initial sur l'action principale
  const focusTarget = foot.querySelector('.modal-btn--primary, .modal-btn--danger') ?? foot.querySelector('.modal-btn');
  focusTarget?.focus();

  function close() {
    overlay.remove();
    if (escHandler) document.removeEventListener('keydown', escHandler);
    escHandler = null;
  }

  return api;
}

/** Confirmation simple. Retourne une Promise<boolean>. */
export function confirmDialog({ title, message, confirmLabel = 'Confirmer', danger = false, note = null }) {
  return new Promise((resolve) => {
    const body = el('div');
    body.append(el('p', { text: message }));
    if (note) body.append(el('p', { class: 'modal-note', text: note }));
    openModal({
      title,
      body,
      danger,
      actions: [
        { label: 'Annuler', onClick: ({ close }) => { close(); resolve(false); } },
        { label: confirmLabel, kind: danger ? 'danger' : 'primary', onClick: ({ close }) => { close(); resolve(true); } },
      ],
    });
  });
}

/** Dialogue de création de fichier / dossier. Retourne une Promise<string|null>. */
export function promptNameDialog({ title, label, placeholder, initial = '', validate }) {
  return new Promise((resolve) => {
    const body = el('div');
    const field = el('div', { class: 'modal-field' });
    const input = el('input', { type: 'text', value: initial, placeholder, autocomplete: 'off', spellcheck: 'false' });
    const error = el('div', { class: 'field-error' });
    field.append(el('label', { text: label }), input, error);
    body.append(field);

    const submit = ({ close }) => {
      const value = input.value.trim();
      const problem = validate?.(value);
      if (problem) {
        error.textContent = problem;
        input.classList.add('is-invalid');
        input.focus();
        return;
      }
      close();
      resolve(value);
    };

    const modal = openModal({
      title,
      body,
      actions: [
        { label: 'Annuler', onClick: ({ close }) => { close(); resolve(null); } },
        { label: 'Créer', kind: 'primary', onClick: submit },
      ],
    });
    input.addEventListener('keydown', (event) => { if (event.key === 'Enter') submit(modal); });
    input.focus();
    input.select();
  });
}

export { escapeHtml };
