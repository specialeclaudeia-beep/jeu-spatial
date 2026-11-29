/* ═══════════════════════════════════════════════════════════
   tabs.js — barre d'onglets de l'éditeur
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { el, clear, escapeHtml } from './ui/dom.js';
import { icon } from './ui/icons.js';
import { closeFileWithConfirm } from './ui/fileActions.js';

export function mountTabs() {
  const host = document.getElementById('tabs');

  const render = () => {
    clear(host);
    const state = store.getState();
    const open = store.getOpenFiles();

    for (const { id, node, scope } of open) {
      const isActive = state.activeFileId === id;
      const dirty = store.isDirty(id);
      const tab = el('div', {
        class: ['tab', scope === 'shared' ? 'is-shared' : '', isActive ? 'is-active' : ''].join(' ').trim(),
        role: 'tab',
        tabindex: '0',
        'aria-selected': String(isActive),
        title: store.filePath(id),
      });

      const iconWrap = el('span', { class: 'tab-icon', html: icon(scope === 'shared' ? 'fileShared' : 'fileLocal') });
      tab.append(iconWrap, el('span', { class: 'tab-name', text: node.name }));

      if (dirty) tab.append(el('span', { class: 'tab-dirty', title: 'Modifications non enregistrées' }));

      const closeBtn = el('button', {
        class: 'tab-close',
        title: 'Fermer l’onglet',
        'aria-label': `Fermer ${node.name}`,
      });
      closeBtn.textContent = '×';
      closeBtn.addEventListener('click', (event) => {
        event.stopPropagation();
        closeFileWithConfirm(id);
      });
      tab.append(closeBtn);

      tab.addEventListener('click', (event) => {
        if (event.target === closeBtn) return;
        store.setActiveFile(id);
      });
      tab.addEventListener('auxclick', (event) => {
        if (event.button === 1) { event.preventDefault(); closeFileWithConfirm(id); }
      });
      tab.addEventListener('keydown', (event) => {
        if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); store.setActiveFile(id); }
        if (event.key === 'Delete') { event.preventDefault(); closeFileWithConfirm(id); }
      });

      host.append(tab);
    }
  };

  store.on('tabs', render);
  store.on('tree', render);
  render();
}
