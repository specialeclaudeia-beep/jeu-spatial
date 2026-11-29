/* ═══════════════════════════════════════════════════════════
   main.js — point d'entrée : assemble l'application
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { mountEditor } from './editor.js';
import { mountTabs } from './tabs.js';
import { mountExplorer, createFileInteractive, createFolderInteractive } from './explorer.js';
import { mountSidebar } from './sidebar.js';
import { mountTerminal } from './terminal.js';
import { mountStatusbar } from './statusbar.js';
import { mountTopbar } from './topbar.js';
import { runTest } from './sim/runner.js';
import { uploadActiveFile } from './sim/uploader.js';
import { abortCurrentOperation } from './sim/session.js';
import { saveActiveFile, newFileFlow } from './ui/fileActions.js';
import { confirmDialog } from './ui/dialogs.js';
import { status as engineStatus, JS_FALLBACK_NOTICE, STALE_WASM_NOTICE } from './bridge/helBridge.js';

/* 1) État global + données d'exemple */
store.initStore();

/* 2) Rendu des panneaux */
mountSidebar();
mountExplorer();
mountEditor({
  onSave: () => saveActiveFile('manual'),
  onRunTest: () => runTest(),
  onNewFile: () => newFileFlow(),
});
mountTabs();
mountTerminal();
mountStatusbar();

/* 3) Barre supérieure */
mountTopbar({
  onTest: () => runTest(),
  onUpload: () => uploadActiveFile(),
  onStop: () => { abortCurrentOperation(); /* le flux interrompu journalise lui-même */ },
  onNewFile: () => newFileFlow(),
  /* Atelier 3D : import() dynamique — three.js (670 Ko) n'est chargé qu'à la première ouverture */
  onAtelier: () => import('./atelier/atelier.js').then((m) => m.openAtelier()),
});

/* 4) Boutons de l'explorateur (+ fichier / + dossier dans la sélection) */
const selectedScope = () => {
  const state = store.getState();
  const selected = state.selectedFolderId && store.findNode(state.selectedFolderId);
  return selected?.scope ?? 'local';
};
document.getElementById('btn-new-file-side').addEventListener('click', () => createFileInteractive(selectedScope()));
document.getElementById('btn-new-folder').addEventListener('click', () => createFolderInteractive(selectedScope()));

/* 5) Réinitialisation de la démo */
document.getElementById('btn-reset-demo').addEventListener('click', async () => {
  const ok = await confirmDialog({
    title: 'Réinitialiser la démo',
    message: 'Toutes les modifications (fichiers, dossiers, déplacements) seront effacées et les données d’origine restaurées.',
    confirmLabel: 'Réinitialiser',
    danger: true,
  });
  if (ok) store.resetDemo();
});

/* 5 bis) Moteur utilisé : dit au démarrage dans le terminal (le C++ fait foi ; aucun repli silencieux) */
engineStatus().then((s) => {
  if (s.backend === 'wasm' && !s.staleWasm) store.printLine('dim', `Moteur : ${s.version} (C++ compilé en WASM).`);
  else if (s.backend === 'wasm') store.printLine('warn', STALE_WASM_NOTICE(s.version || '?'));
  else if (s.backend === 'js') store.printLine('warn', JS_FALLBACK_NOTICE);
  else store.printLine('err', 'Aucun moteur HEL-Lang n’a pu être chargé : TEST est impossible.');
}).catch(() => {});

/* 6) Raccourcis globaux (quand le focus n'est pas dans l'éditeur) */
document.addEventListener('keydown', (event) => {
  const meta = event.ctrlKey || event.metaKey;
  if (!meta) return;
  const key = event.key.toLowerCase();
  if (key === 's') {
    event.preventDefault();
    saveActiveFile('manual');
  } else if (key === 'enter') {
    event.preventDefault();
    runTest();
  }
});
