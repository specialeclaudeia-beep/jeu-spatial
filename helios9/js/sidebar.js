/* ═══════════════════════════════════════════════════════════
   sidebar.js — panneau ordinateur : identité, composants,
   commandes HEL-Lang cliquables (insertion dans l'éditeur)
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { el, clear, escapeHtml } from './ui/dom.js';
import { icon } from './ui/icons.js';
import { COMMAND_GROUPS } from './lang/spec.js';
import { insertSnippet, getActiveFileId } from './editor.js';

export function mountSidebar() {
  renderComputerCard();
  fillComputerSelect();
  renderCommands();
  mountCommandsToggle();

  store.on('computers', () => {
    renderComputerCard();
    fillComputerSelect();
  });
}

/* ── Carte ordinateur ──────────────────────────────────── */

const STATUS_LABEL = { online: 'Connecté', degraded: 'Lien dégradé', offline: 'Hors ligne' };

function renderComputerCard() {
  const computer = store.getActiveComputer();
  if (!computer) return;

  const card = document.getElementById('computer-card');
  card.classList.remove('is-online', 'is-degraded', 'is-offline');
  card.classList.add(`is-${computer.status}`);

  document.getElementById('computer-name').textContent = computer.name;
  document.getElementById('computer-role').textContent = `${computer.role} · ${computer.model}`;
  document.getElementById('computer-ip').textContent = computer.ip;
  document.getElementById('computer-port').textContent = `:${computer.port}`;
  document.getElementById('computer-uptime').textContent = computer.uptime === '—' ? 'poste muet' : `up ${computer.uptime}`;

  const dot = document.getElementById('status-dot');
  dot.className = `status-dot is-${computer.status}`;
  const statusText = document.getElementById('status-text');
  statusText.textContent = computer.statusNote ?? STATUS_LABEL[computer.status];

  renderComponents(computer);
}

function renderComponents(computer) {
  const list = document.getElementById('component-list');
  clear(list);
  document.getElementById('components-count').textContent = String(computer.components.length);

  for (const component of computer.components) {
    const state = component.state === 'ok' ? 'ok' : component.state === 'warn' ? 'warn' : 'off';
    const item = el('li', { class: `component-item is-${state}`, title: `${component.name} — ${component.note ?? ''}` });
    const iconWrap = el('span', { class: 'component-icon', html: icon(component.icon) });
    item.append(iconWrap, el('span', { class: 'component-name', text: component.name }));
    item.append(el('span', { class: 'component-state', text: component.note ?? state }));
    list.append(item);
  }
}

function fillComputerSelect() {
  const select = document.getElementById('computer-select');
  const current = store.getState().activeComputerId;
  clear(select);
  for (const computer of store.getState().computers) {
    const glyph = computer.status === 'online' ? '●' : computer.status === 'degraded' ? '◐' : '○';
    const option = el('option', { value: computer.id, text: `${glyph} ${computer.name} — ${computer.ip}` });
    select.append(option);
  }
  select.value = current;
  if (!select.dataset.bound) {
    select.dataset.bound = '1';
    select.addEventListener('change', () => store.selectComputer(select.value));
  }
}

/* ── Commandes HEL-Lang (clic = insertion) ──────────────── */

function renderCommands() {
  const panel = document.getElementById('commands-panel');
  clear(panel);

  for (const group of COMMAND_GROUPS) {
    const groupEl = el('div', { class: 'cmd-group', 'data-group': group.id });
    const head = el('button', { class: 'cmd-group-head', type: 'button', 'aria-expanded': 'true' });
    head.innerHTML = `<svg class="chev" viewBox="0 0 16 16" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="M5 6l3 3 3-3"/></svg><span>${escapeHtml(group.label)}</span>`;
    head.addEventListener('click', () => {
      const collapsed = groupEl.classList.toggle('is-closed');
      head.setAttribute('aria-expanded', String(!collapsed));
    });

    const body = el('div', { class: 'cmd-group-body' });
    for (const command of group.items) {
      const button = el('button', { class: 'cmd-item', type: 'button', title: `Insérer : ${command.sig}` });
      button.append(
        el('span', { class: 'cmd-sig', text: command.sig }),
        el('span', { class: 'cmd-desc', text: command.desc }),
      );
      button.addEventListener('click', () => {
        if (!getActiveFileId()) {
          store.printLine('warn', 'Ouvrez ou créez un fichier .program pour insérer une commande.');
          return;
        }
        insertSnippet(command.template);
      });
      body.append(button);
    }
    groupEl.append(head, body);
    panel.append(groupEl);
  }
}

function mountCommandsToggle() {
  const toggle = document.getElementById('commands-toggle');
  const panel = document.getElementById('commands-panel');
  toggle.addEventListener('click', () => {
    const expanded = toggle.getAttribute('aria-expanded') === 'true';
    toggle.setAttribute('aria-expanded', String(!expanded));
    panel.classList.toggle('is-collapsed', expanded);
  });
}
