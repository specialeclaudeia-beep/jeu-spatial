/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · tests de parité avec les pages Notion (verbatim)
   ───────────────────────────────────────────────────────────
   Source d'autorité : « Langage électrique programmable —
   commandes et règles validées » (collée le 2026-11-28).
   Ces tests figent la sémantique des exemples de la page ;
   toute régression casse ici, pas en production.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { analyze, parseProgram, simulate, evalExpr } from '../js/lang/hel.js';

const runSource = async (source, ctx = {}) => {
  const lines = [];
  const events = [];
  const analysis = analyze(source, ctx);
  const result = await simulate(parseProgram(source), {
    computer: ctx.computer ?? null,
    paceMs: 0,
    cyclePauseMs: 0,
    emit: (type, text) => lines.push({ type, text }),
    onEvent: (evt) => events.push(evt),
    fakeInbox: ctx.fakeInbox,
  });
  return { analysis, result, lines, events };
};
const outputs = (lines) => lines.filter((l) => l.type === 'out' || l.type === 'tx').map((l) => l.text);

/* ── §1 · style « ligne plate » de la page (verbatim de l'exemple check) ── */
test('§1 exemple check/dif — branche then seule sur sa ligne', async () => {
  const src = 'a = 4\nb = 5\ncheck a/b\nif dif\nthen send "DIF" to 166.016.016\nelse\nsend "SAME" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['166.016.900 → 166.016.016 : « DIF » (message)']);
});

test('§1 exemple check/dif — branche else seule sur sa ligne', async () => {
  const src = 'a = 4\nb = 4\ncheck a/b\nif dif\nthen send "DIF" to 166.016.016\nelse\nsend "SAME" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.deepEqual(outputs(lines), ['166.016.900 → 166.016.016 : « SAME » (message)']);
});

test('§1 variante avec sup (exemple verbatim de la page, contexte échantillonnage)', async () => {
  const src = 'ask temp\ncheck temp/last_temp\nif dif\nthen send "DIF" to 166.016.016\nelse\nsup last_temp\n';
  const { analysis, result } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
});

test('then seul sur sa ligne, bloc indenté (lecture « chacun sur sa propre ligne »)', async () => {
  const src = 'a = 4\nb = 5\ncheck a/b\nif dif\nthen\n    send "DIF" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['166.016.900 → 166.016.016 : « DIF » (message)']);
});

test('then indenté sous le if + reply après (exemple approb de la page)', async () => {
  const src = 'receive only wtd (message)\nif message approb engine = on\n    then engine = on\n    reply "DONE"\nif engine = on\n    send "ONLINE" to 166.016.002\n';
  const { analysis, result, lines } = await runSource(src, { fakeInbox: [{ type: 'message', from: '166.016.002', text: 'approb engine = on' }] });
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
  const flat = outputs(lines).join('\n');
  assert.match(flat, /« DONE » \(message\)/);
  assert.match(flat, /« ONLINE »/);
});

test('then en double = erreur, rien de la branche double ne s’exécute', async () => {
  const src = 'a = 4\nb = 5\ncheck a/b\nif dif\nthen send "A" to 166.016.016\nthen send "B" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.ok(analysis.errors.some((e) => /en double/.test(e.msg)));
  assert.equal(result.ok, false); // pré-vol : le programme n’exécute pas
  assert.deepEqual(outputs(lines), []);
});

test('then sans if = erreur, rien ne s’exécute', async () => {
  const src = 'then send "X" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.ok(analysis.errors.some((e) => /sans if/.test(e.msg)));
  assert.equal(result.ok, false);
  assert.deepEqual(outputs(lines), []);
});

/* ── §6 · attentes et interruptions ── */
test('§6 interruption verbatim (then unwait "1") : la wait cesse d’attendre', async () => {
  const src = 'wait(temp=650)\nif alert from 166.016.016\nthen unwait "1"\n';
  const { analysis, result } = await runSource(src, { fakeInbox: [{ type: 'alert', from: '166.016.016', text: 'T' }] });
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
});

test('§6 « then unwait » sans numéro : la page contredit sa table « unwait "2" » — erreur franche', () => {
  const src = 'wait(temp=650)\nif alert from 166.016.016\nthen unwait\n';
  const { errors } = analyze(src);
  assert.ok(errors.some((e) => /unwait/.test(e.msg)), 'erreur unwait attendue');
});

test('§12 interruption de wait temporelle : if time => (2) puis stop engine', async () => {
  const src = 'wait(temp=650)\nif time => (2)\nthen stop engine\n';
  const { analysis, result, events } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
  assert.ok(events.some((e) => e.type === 'machine' && e.action === 'stop'), 'ENGINE → STOP attendu');
});

/* ── §12 · while / else / fréquence (exemple validé verbatim) ── */
test('§12 programme verbatim while + frequency + else (analyse propre)', () => {
  const src = 'always repeat frequency(120)\n    while temp => 650 and engine = on\n        send "RAS" to 166.016.016 frequency(12)\n    else\n        send "DANGER" to 166.016.016\n';
  const { errors } = analyze(src);
  assert.deepEqual(errors, []);
});

test('§12 while … else : else exécuté une seule fois quand la condition devient fausse', async () => {
  const src = 'engine = off\nwhile engine = on\n    send "LOOP" to 166.016.016\nelse\n    send "DANGER" to 166.016.016\n';
  const { analysis, result, lines } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  const danger = outputs(lines).filter((l) => l.includes('DANGER'));
  assert.equal(danger.length, 1);
});

test('§12 not engine = on : démarre uniquement si moteur éteint', async () => {
  const src = 'if not engine = on\nthen start engine\n';
  const { analysis, result, events } = await runSource(src);
  assert.deepEqual(analysis.errors, []);
  assert.equal(result.ok, true);
  assert.ok(events.some((e) => e.type === 'machine' && e.action === 'start'));
});

/* ── §7 · calcul, précision 2 décimales, modulo ── */
test('§7 10 / 3 = 3.33, 10 % 3 = 1, simp/random préfixés', () => {
  assert.equal(evalExpr('10 / 3'), 3.33);
  assert.equal(evalExpr('10 % 3'), 1);
  assert.equal(evalExpr('simp(12.7)+'), 13);
  assert.equal(evalExpr('simp(12.7)-'), 12);
  assert.equal(evalExpr('abs(-15)'), 15);
  assert.equal(evalExpr('max(3, 7)'), 7);
  assert.equal(evalExpr('min(3, 7)'), 3);
});

/* ── §10 · message d'erreur verbatim ── */
test('§10 instruction inconnue : « Syntax unknown and undefined. »', () => {
  const { errors } = analyze('zxqwblergh blah\n');
  assert.ok(errors.some((e) => e.msg === 'Syntax unknown and undefined.'));
});
