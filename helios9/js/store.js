/* ═══════════════════════════════════════════════════════════
   store.js — état global, persistance et opérations métier
   ───────────────────────────────────────────────────────────
   Source unique de vérité. Les modules d'interface s'abonnent
   aux évènements ('tree', 'tabs', 'terminal', …) et se
   re-rendent. Aucune logique d'affichage ici.
   ═══════════════════════════════════════════════════════════ */

import { seedComputers, seedSharedRoot, SEED_ID_COUNTER_START } from './data/seed.js';
import { timestamp } from './ui/dom.js';

const STORAGE_KEY = 'helios9-ide-v1';
const MAX_TERMINAL_LINES = 500;

/* ── État ─────────────────────────────────────────────── */

const listeners = new Map();
const notify = (event, payload) => {
  for (const cb of listeners.get(event) ?? []) cb(payload);
  for (const cb of listeners.get('*') ?? []) cb({ event, payload });
};

let state = null;
let buffers = new Map();      // fileId → contenu courant (non sauvegardé)
let idCounter = SEED_ID_COUNTER_START;
let persistTimer = null;

function freshState() {
  return {
    computers: seedComputers(),
    sharedRoot: seedSharedRoot(),
    activeComputerId: 'c-engine',
    openFileIds: [],
    activeFileId: null,
    expanded: {},
    selectedFolderId: null,   // dossier cible des créations (dernier dossier cliqué)
    terminal: [],
    terminalHeight: 208,
    terminalVisible: true,
    running: false,
    uploading: false,
  };
}

/** Retrouve un fichier par son nom dans un arbre (premier trouvé). */
function findFileByName(root, name) {
  let found = null;
  walk(root, (node) => {
    if (node.type === 'file' && node.name === name) { found = node; return false; }
    return true;
  });
  return found;
}

function normalize(saved) {
  // Fusion défensive : les champs manquants retombent sur une graine récente.
  const fresh = freshState();
  if (!saved || typeof saved !== 'object') return fresh;
  return {
    ...fresh,
    ...saved,
    terminal: [],               // le terminal ne survit pas au rechargement
    running: false,
    uploading: false,
  };
}

/* ── Persistance ──────────────────────────────────────── */

function persistNow() {
  if (!state) return;
  try {
    const { computers, sharedRoot, activeComputerId, openFileIds, activeFileId,
            expanded, selectedFolderId, terminalHeight, terminalVisible } = state;
    localStorage.setItem(STORAGE_KEY, JSON.stringify({
      v: 1, computers, sharedRoot, activeComputerId, openFileIds, activeFileId,
      expanded, selectedFolderId, terminalHeight, terminalVisible, idCounter,
    }));
  } catch (error) {
    console.warn('[store] persistance impossible', error);
  }
}
const persist = () => {
  clearTimeout(persistTimer);
  persistTimer = setTimeout(persistNow, 250);
};

/* ── Initialisation ───────────────────────────────────── */

export function initStore() {
  let saved = null;
  try { saved = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? 'null'); } catch { saved = null; }
  state = normalize(saved);
  if (saved?.idCounter) idCounter = saved.idCounter;

  // Purge défensive : un fichier supprimé lors d'une session précédente
  // ne doit pas ressusciter comme onglet fantôme.
  state.openFileIds = state.openFileIds.filter((id) => Boolean(locate(id)));
  if (!state.openFileIds.includes(state.activeFileId)) {
    state.activeFileId = state.openFileIds[0] ?? null;
  }

  if (!state.terminal.length) {
    printLine('info', 'HELIOS-9 · liaison atelier établie avec le RV Cassiopeia.');
    printLine('info', 'Système de fichiers synchronisé — 4 calculateurs détectés sur le réseau de bord.');
    printLine('dim',  'Astuce : Ctrl+Entrée lance TEST · Ctrl+S enregistre · TEST n’installe rien, UPLOAD déploie.');
  }
  if (!saved) {
    // Première ouverture : main.program de PROPULSION-1 est ouvert par défaut.
    const engine = state.computers.find((c) => c.id === 'c-engine');
    const main = engine && findFileByName(engine.fs, 'main.program');
    if (main) {
      state.openFileIds = [main.id];
      state.activeFileId = main.id;
    }
  }
  return api;
}

export function resetDemo() {
  try { localStorage.removeItem(STORAGE_KEY); } catch { /* silencieux */ }
  buffers = new Map();
  idCounter = SEED_ID_COUNTER_START;
  state = freshState();
  // Réouvre main.program comme à la première ouverture
  const engine = state.computers.find((c) => c.id === 'c-engine');
  const main = engine && findFileByName(engine.fs, 'main.program');
  if (main) {
    state.openFileIds = [main.id];
    state.activeFileId = main.id;
  }
  printLine('info', 'Démonstration réinitialisée — données d’origine restaurées.');
  notifyAll();
}

const notifyAll = () => {
  notify('computers');
  notify('tree');
  notify('tabs');
  notify('file');
  notify('terminal');
  notify('statusbar');
  notify('layout');
};
const newId = (prefix) => `${prefix}-${String(++idCounter).padStart(4, '0')}`;

/* ── Recherche dans les arbres ────────────────────────── */

function walk(root, fn, trail = []) {
  for (const node of root?.children ?? []) {
    const nextTrail = [...trail, node];
    if (fn(node, nextTrail) === false) return false;
    if (node.type === 'folder' && walk(node, fn, nextTrail) === false) return false;
  }
  return true;
}

/** Localise un nœud : { node, parent, scope, computerId, trail } | null */
function locate(id) {
  if (!id) return null;
  for (const computer of state.computers) {
    let found = null;
    walk(computer.fs, (node, trail) => {
      if (node.id === id) {
        found = {
          node, scope: 'local', computerId: computer.id,
          parent: trail.length > 1 ? trail[trail.length - 2] : computer.fs,
          trail,
        };
        return false;
      }
      return true;
    });
    if (found) return found;
  }
  let found = null;
  walk(state.sharedRoot, (node, trail) => {
    if (node.id === id) {
      found = {
        node, scope: 'shared', computerId: null,
        parent: trail.length > 1 ? trail[trail.length - 2] : state.sharedRoot,
        trail,
      };
      return false;
    }
    return true;
  });
  return found;
}

function collectIds(node, acc = []) {
  acc.push(node.id);
  for (const child of node.children ?? []) collectIds(child, acc);
  return acc;
}

function rootOf(scope, computerId) {
  if (scope === 'shared') return state.sharedRoot;
  return state.computers.find((c) => c.id === (computerId ?? state.activeComputerId))?.fs ?? null;
}

/* ── Fichiers : lectures ──────────────────────────────── */

export function getState() { return state; }
export function findNode(id) { return locate(id); }
export function getActiveComputer() {
  return state.computers.find((c) => c.id === state.activeComputerId) ?? state.computers[0];
}

/** Tampon de travail associé à un fichier (contenu courant côté éditeur). */
export function getBuffer(id) {
  const loc = locate(id);
  if (!loc || loc.node.type !== 'file') return null;
  if (!buffers.has(id)) buffers.set(id, loc.node.content);
  return buffers.get(id);
}
export function setBuffer(id, content) {
  buffers.set(id, content);
  notify('tabs');
  notify('statusbar');
}
export function isDirty(id) {
  const loc = locate(id);
  if (!loc) return false;
  return buffers.has(id) && buffers.get(id) !== loc.node.content;
}
export function isDirtyAnywhere() {
  return state.openFileIds.some(isDirty);
}
export function saveBuffer(id) {
  const loc = locate(id);
  if (!loc || loc.node.type !== 'file') return false;
  if (buffers.has(id)) loc.node.content = buffers.get(id);
  persist();
  notify('tabs');
  notify('file');
  notify('statusbar');
  notify('tree');
  return true;
}
export function discardBuffer(id) {
  buffers.delete(id);
  notify('tabs');
}

/** Chemin lisible « local/Engine/main.program ». */
export function filePath(id) {
  const loc = locate(id);
  if (!loc) return '';
  const names = loc.trail.map((n) => n.name);
  const prefix = loc.scope === 'shared' ? 'partagés' : `local/${getComputerById(loc.computerId)?.ip ?? '???'}`;
  return [prefix, ...names].join(' / ');
}
export function getComputerById(id) { return state.computers.find((c) => c.id === id) ?? null; }

/** Liste des fichiers ouverts avec leurs métadonnées. */
export function getOpenFiles() {
  return state.openFileIds
    .map((id) => {
      const loc = locate(id);
      return loc ? { id, node: loc.node, scope: loc.scope, computerId: loc.computerId } : null;
    })
    .filter(Boolean);
}

/* ── Onglets ──────────────────────────────────────────── */

export function openFile(id) {
  const loc = locate(id);
  if (!loc || loc.node.type !== 'file') return;
  if (!state.openFileIds.includes(id)) state.openFileIds.push(id);
  state.activeFileId = id;
  getBuffer(id); // amorce le tampon
  persist();
  notify('tabs');
  notify('file');
  notify('statusbar');
}

export function setActiveFile(id) {
  if (!state.openFileIds.includes(id)) return;
  state.activeFileId = id;
  persist();
  notify('tabs');
  notify('file');
  notify('statusbar');
}

/** Ferme un onglet — suppose que l'appelant a déjà géré la confirmation. */
export function closeFile(id) {
  const idx = state.openFileIds.indexOf(id);
  if (idx === -1) return;
  state.openFileIds.splice(idx, 1);
  buffers.delete(id);
  if (state.activeFileId === id) {
    state.activeFileId = state.openFileIds[Math.max(0, idx - 1)] ?? state.openFileIds[0] ?? null;
  }
  persist();
  notify('tabs');
  notify('file');
  notify('statusbar');
}

/* ── Terminal ─────────────────────────────────────────── */

export function printLine(type, text) {
  state.terminal.push({ id: newId('t'), type, text, time: timestamp() });
  if (state.terminal.length > MAX_TERMINAL_LINES) {
    state.terminal.splice(0, state.terminal.length - MAX_TERMINAL_LINES);
  }
  notify('terminal');
}
export function clearTerminal() {
  state.terminal = [];
  notify('terminal');
}
export function setTerminalVisible(visible) {
  state.terminalVisible = visible;
  persist();
  notify('layout');
}
export function setTerminalHeight(px) {
  state.terminalHeight = Math.round(px);
  document.documentElement.style.setProperty('--terminal-h', `${state.terminalHeight}px`);
  persist();
}

/* ── Ordinateurs ──────────────────────────────────────── */

export function selectComputer(id) {
  if (!state.computers.some((c) => c.id === id)) return;
  if (state.activeComputerId === id) return;
  state.activeComputerId = id;
  persist();
  const computer = getActiveComputer();
  printLine('info', `Ordinateur actif : ${computer.name} (${computer.ip}) — ${computer.statusNote}.`);
  notify('computers');
  notify('tree');
  notify('statusbar');
}

/* ── Explorateur : dossiers ───────────────────────────── */

export function isExpanded(id) {
  return state.expanded[id] !== false; // ouvert par défaut
}
export function toggleFolder(id) {
  state.expanded[id] = !isExpanded(id);
  persist();
  notify('tree');
}
export function selectFolder(id) {
  state.selectedFolderId = id;
  persist();
  notify('tree');
}

export function createFolder(scope, parentId, name) {
  const root = resolveTargetRoot(scope, parentId);
  if (!root) return null;
  const folder = { id: newId('d'), type: 'folder', name, children: [] };
  root.children.push(folder);
  state.expanded[root.id] = true;
  state.expanded[folder.id] = true;
  persist();
  printLine('ok', `Dossier créé : ${name} (${scope === 'shared' ? 'partagé' : 'local'}).`);
  notify('tree');
  return folder;
}

export function createFile(scope, parentId, name, content = '') {
  const root = resolveTargetRoot(scope, parentId);
  if (!root) return null;
  const file = { id: newId('f'), type: 'file', name, content, installedVersion: 0, installedOn: scope === 'shared' ? [] : null };
  root.children.push(file);
  state.expanded[root.id] = true;
  persist();
  printLine('ok', `Fichier créé : ${name} (${scope === 'shared' ? 'partagé' : 'local'}).`);
  notify('tree');
  return file;
}

/** Dossier cible d'une création : le dossier donné, ou la racine du scope. */
function resolveTargetRoot(scope, parentId) {
  if (scope === 'shared') {
    if (!parentId || parentId === state.sharedRoot.id) return state.sharedRoot;
    const loc = locate(parentId);
    return loc?.node.type === 'folder' ? loc.node : state.sharedRoot;
  }
  const computer = getActiveComputer();
  if (!parentId || parentId === computer.fs.id) return computer.fs;
  const loc = locate(parentId);
  return loc?.node.type === 'folder' ? loc.node : computer.fs;
}

/** Supprime un nœud (et ses enfants). Renvoie les ids supprimés. */
export function deleteNode(id) {
  const loc = locate(id);
  if (!loc) return [];
  const removed = collectIds(loc.node);
  const siblings = loc.parent.children;
  const index = siblings.findIndex((n) => n.id === id);
  if (index !== -1) siblings.splice(index, 1);
  for (const openId of [...state.openFileIds]) {
    if (removed.includes(openId)) closeFile(openId);
  }
  if (removed.includes(state.selectedFolderId)) state.selectedFolderId = null;
  for (const rid of removed) delete state.expanded[rid];
  persist();
  printLine('warn', `Supprimé : ${loc.node.name} (${removed.length} élément${removed.length > 1 ? 's' : ''}).`);
  notify('tree');
  notify('tabs');
  return removed;
}

export function renameNode(id, newName) {
  const loc = locate(id);
  if (!loc) return false;
  loc.node.name = newName;
  persist();
  notify('tree');
  notify('tabs');
  return true;
}

/** Déplace un nœud dans un autre dossier (local ↔ partagé autorisé). */
export function moveNode(id, targetFolderId) {
  const src = locate(id);
  const dst = locate(targetFolderId);
  if (!src || !dst || dst.node.type !== 'folder') return { ok: false, reason: 'Cible invalide.' };
  if (src.node.id === dst.node.id) return { ok: false, reason: 'Un dossier ne peut pas être déplacé dans lui-même.' };
  // Interdit : déposer dans un de ses propres descendants
  let descendantHit = false;
  walk({ children: [src.node] }, (node) => {
    if (node.id === dst.node.id) { descendantHit = true; return false; }
    return true;
  });
  if (descendantHit) return { ok: false, reason: 'Impossible de déplacer un dossier dans son propre descendant.' };
  // Retire de l'ancienne arborescence puis insère dans la nouvelle
  const oldSiblings = src.parent.children;
  const index = oldSiblings.findIndex((n) => n.id === id);
  if (index !== -1) oldSiblings.splice(index, 1);
  dst.node.children.push(src.node);
  if (state.selectedFolderId === src.node.id) state.selectedFolderId = dst.node.id;

  // Changement de portée local ↔ partagé : on trace la migration
  if (src.scope !== dst.scope) {
    const migrate = (node) => {
      if (node.type === 'file') node.installedOn = dst.scope === 'shared' ? (node.installedOn ?? []) : null;
      for (const child of node.children ?? []) migrate(child);
    };
    migrate(src.node);
    printLine('warn', `${src.node.name} déplacé vers ${dst.scope === 'shared' ? 'PARTAGÉS (réseau)' : `locaux de ${getActiveComputer().name}`} — portée du fichier modifiée.`);
  } else {
    printLine('info', `${src.node.name} déplacé vers ${dst.node.name}/`);
  }
  persist();
  notify('tree');
  notify('tabs');
  return { ok: true };
}

/* ── Marqueur « installé » ────────────────────────────── */

export function markInstalled(id, installedOn) {
  const loc = locate(id);
  if (!loc || loc.node.type !== 'file') return;
  loc.node.installedVersion = (loc.node.installedVersion ?? 0) + 1;
  if (loc.scope === 'shared') {
    // Les machines hors ligne restent répertoriées « porteuses » du programme :
    // elles exécutent encore l'ancienne version et seront re-ciblées au prochain UPLOAD.
    loc.node.installedOn = [...new Set([...(loc.node.installedOn ?? []), ...installedOn])];
  }
  persist();
  notify('tree');
  notify('statusbar');
}

/* ── État d'exécution / de transfert (simulés) ────────── */

export function setRunning(value) { state.running = Boolean(value); notify('runState'); }
export function setUploading(value) { state.uploading = Boolean(value); notify('runState'); }

/** Scope du fichier actuellement ouvert ('local' | 'shared' | null). */
export function getActiveFileContext() {
  const id = state.activeFileId;
  if (!id) return null;
  const loc = locate(id);
  return loc ? { id, node: loc.node, scope: loc.scope, computerId: loc.computerId, owner: loc.computerId ? getComputerById(loc.computerId) : null } : null;
}

/* ── Abonnements ──────────────────────────────────────── */

export function on(event, cb) {
  if (!listeners.has(event)) listeners.set(event, new Set());
  listeners.get(event).add(cb);
  return () => listeners.get(event)?.delete(cb);
}

const api = {
  initStore, resetDemo, on, getState, getActiveComputer, getComputerById,
  findNode, filePath, getOpenFiles,
  getBuffer, setBuffer, isDirty, isDirtyAnywhere, saveBuffer, discardBuffer,
  openFile, setActiveFile, closeFile,
  printLine, clearTerminal, setTerminalVisible, setTerminalHeight,
  selectComputer, isExpanded, toggleFolder, selectFolder,
  createFolder, createFile, deleteNode, renameNode, moveNode,
  markInstalled, setRunning, setUploading, getActiveFileContext,
  findFileByName: (name) => {
    /* Cherche un fichier par nom sur tout le vaisseau (réseau + locaux) */
    for (const computer of state.computers) {
      const hit = findFileByName(computer.fs, name);
      if (hit) return { node: hit, computer };
    }
    const shared = state.sharedRoot ? findFileByName(state.sharedRoot, name) : null;
    if (shared) return { node: shared, computer: null, scope: 'shared' };
    return null;
  },
};

export default api;
