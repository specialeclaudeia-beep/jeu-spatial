/* ═══════════════════════════════════════════════════════════
   explorer.js — explorateur de fichiers (local + partagés)
   Fonctions réelles : créer, ouvrir, renommer, supprimer,
   déplacer par glisser-déposer, développer/réduire les dossiers.
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { el, clear, escapeHtml } from './ui/dom.js';
import { icon } from './ui/icons.js';
import { confirmDialog, promptNameDialog } from './ui/dialogs.js';

let treeHost = null;
let draggedId = null;

export function mountExplorer() {
  treeHost = document.getElementById('explorer-tree');
  store.on('tree', render);
  store.on('computers', render);
  render();
}

/* ── Rendu complet de l'arborescence ────────────────────── */

export function render() {
  if (!treeHost) return;
  clear(treeHost);

  const state = store.getState();
  const computer = store.getActiveComputer();

  treeHost.append(renderSection({
    scope: 'local',
    title: `LOCAUX — ${computer.ip}`,
    iconName: 'zap',
    root: computer.fs,
    count: countFiles(computer.fs),
    sectionId: `section-local-${computer.id}`,
  }));
  treeHost.append(renderSection({
    scope: 'shared',
    title: 'PARTAGÉS — RÉSEAU',
    iconName: 'antenna',
    root: state.sharedRoot,
    count: countFiles(state.sharedRoot),
    sectionId: 'section-shared',
  }));
}

function countFiles(node) {
  let count = node.type === 'file' ? 1 : 0;
  for (const child of node.children ?? []) count += countFiles(child);
  return count;
}

function renderSection({ scope, title, iconName, root, count, sectionId }) {
  const section = el('div', { class: 'tree-section', 'data-scope': scope, 'data-section-id': sectionId });

  const head = el('div', { class: 'tree-section-head' });
  head.innerHTML = `${icon(iconName)}<span>${escapeHtml(title)}</span><span class="tree-section-count">${count} fichier${count > 1 ? 's' : ''}</span>`;

  /* Zone de dépôt sur l'en-tête : déplace le nœud à la racine du scope */
  bindDropZone(head, root.id, scope);
  section.append(head);

  const body = el('div', { class: 'tree-section-body' });
  const rows = root.children.map((child) => renderNode(child, 0, scope));
  if (!rows.length) body.append(el('div', { class: 'tree-empty', text: '— dossier vide —' }));
  else rows.forEach((r) => body.append(r));
  bindDropZone(body, root.id, scope);  // déposer dans le vide = racine
  section.append(body);
  return section;
}

function renderNode(node, depth, scope) {
  const frag = document.createDocumentFragment();
  const state = store.getState();
  const isFolder = node.type === 'folder';
  const expanded = isFolder && store.isExpanded(node.id);
  const selected = state.selectedFolderId === node.id;
  const isOpen = !isFolder && state.openFileIds.includes(node.id);

  const row = el('div', {
    class: [
      'tree-row',
      isFolder ? 'is-folder' : scope === 'shared' ? 'is-file-shared' : 'is-file-local',
      selected ? 'is-selected' : '',
      isOpen ? 'is-open' : '',
    ].join(' ').trim(),
    role: 'treeitem',
    'aria-expanded': isFolder ? String(expanded) : undefined,
    'aria-selected': String(selected || isOpen),
    draggable: 'true',
    tabindex: '0',
    title: isFolder ? node.name : tooltipFor(node, scope),
  });

  /* Guides d'indentation */
  if (depth > 0) {
    const indent = el('span', { class: 'tree-indent' });
    for (let i = 0; i < depth; i++) indent.append(el('i'));
    row.append(indent);
  }

  /* Chevron ou espaceur */
  if (isFolder) {
    const chevron = el('span', { class: 'tree-chev' });
    chevron.innerHTML = icon('chevronRight');
    row.append(chevron);
  } else {
    row.append(el('span', { class: 'tree-spacer' }));
  }

  /* Icône selon la nature du fichier */
  const iconEl = el('span', { class: 'tree-icon' });
  iconEl.innerHTML = isFolder ? icon(expanded ? 'folder' : 'folder') : icon(scope === 'shared' ? 'fileShared' : 'fileLocal');
  row.append(iconEl);

  /* Nom */
  row.append(el('span', { class: 'tree-name', text: node.name }));

  /* Badge version installée */
  if (!isFolder && node.installedVersion > 0) {
    row.append(el('span', { class: 'tree-badge', text: `v${node.installedVersion}`, title: badgeTitle(node, scope) }));
  }

  /* Actions au survol : renommer / supprimer */
  const actions = el('span', { class: 'tree-row-actions' });
  const renameBtn = el('button', { class: 'icon-btn', title: 'Renommer', 'aria-label': `Renommer ${node.name}` });
  renameBtn.innerHTML = icon('pencil');
  renameBtn.addEventListener('click', (event) => { event.stopPropagation(); renameInteractive(node); });
  const deleteBtn = el('button', { class: 'icon-btn icon-btn--danger', title: 'Supprimer', 'aria-label': `Supprimer ${node.name}` });
  deleteBtn.innerHTML = icon('trash');
  deleteBtn.addEventListener('click', (event) => { event.stopPropagation(); deleteInteractive(node); });
  actions.append(renameBtn, deleteBtn);
  row.append(actions);

  /* Interactions */
  row.addEventListener('click', () => {
    if (isFolder) {
      store.toggleFolder(node.id);
      store.selectFolder(node.id);
    } else {
      store.openFile(node.id);
    }
  });
  row.addEventListener('keydown', (event) => {
    if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); row.click(); }
    if (event.key === 'Delete') { event.preventDefault(); deleteInteractive(node); }
    if (event.key === 'F2') { event.preventDefault(); renameInteractive(node); }
  });

  /* Glisser-déposer */
  row.addEventListener('dragstart', (event) => {
    draggedId = node.id;
    row.classList.add('is-dragging');
    event.dataTransfer.setData('text/plain', node.id);
    event.dataTransfer.effectAllowed = 'move';
  });
  row.addEventListener('dragend', () => {
    draggedId = null;
    row.classList.remove('is-dragging');
    treeHost.querySelectorAll('.is-drop-target').forEach((n) => n.classList.remove('is-drop-target'));
  });

  if (isFolder) {
    row.addEventListener('dragover', (event) => {
      if (!draggedId || draggedId === node.id) return;
      event.preventDefault();
      event.dataTransfer.dropEffect = 'move';
      row.classList.add('is-drop-target');
    });
    row.addEventListener('dragleave', () => row.classList.remove('is-drop-target'));
    row.addEventListener('drop', (event) => {
      /* stopPropagation : sans cela l'événement remonte jusqu'à la zone
         « dépôt à la racine » de la section et annulerait/déplacerait
         de nouveau le fichier (double déplacement). */
      event.preventDefault();
      event.stopPropagation();
      row.classList.remove('is-drop-target');
      if (draggedId) store.moveNode(draggedId, node.id);
    });
  }

  frag.append(row);

  /* Enfants (si dossier développé) */
  if (isFolder && expanded) {
    if (!node.children.length) {
      const empty = el('div', { class: 'tree-row tree-empty', text: '· vide' });
      empty.style.cursor = 'default';
      frag.append(empty);
    }
    for (const child of node.children) frag.append(renderNode(child, depth + 1, scope));
  }
  return frag;
}

function bindDropZone(container, folderId, scope) {
  container.addEventListener('dragover', (event) => {
    if (!draggedId) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = 'move';
  });
  container.addEventListener('drop', (event) => {
    event.preventDefault();
    if (draggedId) store.moveNode(draggedId, folderId);
  });
}

function tooltipFor(node, scope) {
  const base = scope === 'shared' ? `${node.name} — partagé (toutes machines)` : `${node.name} — local`;
  if (node.installedVersion > 0) return `${base} · installé v${node.installedVersion}`;
  return `${base} · jamais installé`;
}

function badgeTitle(node, scope) {
  if (scope === 'shared') {
    const names = (node.installedOn ?? [])
      .map((id) => store.getComputerById(id)?.name ?? id)
      .join(', ');
    return names ? `Installé v${node.installedVersion} sur : ${names}` : `Installé v${node.installedVersion}`;
  }
  return `Installé v${node.installedVersion} sur cette machine`;
}

/* ── Actions interactives ─────────────────────────────────── */

async function renameInteractive(node) {
  const next = await promptNameDialog({
    title: 'Renommer',
    label: 'Nouveau nom',
    placeholder: node.name,
    initial: node.name,
    validate: (v) => (v.trim() ? (/^[\w.\- ]+$/u.test(v.trim()) ? null : 'Nom invalide (lettres, chiffres, . _ -)') : 'Nom requis'),
  });
  if (next) store.renameNode(node.id, next.trim());
}

async function deleteInteractive(node) {
  const isFolder = node.type === 'folder';
  const ok = await confirmDialog({
    title: isFolder ? 'Supprimer le dossier' : 'Supprimer le fichier',
    message: isFolder
      ? `Supprimer « ${node.name} » et tout son contenu ?`
      : `Supprimer « ${node.name} » ?`,
    note: 'Cette action est immédiate et définitive pour la démo.',
    confirmLabel: 'Supprimer',
    danger: true,
  });
  if (ok) store.deleteNode(node.id);
}

/* ── Création (boutons + / dossier+ de l'en-tête) ─────────── */

const NAME_VALIDATION = (value) => {
  const v = value.trim();
  if (!v) return 'Nom requis';
  if (!/^[A-Za-z0-9._\- ]+$/.test(v)) return 'Caractères autorisés : lettres, chiffres, . _ - et espaces';
  return null;
};

/** Cible de création : dossier sélectionné dans le bon scope, sinon racine. */
function creationTarget(scope) {
  const state = store.getState();
  const selected = state.selectedFolderId && store.findNode(state.selectedFolderId);
  if (selected && selected.node.type === 'folder' && selected.scope === scope) return selected.node.id;
  return null; // racine du scope
}

export async function createFileInteractive(scope) {
  const raw = await promptNameDialog({
    title: scope === 'shared' ? 'Nouveau fichier partagé' : 'Nouveau fichier',
    label: scope === 'shared' ? 'Nom du fichier (partage réseau)' : 'Nom du fichier',
    placeholder: 'mon-programme.program',
    initial: 'mon-programme.program',
    validate: NAME_VALIDATION,
  });
  if (!raw) return;
  let name = raw.trim();
  if (!/\.[A-Za-z0-9]+$/.test(name)) name += '.program';
  const created = store.createFile(scope, creationTarget(scope), name);
  if (created) store.openFile(created.id);
}

export async function createFolderInteractive(scope) {
  const name = await promptNameDialog({
    title: scope === 'shared' ? 'Nouveau dossier partagé' : 'Nouveau dossier',
    label: 'Nom du dossier',
    placeholder: 'Nouveau-Dossier',
    initial: '',
    validate: NAME_VALIDATION,
  });
  if (!name) return;
  store.createFolder(scope, creationTarget(scope), name.trim());
}
