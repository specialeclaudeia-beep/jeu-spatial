/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · étape A (29/11/2026) — STOP arrête tout, et le
   moteur utilisé est toujours dit (aucun repli silencieux).
   Avant : après STOP, helBridge.js envoyait quand même tous les
   événements du programme (l'arrêt ne touchait que l'affichage).
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { simulate, status, _forceBackendForTests, JS_FALLBACK_NOTICE, STALE_WASM_NOTICE } from '../js/bridge/helBridge.js';

const PROGRAMME = 'start engine\nstart cooler\nstart alarm\nshow "fin"\n';

/* Lance PROGRAMME et demande STOP juste après la n-ième ligne « machine » affichée.
   Compte tout ce qui arrive APRÈS la demande d'arrêt. */
async function runAndStop(n) {
  const signal = { aborted: false };
  let machineLines = 0;
  const after = { lines: 0, events: 0 };
  const seen = { lines: [], events: [] };
  const res = await simulate(PROGRAMME, {
    paceMs: 0, cyclePauseMs: 0, signal,
    emit: (type, text) => {
      if (signal.aborted) after.lines++;
      seen.lines.push({ type, text });
      if (type === 'machine' && ++machineLines === n) signal.aborted = true;
    },
    onEvent: (evt) => { if (signal.aborted) after.events++; seen.events.push(evt); },
  });
  return { res, after, seen };
}

/* ── moteur C++ (WASM) — chemin normal du pont ── */
test('STOP (moteur C++) : plus aucune ligne ni aucun événement après l’arrêt', async () => {
  assert.equal((await status()).backend, 'wasm');
  const { res, after } = await runAndStop(2);
  assert.equal(res.aborted, true);
  assert.equal(after.lines, 0, 'des lignes sont parties après STOP');
  assert.equal(after.events, 0, 'des événements sont partis après STOP');
});

test('STOP (moteur C++) : arrêt demandé avant le départ → rien du tout', async () => {
  const lines = []; const events = [];
  const res = await simulate(PROGRAMME, {
    paceMs: 0, signal: { aborted: true },
    emit: (t, x) => lines.push(x), onEvent: (e) => events.push(e),
  });
  assert.equal(res.aborted, true);
  assert.deepEqual(lines, []);
  assert.deepEqual(events, []);
});

test('sans STOP (moteur C++) : tous les événements arrivent (témoin)', async () => {
  const events = [];
  const res = await simulate(PROGRAMME, { paceMs: 0, emit: () => {}, onEvent: (e) => events.push(e) });
  assert.equal(res.aborted, false);
  assert.equal(events.filter((e) => e.type === 'machine').length, 3);
  assert.ok(events.some((e) => e.type === 'done'));
});

test('module WASM plus ancien que les sources C++ : le pont le dit dans le terminal', async () => {
  const s = await status();
  const lines = [];
  await simulate('show 1\n', { paceMs: 0, emit: (type, text) => lines.push({ type, text }) });
  const notice = lines.find((l) => l.type === 'warn' && l.text.startsWith('Module WASM plus ancien'));
  if (s.staleWasm) {
    assert.ok(notice, 'le terminal doit dire que le module WASM est ancien');
    assert.equal(notice.text, STALE_WASM_NOTICE(s.version));
  } else {
    assert.equal(notice, undefined);
  }
});

/* ── repli sur hel.js (moteur JS historique) ── */
test('repli JS : visible dans le terminal à chaque exécution', async () => {
  await _forceBackendForTests('js');
  assert.equal((await status()).backend, 'js');
  const lines = [];
  const res = await simulate('show 1\n', { paceMs: 0, emit: (type, text) => lines.push({ type, text }) });
  assert.equal(res.ok, true);
  assert.deepEqual(lines[0], { type: 'warn', text: JS_FALLBACK_NOTICE });
});

test('STOP (repli JS) : plus aucune ligne ni aucun événement après l’arrêt', async () => {
  await _forceBackendForTests('js');
  const { res, after, seen } = await runAndStop(2);
  assert.equal(res.aborted, true);
  assert.equal(after.lines, 0, 'des lignes sont parties après STOP');
  assert.equal(after.events, 0, 'des événements sont partis après STOP');
  assert.equal(seen.events.some((e) => e.type === 'done'), false, '« done » ne doit pas partir après STOP');
});

test('sans STOP (repli JS) : tout arrive (témoin)', async () => {
  await _forceBackendForTests('js');
  const events = [];
  const res = await simulate(PROGRAMME, { paceMs: 0, emit: () => {}, onEvent: (e) => events.push(e) });
  assert.equal(res.aborted, false);
  assert.equal(events.filter((e) => e.type === 'machine').length, 3);
  assert.ok(events.some((e) => e.type === 'done'));
});
