/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · « x% / y% power » — proportion joystick → puissance
   Source : demande du 2026-11-29 (manette, −1000…1000).
   Sémantique figée ici ; l'engine-cpp suit le même contrat.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { analyze, parseProgram, simulate } from '../js/lang/hel.js';

const runSource = async (source, ctx = {}) => {
  const lines = [];
  const events = [];
  const result = await simulate(parseProgram(source), {
    computer: ctx.computer ?? null,
    paceMs: 0,
    cyclePauseMs: 0,
    emit: (type, text) => lines.push({ type, text }),
    onEvent: (evt) => events.push(evt),
    fakeInbox: ctx.fakeInbox,
    joystick: ctx.joystick,
    nominalPower: ctx.nominalPower,
    defaultNominalPower: ctx.defaultNominalPower,
  });
  return { result, lines, events };
};
const outputs = (lines) => lines.filter((l) => l.type === 'out' || l.type === 'tx').map((l) => l.text);
const powerOf = (events, machine) => events.find((e) => e.type === 'machine' && e.action === 'power' && e.machine === machine)?.value;

test('x% power engine(x′) — |x|/1000 × nominale ; x′ = valeur transformée', async () => {
  const { result, lines, events } = await runSource(
    "ask x\nx% power engine(x')\nshow x'\n",
    { joystick: { x: -506, y: 0 } });
  assert.equal(result.ok, true);
  assert.equal(powerOf(events, 'engine'), 1012);            // 2000 × 0.506
  assert.deepEqual(outputs(lines), ['[sortie] 1012']);
});

test('y% power — symétrique, proportionnelle à l’axe Y', async () => {
  const { result, events } = await runSource(
    "ask y\ny% power cooler(y')\n",
    { joystick: { x: 0, y: 750 } });
  assert.equal(result.ok, true);
  assert.equal(powerOf(events, 'cooler'), 1500);            // 2000 × 0.75
});

test('axe inchangé par la commande sur l’autre axe (x=-506, y=0 → y% = 0)', async () => {
  const { events } = await runSource("y% power engine(y')\n", { joystick: { x: -506, y: 0 } });
  assert.equal(powerOf(events, 'engine'), 0);
});

test('nominal donné par appareil (ctx.nominalPower) — engine 4000', async () => {
  const { events } = await runSource("x% power engine(x')\n",
    { joystick: { x: -506 }, nominalPower: { engine: 4000 } });
  assert.equal(powerOf(events, 'engine'), 2024);            // 4000 × 0.506
});

test('nominal par défaut surchargeable (ctx.defaultNominalPower = 1000)', async () => {
  const { events } = await runSource("x% power engine(x')\n",
    { joystick: { x: -506 }, defaultNominalPower: 1000 });
  assert.equal(powerOf(events, 'engine'), 506);
});

test('nominal sauvage « * » pour toute machine (ctx.nominalPower { *: 3000 })', async () => {
  const { events } = await runSource("x% power cooler(x')\n",
    { joystick: { x: -506 }, nominalPower: { '*': 3000 } });
  assert.equal(powerOf(events, 'cooler'), 1518);
});

test('toute machine ayant une puissance nominale est cible (generator, shields…)', async () => {
  const { events } = await runSource("x% power shields(s')\n",
    { joystick: { x: 1000 }, nominalPower: { shields: 800 } });
  assert.equal(powerOf(events, 'shields'), 800);
});

test('la cible « on/off » n’est pas écrasée par la commande (machines conservées)', async () => {
  const { result, lines } = await runSource(
    "engine = on\nx% power engine(x')\nif engine = on\n    then show \"toujours on\"\n",
    { joystick: { x: -506 } });
  assert.equal(result.ok, true);
  assert.ok(outputs(lines).includes('[sortie] toujours on'));
});

test('exemple verbatim de la demande : always repeat / ask x / if x < 0 / x% power engine(x′)', async () => {
  const { result, events } = await runSource(
    "always repeat\n    ask x\n    if x < 0\n        then x% power engine(x')\n",
    { joystick: { x: -506 } });
  assert.equal(result.ok, true);
  assert.equal(powerOf(events, 'engine'), 1012);
});

test('syntaxe incomplète acceptée nulle part : « x% power engine » → erreur d’analyse', () => {
  const { errors } = analyze('x% power engine\n');
  assert.ok(errors.some((e) => /x% power/.test(e.msg)), JSON.stringify(errors));
});

test('analyse propre pour la forme complète', () => {
  const { errors } = analyze("x% power engine(x')\n");
  assert.deepEqual(errors, []);
});

test('sortie nominale hors joystick (clés négatives grandes) : x = −1000 → nominale entière', async () => {
  const { events } = await runSource("x% power engine(x')\n",
    { joystick: { x: -1000 }, nominalPower: { engine: 2000 } });
  assert.equal(powerOf(events, 'engine'), 2000);
});
