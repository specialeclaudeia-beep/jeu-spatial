/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · étape A (29/11/2026) — noms d'appareils composés
   et puissance proportionnelle, côté JS (hel.js, highlighter).
   Le moteur C++ fait foi : les mêmes cas sont vérifiés en C++
   dans engine-cpp/tests/test_noms_et_puissance.cpp ; ce fichier
   garde le côté JS (modèle web d'Arena) d'accord avec lui.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { analyze, parseProgram, simulate, isDeviceName } from '../js/lang/hel.js';
import { highlight } from '../js/lang/highlighter.js';
import { ENGINE_SOURCE_VERSION } from '../js/bridge/helBridge.js';

const BONS = ['engine', 'engine 2', 'engine 3', 'thruster left', 'haut gauche', 'nez bas',
  'roue arrière gauche', 'tuyère orientable du moteur central',
  'vérin du moteur de levage droit', '_aux', 'moteur_2 b', 'Engine 2', 'engine  2'];
const MAUVAIS = ['', ' ', '2 engine', '2', ' engine', 'engine ', 'engine-2', 'engine(2)',
  'engine\t2', "x'", 'engine = on', '"engine"', 'engine,cooler', 'engine;2', '(state)'];

const first = (line) => parseProgram(`${line}\n`).ordered[0];

const runSource = async (source, ctx = {}) => {
  const lines = [];
  const events = [];
  const result = await simulate(parseProgram(source), {
    computer: null, paceMs: 0, cyclePauseMs: 0,
    emit: (type, text) => lines.push({ type, text }),
    onEvent: (evt) => events.push(evt),
    joystick: ctx.joystick, nominalPower: ctx.nominalPower,
  });
  return { result, lines, events };
};
const lastPower = (events, machine) =>
  events.filter((e) => e.type === 'machine' && e.action === 'power' && e.machine === machine).at(-1)?.value;
const powerCount = (events, machine) =>
  events.filter((e) => e.type === 'machine' && e.action === 'power' && e.machine === machine).length;

/* ── 1. règle des noms (même liste que le test C++) ── */
test('noms : les noms composés du jeu sont acceptés', () => {
  for (const n of BONS) assert.equal(isDeviceName(n), true, `refusé à tort : « ${n} »`);
});
test('noms : les formes qui ne sont pas des noms sont refusées', () => {
  for (const n of MAUVAIS) assert.equal(isDeviceName(n), false, `accepté à tort : « ${n} »`);
});

/* ── 2. lecture des lignes ── */
test('lecture : start / stop / ask avec un nom composé', () => {
  assert.deepEqual([first('start engine 2').kind, first('start engine 2').machine], ['start', 'engine 2']);
  assert.deepEqual([first('stop thruster left').kind, first('stop thruster left').machine], ['stop', 'thruster left']);
  assert.equal(first('start roue arrière gauche').machine, 'roue arrière gauche');
  assert.equal(first('start engine  2').machine, 'engine  2');           // gardé exactement
  assert.equal(first('stop engine 2    # coupe le moteur 2').machine, 'engine 2');
  assert.equal(first('then start engine 2').machine, 'engine 2');
  assert.equal(first('ask capteur 2').name, 'capteur 2');
  assert.equal(first('stop repeat').kind, 'break');                    // inchangé
});
test('lecture : formes invalides jamais prises pour un nom', () => {
  assert.equal(first('start 2').kind, 'machine-bad');
  assert.equal(first('start engine-2').kind, 'machine-bad');
  assert.equal(first('start (state)').kind, 'machine-bad');
  assert.equal(first('ask temp-2').kind, 'ask-bad');
  assert.equal(first("x% power (x')").kind, 'power-bad');
  assert.equal(first("x% power engine-2 (x')").kind, 'power-bad');
  assert.equal(first("x% power 2 (x')").kind, 'power-bad');
});
test('lecture : x% / y% power — le nom est le texte entre « power » et la parenthèse', () => {
  const p = first("x% power engine 2 (x')");
  assert.deepEqual([p.kind, p.machine, p.axis, p.name, p.outPrime], ['power', 'engine 2', 'x', 'x', true]);
  const q = first("y% power thruster left(y')");
  assert.deepEqual([q.kind, q.machine, q.axis], ['power', 'thruster left', 'y']);
  const t = first('x% power roue arrière gauche (puissance)');
  assert.deepEqual([t.machine, t.name, t.outPrime], ['roue arrière gauche', 'puissance', false]);
});
test('lecture : put avec un nom composé (espace admise avant la parenthèse)', () => {
  for (const line of ['put power(engine 2) to (50)', 'put power (engine 2) to (50)']) {
    const n = first(line);
    assert.deepEqual([n.kind, n.prop, n.machine, n.exprSrc], ['put', 'power', 'engine 2', '50'], line);
  }
  const c = first('put engine 2 to (50)');
  assert.deepEqual([c.kind, c.machine], ['put', 'engine 2']);
});

/* ── 3. vérification (analyze) ── */
test('analyse : x% power sur un nom composé n’est pas une erreur', () => {
  const a = analyze("x% power engine 2 (x')\nshow x'\n", {});
  assert.deepEqual(a.errors, []);
});
test('analyse : start sur un appareil que le jeu ne déclare pas → erreur claire', () => {
  const a = analyze('start engine 2\n', {});
  assert.equal(a.errors.length, 1);
  assert.match(a.errors[0].msg, /Machine « engine 2 » inconnue/);
});
test('analyse : start sur un appareil déclaré par le jeu (table des nominales) → accepté', () => {
  const a = analyze('start engine 2\nstop thruster left\n', { nominalPower: { 'engine 2': 4000, 'thruster left': 1000 } });
  assert.deepEqual(a.errors, []);
  /* le cache ne mélange pas les deux cas */
  assert.equal(analyze('start engine 2\n', {}).errors.length, 1);
});

/* ── 4. exécution : puissance proportionnelle ── */
test('puissance : X positif, X négatif (même puissance), zéro', async () => {
  const nom = { 'engine 2': 4000 };
  assert.equal(lastPower((await runSource("x% power engine 2 (x')\n", { joystick: { x: 500, y: 0 }, nominalPower: nom })).events, 'engine 2'), 2000);
  assert.equal(lastPower((await runSource("x% power engine 2 (x')\n", { joystick: { x: -500, y: 0 }, nominalPower: nom })).events, 'engine 2'), 2000);
  assert.equal(lastPower((await runSource("x% power engine 2 (x')\n", { joystick: { x: 0, y: 900 }, nominalPower: nom })).events, 'engine 2'), 0);
});
test('puissance : exemple Notion (x = −562, nominale 1000 → 562) et x′', async () => {
  const { lines, events } = await runSource("x% power engine (x')\nshow x'\n", { joystick: { x: -562, y: 0 }, nominalPower: { engine: 1000 } });
  assert.equal(lastPower(events, 'engine'), 562);
  assert.ok(lines.some((l) => l.text === '[sortie] 562'));
});
test('puissance : Y proportionnel, doubler l’axe double la puissance', async () => {
  const nom = { 'thruster left': 1000 };
  assert.equal(lastPower((await runSource("y% power thruster left (y')\n", { joystick: { x: 0, y: 250 }, nominalPower: nom })).events, 'thruster left'), 250);
  assert.equal(lastPower((await runSource("y% power thruster left (y')\n", { joystick: { x: 0, y: 500 }, nominalPower: nom })).events, 'thruster left'), 500);
});
test('puissance : appareils indépendants (X sur engine 1, Y sur engine 2)', async () => {
  const { result, events } = await runSource("x% power engine 1 (x')\ny% power engine 2 (y')\n",
    { joystick: { x: 300, y: 800 }, nominalPower: { 'engine 1': 1000, 'engine 2': 2000 } });
  assert.equal(result.ok, true);
  assert.equal(lastPower(events, 'engine 1'), 300);
  assert.equal(lastPower(events, 'engine 2'), 1600);
});
test('puissance : un appareil non visé garde sa puissance (562 et 1000, écart 438)', async () => {
  const { events } = await runSource("x% power engine 1 (x')\nx% power engine 2 (x')\ny% power engine 1 (y')\n",
    { joystick: { x: 1000, y: 562 }, nominalPower: { 'engine 1': 1000, 'engine 2': 1000 } });
  assert.equal(lastPower(events, 'engine 1'), 562);
  assert.equal(lastPower(events, 'engine 2'), 1000);
  assert.equal(powerCount(events, 'engine 2'), 1);       // aucune compensation automatique
});
test('puissance : les noms proches ne se mélangent pas (engine, engine 2, engine 3)', async () => {
  const { events } = await runSource("x% power engine 2 (x')\n",
    { joystick: { x: 700, y: 0 }, nominalPower: { engine: 1000, 'engine 2': 1000, 'engine 3': 1000 } });
  assert.equal(lastPower(events, 'engine 2'), 700);
  assert.equal(powerCount(events, 'engine'), 0);
  assert.equal(powerCount(events, 'engine 3'), 0);
});
test('puissance : pas de retour automatique à la nominale (reste à 0)', async () => {
  const { result, events } = await runSource("x% power engine 2 (x')\nwait (10)\nshow \"fin\"\n",
    { joystick: { x: 0, y: 0 }, nominalPower: { 'engine 2': 4000 } });
  assert.equal(result.ok, true);
  assert.equal(powerCount(events, 'engine 2'), 1);
  assert.equal(lastPower(events, 'engine 2'), 0);
});
test('exécution : start / stop avec un nom composé', async () => {
  const { lines, events } = await runSource('start engine 2\nstop thruster left\n');
  assert.ok(events.some((e) => e.type === 'machine' && e.machine === 'engine 2' && e.action === 'start'));
  assert.ok(events.some((e) => e.type === 'machine' && e.machine === 'thruster left' && e.action === 'stop'));
  assert.ok(lines.some((l) => l.text === 'ENGINE 2 → START'));
});

/* ── 5. coloration ── */
test('coloration : un nom composé est colorié d’un seul bloc', () => {
  assert.match(highlight('start engine 2'), /<span class="tok-machine">engine 2<\/span>/);
  assert.match(highlight("x% power thruster left (x')"), /<span class="tok-machine">thruster left<\/span>/);
  assert.match(highlight('put power (roue arrière gauche) to (50)'), /<span class="tok-machine">roue arrière gauche<\/span>/);
  assert.match(highlight('start engine'), /<span class="tok-machine">engine<\/span>/);   // inchangé
});

/* ── 6. la version attendue par le pont est celle des sources C++ ── */
test('version : le pont attend la version écrite dans engine-cpp/src/version.hpp', () => {
  // Étape G : la version est écrite à un seul endroit (version.hpp), et capi.cpp la renvoie.
  const version = readFileSync(new URL('../engine-cpp/src/version.hpp', import.meta.url), 'utf8');
  const m = /#define\s+HEL_ENGINE_VERSION\s+"([^"]+)"/.exec(version);
  assert.equal(m?.[1], ENGINE_SOURCE_VERSION);
  const capi = readFileSync(new URL('../engine-cpp/src/capi.cpp', import.meta.url), 'utf8');
  assert.match(capi, /hel_engine_version\(void\)\s*\{\s*return\s+HEL_ENGINE_VERSION;/);
});
