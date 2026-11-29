/* ═══════════════════════════════════════════════════════════
   topbar.js — TEST / UPLOAD / STOP / ADD NEW FILE
   États actifs/inactifs cohérents avec l'état de l'application.
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';

export function mountTopbar({ onTest, onUpload, onStop, onNewFile, onAtelier }) {
  const btnTest = document.getElementById('btn-test');
  const btnUpload = document.getElementById('btn-upload');
  const btnStop = document.getElementById('btn-stop');
  const btnNewFile = document.getElementById('btn-new-file');
  const btnAtelier = document.getElementById('btn-atelier');
  const linkEl = document.getElementById('tb-link');
  const linkText = linkEl.querySelector('.tb-link-text');
  const clockEl = document.getElementById('tb-clock');

  btnTest.addEventListener('click', onTest);
  btnUpload.addEventListener('click', onUpload);
  btnStop.addEventListener('click', onStop);
  btnNewFile.addEventListener('click', onNewFile);
  btnAtelier?.addEventListener('click', onAtelier);

  /* ── Horloge du vaisseau (UTC) ── */
  const pad = (n) => String(n).padStart(2, '0');
  const tick = () => {
    const now = new Date();
    clockEl.textContent = `${pad(now.getUTCHours())}:${pad(now.getUTCMinutes())}:${pad(now.getUTCSeconds())}`;
    clockEl.title = 'Heure du vaisseau (UTC)';
  };
  tick();
  setInterval(tick, 1000);

  /* ── États des boutons ── */
  const updateButtons = () => {
    const state = store.getState();
    const busy = state.running || state.uploading;
    const hasFile = Boolean(store.getActiveFileContext());

    btnTest.disabled = busy || !hasFile;
    btnUpload.disabled = busy || !hasFile;
    btnStop.disabled = !busy;
    btnStop.classList.toggle('is-armed', busy);
    btnNewFile.disabled = false;
    if (btnAtelier) btnAtelier.disabled = false;   /* toujours accessible */
  };

  /* ── Liaison vaisseau : reflète l'état de la machine active ── */
  const updateLink = () => {
    const computer = store.getActiveComputer();
    linkEl.classList.remove('is-degraded', 'is-offline');
    if (!computer) return;
    if (computer.status === 'degraded') {
      linkEl.classList.add('is-degraded');
      linkText.textContent = 'LIAISON DÉGRADÉE';
      linkEl.title = `Paquets perdus vers ${computer.name} — le débit est réduit`;
    } else if (computer.status === 'offline') {
      linkEl.classList.add('is-offline');
      linkText.textContent = 'AUCUNE LIAISON';
      linkEl.title = `${computer.name} injoignable — UPLOAD impossible, TEST toujours disponible`;
    } else {
      linkText.textContent = 'LIAISON NOMINALE';
      linkEl.title = `Canal stable avec ${computer.name} (${computer.ip})`;
    }
  };

  store.on('runState', updateButtons);
  store.on('tabs', updateButtons);
  store.on('computers', () => { updateButtons(); updateLink(); });
  store.on('statusbar', updateButtons);

  updateButtons();
  updateLink();
}
