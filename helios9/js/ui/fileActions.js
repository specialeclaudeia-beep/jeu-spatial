/* ═══════════════════════════════════════════════════════════
   fileActions.js — actions transversales sur les fichiers :
   enregistrer, fermer (avec garde « non enregistré »), créer
   ═══════════════════════════════════════════════════════════ */

import * as store from '../store.js';
import { el, escapeHtml } from './dom.js';
import { openModal, confirmDialog } from './dialogs.js';

export async function saveActiveFile(source = 'manual') {
  const context = store.getActiveFileContext();
  if (!context) return false;
  store.saveBuffer(context.id);
  if (source === 'manual') {
    store.printLine('dim', `${context.node.name} enregistré${context.scope === 'shared' ? ' (partagé — visible depuis toutes les machines)' : ''}.`);
  }
  return true;
}

/** Ferme un onglet en protégeant le travail non enregistré. */
export async function closeFileWithConfirm(id) {
  const loc = store.findNode(id);
  if (!loc) { store.closeFile(id); return; }
  const name = loc.node.name;

  if (!store.isDirty(id)) { store.closeFile(id); return; }

  return new Promise((resolve) => {
    const body = el('div');
    body.append(
      el('p', { text: `« ${name} » contient des modifications non enregistrées.` }),
      el('p', { class: 'modal-note', text: 'Enregistrez avant de fermer, ou fermez sans enregistrer.' }),
    );
    openModal({
      title: 'Modifications non enregistrées',
      body,
      actions: [
        { label: 'Annuler', onClick: ({ close }) => { close(); resolve(false); } },
        {
          label: 'Fermer sans enregistrer', kind: 'danger',
          onClick: ({ close }) => { store.discardBuffer(id); store.closeFile(id); close(); resolve(true); },
        },
        {
          label: 'Enregistrer', kind: 'primary',
          onClick: ({ close }) => { store.saveBuffer(id); store.closeFile(id); close(); resolve(true); },
        },
      ],
    });
  });
}

/* ── Création de fichier (bouton ADD NEW FILE) ─────────────── */

const NAME_RE = /^[A-Za-z0-9._\- ]+$/;

function collectFolders(root, depth = 0, acc = []) {
  for (const node of root?.children ?? []) {
    if (node.type !== 'folder') continue;
    acc.push({ id: node.id, name: node.name, depth });
    collectFolders(node, depth + 1, acc);
  }
  return acc;
}

const FILE_TEMPLATE = (name) => `# ${name}
# HEL-Lang — programme embarqué
# TEST (Ctrl+Entrée) vérifie · UPLOAD déploie

seuil = 600
always repeat frequency(60)
    ask temp
    show temp
    if temp > seuil
        send "ALERTE TEMP"
`;

export async function newFileFlow() {
  const state = store.getState();
  const computer = store.getActiveComputer();

  const body = el('div');

  /* Nom */
  const nameField = el('div', { class: 'modal-field' });
  const nameInput = el('input', { type: 'text', value: 'mon-programme.program', spellcheck: 'false', autocomplete: 'off' });
  const nameError = el('div', { class: 'field-error' });
  nameField.append(el('label', { text: 'Nom du fichier' }), nameInput, nameError);

  /* Portée : local (machine active) ou partagé (réseau) */
  const scopeField = el('div', { class: 'modal-field' });
  const scopeSelect = el('select', {});
  scopeSelect.append(
    el('option', { value: 'local', text: `Local — ${computer.name} (${computer.ip})` }),
    el('option', { value: 'shared', text: 'Partagé — toutes les machines' }),
  );
  scopeField.append(el('label', { text: 'Portée' }), scopeSelect);

  /* Dossier de destination */
  const folderField = el('div', { class: 'modal-field' });
  const folderSelect = el('select', {});
  folderField.append(el('label', { text: 'Dossier de destination' }), folderSelect);

  const fillFolders = () => {
    folderSelect.innerHTML = '';
    const scope = scopeSelect.value;
    const root = scope === 'shared' ? state.sharedRoot : computer.fs;
    folderSelect.append(el('option', { value: '', text: scope === 'shared' ? '(racine réseau)' : `(racine ${computer.ip})` }));
    for (const folder of collectFolders(root)) {
      folderSelect.append(el('option', { value: folder.id, text: `${'  '.repeat(folder.depth)}${folder.depth ? '└ ' : ''}${folder.name}/` }));
    }
  };
  scopeSelect.addEventListener('change', fillFolders);
  fillFolders();

  body.append(nameField, scopeField, folderField);

  return new Promise((resolve) => {
    const validate = () => {
      const raw = nameInput.value.trim();
      if (!raw) return 'Nom requis';
      if (!NAME_RE.test(raw)) return 'Caractères autorisés : lettres, chiffres, . _ - espaces';
      return null;
    };

    const submit = ({ close }) => {
      const problem = validate();
      if (problem) {
        nameError.textContent = problem;
        nameInput.classList.add('is-invalid');
        nameInput.focus();
        return;
      }
      let fileName = nameInput.value.trim();
      if (!/\.[A-Za-z0-9]+$/.test(fileName)) fileName += '.program';
      const scope = scopeSelect.value;
      const parentId = folderSelect.value || null;
      const created = store.createFile(scope, parentId, fileName, FILE_TEMPLATE(fileName));
      if (created) store.openFile(created.id);
      close();
      resolve(created);
    };

    const modal = openModal({
      title: 'ADD NEW FILE',
      body,
      actions: [
        { label: 'Annuler', onClick: ({ close }) => { close(); resolve(null); } },
        { label: 'Créer le fichier', kind: 'primary', onClick: submit },
      ],
    });
    nameInput.addEventListener('keydown', (event) => { if (event.key === 'Enter') submit(modal); });
    nameInput.addEventListener('input', () => { nameError.textContent = ''; nameInput.classList.remove('is-invalid'); });
    nameInput.focus();
    nameInput.select();
  });
}

export { confirmDialog };
