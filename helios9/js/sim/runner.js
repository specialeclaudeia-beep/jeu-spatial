/* ═══════════════════════════════════════════════════════════
   runner.js — TEST (simulation locale, n'installe rien)
   ═══════════════════════════════════════════════════════════ */

import * as store from '../store.js';
import { analyze, simulate } from '../bridge/helBridge.js';
import { beginOperation } from './session.js';
import { setDiagnostics, clearDiagnostics } from '../editor.js';

/**
 * Lance un test sur le tampon courant (même non enregistré).
 * Retourne true si le test s'est terminé sans erreur d'exécution.
 */
export async function runTest() {
  const context = store.getActiveFileContext();
  if (!context) {
    store.printLine('warn', 'TEST — aucun fichier ouvert. Créez ou ouvrez un .program.');
    return false;
  }

  const name = context.node.name;
  // L'analyse statique tient compte des composants de la machine PROPRIÉTAIRE
  // (un fichier local du PROPULSION-1 est validé contre ses composants).
  const owner = context.owner ?? store.getActiveComputer();
  const source = store.getBuffer(context.id) ?? '';

  store.printLine('cmd', `test ${name} @ ${owner.name} · ${owner.ip} (simulation — rien ne sera installé)`);
  store.printLine('dim', '─'.repeat(58));

  /* 1) Analyse statique complète (mesurée — l'éditeur affiche le temps) */
  const tAnalyze0 = performance.now();
  const analysis = analyze(source, { computer: owner });
  const analyzeMs = performance.now() - tAnalyze0;

  store.printLine('dim', `Analyse ${analyzeMs.toFixed(1)} ms — grammaire, types, sondes et machines.`);
  for (const warning of analysis.warnings) {
    const msg = warning.msg;
    store.printLine('warn', /^Command useless at line \d+\.$/.test(msg) ? msg : `Ligne ${warning.line} — ${msg}`);
  }
  if (analysis.errors.length > 0) {
    for (const error of analysis.errors) {
      store.printLine('err', `Error at line ${error.line}: ${error.msg}`);
    }
    store.printLine('err', `✘ Test échoué — ${analysis.errors.length} erreur(s) de syntaxe détectée(s).`);
    store.printLine('info', 'Corrigez les lignes surlignées puis relancez (Ctrl+Entrée). Le programme installé n’a pas été touché.');
    setDiagnostics(analysis.errors, analysis.warnings);
    return false;
  }
  store.printLine('ok', 'Analyse statique — OK (grammaire, types, sondes et machines reconnues).');

  /* 2) Exécution simulée */
  const session = beginOperation('test');
  store.setRunning(true);
  clearDiagnostics();
  if (analysis.warnings.length) setDiagnostics([], analysis.warnings);

  let result = { ok: true, outputs: 0, aborted: false };
  const tSim0 = performance.now();
  try {
    result = await simulate(
      source,
      {
        computer: owner,
        signal: session.signal,
        // TEST volontairement rapide : l'exécution est une vérification,
        // pas un spectacle (l'Atelier 3D, lui, rythme la scène).
        paceMs: 24,
        cyclePauseMs: 110,
        emit: (type, text) => store.printLine(type, text),
        onClearScreen: () => store.clearTerminal(),
      },
    );
  } catch (error) {
    if (error?.name !== 'AbortError') {
      store.printLine('err', `Erreur interne du test : ${error?.message ?? error}`);
      result = { ok: false, outputs: 0, aborted: false };
    }
  } finally {
    store.setRunning(false);
    session.end();
  }

  const simMs = performance.now() - tSim0;
  if (result.aborted) {
    store.printLine('warn', 'Exécution arrêtée par l’utilisateur (STOP). Aucune donnée installée.');
    return false;
  }
  if (!result.ok) {
    store.printLine('err', '✘ Test échoué pendant l’exécution simulée — voir lignes rouges ci-dessus.');
    store.printLine('info', 'Le programme installé n’a pas été modifié (TEST ne déploie rien).');
    return false;
  }

  store.printLine('ok', `✔ Test terminé — ${result.outputs} sortie(s), 0 erreur d’exécution.`);
  store.printLine('dim', `Simulation ${simMs.toFixed(0)} ms · total ${(simMs + analyzeMs).toFixed(0)} ms (analyse ${analyzeMs.toFixed(1)} ms + exécution).`);
  store.printLine('info', 'TEST = vérification uniquement. Pour déployer cette version : UPLOAD.');
  return true;
}
