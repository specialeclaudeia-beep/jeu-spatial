/* ═══════════════════════════════════════════════════════════
   uploader.js — UPLOAD (installation réelle côté simulation)
   ───────────────────────────────────────────────────────────
   • Enregistre le tampon courant avant transfert (comme un IDE réel).
   • Programme local    → seule la machine propriétaire est mise à jour.
   • Programme partagé  → confirmation, puis diffusion à TOUTES les
     machines en ligne qui l'exécutent (les hors-ligne sont signalées
     et restent sur leur ancienne version).
   • Les numéros de version installée sont incrémentés et affichés.
   ═══════════════════════════════════════════════════════════ */

import * as store from '../store.js';
import { sleep, escapeHtml } from '../ui/dom.js';
import { openModal } from '../ui/dialogs.js';
import { beginOperation } from './session.js';

const latencyMs = () => Math.round(12 + Math.random() * 26);
const kbytes = (text) => `${(new Blob([text]).size / 1024).toFixed(2)} ko`;

/** Confirmation détaillée pour un déploiement partagé. */
function sharedUploadConfirm(name, nextVersion, onlineTargets, offlineTargets) {
  return new Promise((resolve) => {
    const body = document.createElement('div');
    body.innerHTML = `
      <p>« <code>${escapeHtml(name)}</code> » est un programme <strong>partagé</strong>.
      La version <code>v${nextVersion}</code> sera installée sur <strong>chaque machine en ligne</strong> listée ci-dessous.</p>`;
    const list = document.createElement('div');
    list.className = 'modal-list';
    for (const c of onlineTargets) {
      list.insertAdjacentHTML('beforeend',
        `<div class="modal-list-item"><span>${escapeHtml(c.name)} · ${escapeHtml(c.ip)}</span><span class="st-ok">MIS À JOUR</span></div>`);
    }
    for (const c of offlineTargets) {
      list.insertAdjacentHTML('beforeend',
        `<div class="modal-list-item"><span>${escapeHtml(c.name)} · ${escapeHtml(c.ip)}</span><span class="st-off">HORS LIGNE — IGNORÉE</span></div>`);
    }
    body.append(list);
    const note = document.createElement('p');
    note.className = 'modal-note';
    note.textContent = 'Les postes hors ligne conserveront leur version actuelle ; relancez UPLOAD après leur retour.';
    body.append(note);

    openModal({
      title: 'Déployer sur toutes les machines',
      body,
      actions: [
        { label: 'Annuler', onClick: ({ close }) => { close(); resolve(false); } },
        { label: `Déployer v${nextVersion}`, kind: 'primary', onClick: ({ close }) => { close(); resolve(true); } },
      ],
    });
  });
}

export async function uploadActiveFile() {
  const context = store.getActiveFileContext();
  if (!context) {
    store.printLine('warn', 'UPLOAD — aucun fichier ouvert.');
    return false;
  }
  const { node, scope, owner, id } = context;
  const name = node.name;
  const source = store.getBuffer(id) ?? '';
  const nextVersion = (node.installedVersion ?? 0) + 1;

  const allComputers = store.getState().computers;
  // Programme partagé : on cible les machines qui l'exécutent déjà ;
  // s'il n'est installé nulle part, c'est la diffusion initiale (tout le réseau).
  const runners = new Set(node.installedOn ?? []);
  const targets = scope === 'shared'
    ? (runners.size ? allComputers.filter((c) => runners.has(c.id)) : allComputers)
    : [owner];
  const online = targets.filter((c) => c && c.status !== 'offline');
  const offline = targets.filter((c) => !c || c.status === 'offline');

  /* Machine propriétaire hors ligne → transfert impossible (TEST reste utilisable) */
  if (scope === 'local' && (!owner || owner.status === 'offline')) {
    store.printLine('err', `UPLOAD refusé — ${owner?.name ?? 'machine'} est hors ligne. Le canal de déploiement est indisponible.`);
    store.printLine('info', 'TEST (simulation) reste disponible. Le programme installé n’a pas été modifié.');
    return false;
  }

  /* Confirmation explicite pour un programme partagé multi-machines */
  if (scope === 'shared') {
    if (online.length === 0) {
      store.printLine('err', 'UPLOAD refusé — aucun poste exécutant ce programme partagé n’est en ligne.');
      return false;
    }
    const confirmed = await sharedUploadConfirm(name, nextVersion, online, offline);
    if (!confirmed) {
      store.printLine('dim', 'Upload annulé — aucune machine n’a été modifiée.');
      return false;
    }
  }

  /* Un upload implique l'enregistrement du tampon courant */
  store.saveBuffer(id);
  store.printLine('cmd', `upload ${name} → v${nextVersion} · ${scope === 'shared' ? `diffusion réseau (${online.map((c) => c.name).join(', ')})` : `installation locale ${owner.name}`}`);
  store.printLine('dim', '─'.repeat(58));

  const session = beginOperation('upload');
  store.setUploading(true);
  const size = kbytes(source);
  const deployed = [];

  try {
    for (const target of online) {
      store.printLine('dim', `Connexion à ${target.ip}:${target.port}…`);
      await sleep(NEW_SLEEP(), session.signal);
      if (target.status === 'degraded') {
        store.printLine('warn', `Canal établi avec pertes (${latencyMs() + 40} ms, retransmissions actives).`);
      } else {
        store.printLine('dim', `Canal chiffré établi (${latencyMs()} ms).`);
      }
      store.printLine('dim', `Transfert de ${name} (${size})…`);
      await sleep(NEW_SLEEP(340), session.signal);
      await sleep(120, session.signal);
      store.printLine('ok', `${name} v${nextVersion} déployé sur ${target.name} (${target.ip}).`);
      deployed.push(target.id);
    }
    for (const target of offline) {
      store.printLine('warn', `${target.name} (${target.ip}) injoignable — ignorée, conserve v${node.installedVersion ?? 0}.`);
    }
    store.printLine('dim', 'Vérification d’intégrité (SHA-256)… OK');
    await sleep(140, session.signal);

    const label = scope === 'shared'
      ? `diffusion terminée — ${deployed.length} machine(s) à jour (v${nextVersion})`
      : `programme installé sur ${owner.name} — v${nextVersion}`;
    store.printLine('ok', `✔ UPLOAD réussi — ${label}.`);
    if (scope === 'shared') {
      store.printLine('info', 'Toutes les machines partageant ce programme exécutent désormais la nouvelle version.');
    }

    store.markInstalled(id, deployed);
    return true;
  } catch (error) {
    if (error?.name === 'AbortError') {
      store.printLine('warn', 'Upload interrompu par l’utilisateur (STOP).');
      store.printLine('info', `Machines mises à jour avant l’arrêt : ${deployed.length ? deployed.map((i) => store.getComputerById(i)?.name ?? i).join(', ') : 'aucune'}. Vérifiez les versions installées avant de relancer.`);
      return false;
    }
    store.printLine('err', `Échec de l’upload : ${error?.message ?? error}`);
    return false;
  } finally {
    store.setUploading(false);
    session.end();
  }
}

/* Petit helper : durée pseudo-aléatoire bornée, isolé pour la lisibilité */
function NEW_SLEEP(base = 220) {
  return base + Math.random() * 160;
}
