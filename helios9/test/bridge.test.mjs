/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · tests du pont helBridge (chemin réel de la GUI)
   Ces tests prouvent que la GUI exécute le moteur C++ (WASM),
   pas le repli — et verrouillent la forme d'événements plate
   attendue par l'Atelier 3D.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { simulate, analyze, status } from '../js/bridge/helBridge.js';

const collect = () => {
  const lines = [];
  const events = [];
  return { lines, events,
    ctx: (extra = {}) => ({
      paceMs: 0, cyclePauseMs: 0,
      emit: (type, text) => lines.push({ type, text }),
      onEvent: (evt) => events.push(evt),
      ...extra,
    }),
  };
};

test('pont : moteur WASM (C++) effectivement chargé', async () => {
  const s = await status();
  assert.equal(s.backend, 'wasm', `backend attendu « wasm », obtenu « ${s.backend} » (${s.error?.message ?? 'pas d’erreur'})`);
  assert.match(s.version, /^hel-engine /);
});

test('pont : analyze est synchrone et fournit l’analyse hel.js', () => {
  const a = analyze('x = 1\n', {});
  assert.ok(Array.isArray(a.errors) && Array.isArray(a.warnings));
});

test('pont : §1 check/dif — résultat exact via le moteur C++', async () => {
  const { lines, ctx } = collect();
  const res = await simulate(
    'a = 4\nb = 5\ncheck a/b\nif dif\nthen send "DIF" to 166.016.016\nelse\nsend "SAME" to 166.016.016\n', ctx());
  assert.equal(res.ok, true);
  assert.deepEqual(lines.filter((l) => l.type === 'tx').map((l) => l.text),
    ['166.016.900 → 166.016.016 : « DIF » (message)']);
});

test('pont : événements à plat compatibles Atelier (set/ask/machine/show + cycle numéroté)', async () => {
  const { events, ctx } = collect();
  const res = await simulate('always repeat\n    x = 1\nshow x\n', ctx());
  assert.equal(res.ok, true);
  const set = events.find((e) => e.type === 'set');
  assert.equal(typeof set.name, 'string');
  assert.equal(typeof set.value, 'number');
  const show = events.find((e) => e.type === 'show');
  assert.equal(typeof show.value, 'number');
  assert.ok(events.some((e) => e.type === 'cycle' && typeof e.cycle === 'number'));
});

test('pont : grand-finale.program — ok, événements Atelier 3D présents', async () => {
  const { readFileSync } = await import('node:fs');
  const src = readFileSync(new URL('../engine-cpp/tests/fixtures/PROPULSION-1/Showcase/grand-finale.program', import.meta.url), 'utf8');
  const { events, ctx } = collect();
  const res = await simulate(src, ctx());
  assert.equal(res.ok, true);
  assert.equal(res.outputs, 12);
  for (const t of ['program-start', 'cycle', 'line', 'set', 'ask', 'machine', 'show', 'send', 'done']) {
    assert.ok(events.some((e) => e.type === t), `événement manquant : ${t}`);
  }
  const done = [...events].reverse().find((e) => e.type === 'done');
  assert.ok(done.ok === 1 || done.ok === true);
});

test('pont : événements ligne par ligne + STOP entre deux lignes (cadence respectée)', async () => {
  const calls = [];
  const signal = { aborted: false };
  let count = 0;
  const emit = (type, text) => {
    calls.push([type, text]);
    if (++count === 2) signal.aborted = true;   // demande d’arrêt après 2 lignes
  };
  const res = await simulate('start engine\nstart cooler\nstart alarm\n', {
    paceMs: 0, cyclePauseMs: 0, emit, onEvent: () => {}, signal,
  });
  assert.equal(res.aborted, true);
  assert.ok(calls.length <= 2, `STOP doit interrompre le rejeu, reçu ${calls.length} lignes`);
});

test('pont : axes joystick transportés au moteur WASM (phase 2) — x% power', async () => {
  const { events, ctx } = collect();
  const res = await simulate(
    "ask x\nx% power engine(x')\n",
    ctx({ joystick: { x: -506, y: 0 } }));
  assert.equal(res.ok, true);
  const power = events.find((e) => e.type === 'machine' && e.action === 'power' && e.machine === 'engine');
  assert.equal(power?.value, 1012);   // 2000 (défaut) × 0.506
});

test('pont : nominal donnée par appareil transporté à ex2', async () => {
  const { events, ctx } = collect();
  const res = await simulate(
    "ask x\nx% power engine(x')\n",
    ctx({ joystick: { x: -506, y: 0 }, nominalPower: { engine: 4000 } }));
  assert.equal(res.ok, true);
  const power = events.find((e) => e.type === 'machine' && e.action === 'power' && e.machine === 'engine');
  assert.equal(power?.value, 2024);   // 4000 × 0.506
});

test('pont : axes absents → capteur x/y à 0 (comportement inchangé, sans véhicule joystick)', async () => {
  const { lines, events, ctx } = collect();
  const res = await simulate(
    "ask x\nx% power engine(x')\n",
    ctx());
  assert.equal(res.ok, true);
  const power = events.find((e) => e.type === 'machine' && e.action === 'power' && e.machine === 'engine');
  assert.equal(power?.value, 0);
  assert.deepEqual(lines.filter((l) => l.type === 'dim').map((l) => l.text),
    ['[sonde] x ← 0']);
});
