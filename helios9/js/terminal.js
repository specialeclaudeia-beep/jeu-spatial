/* ═══════════════════════════════════════════════════════════
   terminal.js — panneau de sortie : rendu, effacement,
   masquage, redimensionnement par glisser de la poignée
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { el, clear, escapeHtml } from './ui/dom.js';

let bodyEl = null;
let badgeEl = null;
let zoneEl = null;
let stickToBottom = true;

export function mountTerminal() {
  bodyEl = document.getElementById('terminal-body');
  badgeEl = document.getElementById('terminal-badge');
  zoneEl = document.getElementById('editor-zone');

  document.getElementById('btn-clear-terminal').addEventListener('click', () => store.clearTerminal());
  document.getElementById('btn-hide-terminal').addEventListener('click', () => store.setTerminalVisible(false));
  document.getElementById('terminal-restore').addEventListener('click', () => store.setTerminalVisible(true));

  bodyEl.addEventListener('scroll', () => {
    stickToBottom = bodyEl.scrollHeight - bodyEl.scrollTop - bodyEl.clientHeight < 32;
  });

  applyLayout();
  store.on('terminal', render);
  store.on('layout', applyLayout);
  render();

  mountResizer();
}

/* ── Affichage / masquage / hauteur ─────────────────────── */

function applyLayout() {
  const state = store.getState();
  zoneEl.classList.toggle('terminal-visible', state.terminalVisible);
  zoneEl.style.setProperty('--terminal-h', `${state.terminalHeight}px`);
  document.getElementById('terminal-restore').hidden = state.terminalVisible;
}

function mountResizer() {
  const handle = document.getElementById('terminal-resizer');
  let dragging = false;

  const onMove = (event) => {
    if (!dragging) return;
    const zoneRect = zoneEl.getBoundingClientRect();
    const statusbarHeight = 26;
    const viewportBottom = window.innerHeight - statusbarHeight;
    let height = viewportBottom - event.clientY;
    const max = Math.round(zoneRect.height * 0.72);
    height = Math.max(110, Math.min(height, max));
    store.setTerminalHeight(height);
  };
  const onUp = () => {
    if (!dragging) return;
    dragging = false;
    handle.classList.remove('is-dragging');
    document.body.style.cursor = '';
    window.removeEventListener('pointermove', onMove);
    window.removeEventListener('pointerup', onUp);
  };

  handle.addEventListener('pointerdown', (event) => {
    dragging = true;
    handle.classList.add('is-dragging');
    document.body.style.cursor = 'row-resize';
    handle.setPointerCapture?.(event.pointerId);
    window.addEventListener('pointermove', onMove);
    window.addEventListener('pointerup', onUp);
  });
  handle.addEventListener('keydown', (event) => {
    const state = store.getState();
    if (event.key === 'ArrowUp') { event.preventDefault(); store.setTerminalHeight(state.terminalHeight + 16); }
    if (event.key === 'ArrowDown') { event.preventDefault(); store.setTerminalHeight(Math.max(110, state.terminalHeight - 16)); }
  });
}

/* ── Rendu des lignes ───────────────────────────────────── */

const PREFIX = {
  cmd: '»', out: '', ok: '✓', err: '✕', warn: '!', info: '·', tx: '⤓', machine: '⚙', dim: '',
};

function render() {
  const state = store.getState();
  clear(bodyEl);

  for (const line of state.terminal) {
    const row = el('div', { class: `term-line term-${line.type}` });
    row.append(el('span', { class: 'term-time', text: line.time }));
    const text = el('span', { class: 'term-text' });
    const prefix = PREFIX[line.type] ?? '';
    text.textContent = prefix ? `${prefix} ${line.text}` : line.text;
    row.append(text);
    bodyEl.append(row);
  }

  /* Badge d'erreur : uniquement les diagnostics du programme ouvert
     (« Ligne n — … », crash interne, limite de sécurité simulation),
     pas les lignes de synthèse « ✘ … » ni les refus UPLOAD. */
  const errorCount = state.terminal.filter((l) => l.type === 'err' && /^(Ligne \d+|Erreur interne|Limite de sécurité)/.test(l.text)).length;
  badgeEl.hidden = errorCount === 0;
  badgeEl.textContent = `${errorCount} erreur${errorCount > 1 ? 's' : ''}`;

  if (stickToBottom) bodyEl.scrollTop = bodyEl.scrollHeight;
}
