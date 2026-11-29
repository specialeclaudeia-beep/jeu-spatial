/* ═══════════════════════════════════════════════════════════
   statusbar.js — barre de statut inférieure
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';

export function mountStatusbar() {
  const computerEl = document.getElementById('sb-computer');
  const pathEl = document.getElementById('sb-path');
  const dirtyEl = document.getElementById('sb-dirty');
  const installedEl = document.getElementById('sb-installed');

  const update = () => {
    const computer = store.getActiveComputer();
    computerEl.textContent = computer ? `${computer.name} · ${computer.ip}:${computer.port}` : '—';

    const context = store.getActiveFileContext();
    if (!context) {
      pathEl.textContent = 'Aucun fichier ouvert';
      dirtyEl.textContent = '';
      installedEl.textContent = '—';
      return;
    }
    pathEl.textContent = store.filePath(context.id);

    if (store.isDirty(context.id)) {
      dirtyEl.textContent = '● modifié';
      dirtyEl.classList.remove('is-clean');
    } else {
      dirtyEl.textContent = 'enregistré';
      dirtyEl.classList.add('is-clean');
    }

    const v = context.node.installedVersion ?? 0;
    const scope = context.scope === 'shared' ? 'réseau' : 'local';
    installedEl.textContent = v > 0 ? `installé v${v} (${scope})` : `jamais installé (${scope})`;
  };

  store.on('statusbar', update);
  store.on('tabs', update);
  store.on('tree', update);
  store.on('computers', update);
  update();
}
