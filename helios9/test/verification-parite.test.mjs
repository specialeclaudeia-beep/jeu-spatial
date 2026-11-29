/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · étape B (29/11/2026) — la vérification en C++ donne les MÊMES
   messages que l'ancienne vérification JS (hel.js, analyze), sauf les écarts
   voulus listés plus bas (le C++ fait foi).

   Le test compile l'outil en ligne de commande du moteur (engine-cpp/build/hel,
   avec make) puis lui fait vérifier chaque programme (« hel check - --json »).
   Sans compilateur C++ (make, g++), le test est marqué « ignoré » avec la raison.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyze } from '../js/lang/hel.js';
import { CORPUS } from './verification-corpus.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const ENGINE = join(ROOT, 'engine-cpp');
const HEL = join(ENGINE, 'build', process.platform === 'win32' ? 'hel.exe' : 'hel');

let buildError = null;
try {
  execFileSync('make', ['-s', '-C', ENGINE, 'cli'], { stdio: 'pipe' });
} catch (e) {
  buildError = `outil C++ non compilé (make / g++ absent ?) : ${String(e.message).split('\n')[0]}`;
}

const toJsCtx = (ctx) => {
  const out = {};
  if (ctx?.devices) out.nominalPower = Object.fromEntries(ctx.devices.map((d) => [d, 1000]));
  if (ctx?.installed) out.computer = { name: ctx.computer, components: ctx.installed.map((m) => ({ machineKey: m })) };
  return out;
};
const cppCheck = (source, ctx) => {
  const args = ['check', '-', '--json'];
  if (ctx?.devices) args.push('--devices', ctx.devices.join(';'));
  if (ctx?.installed) args.push('--installed', ctx.installed.join(';'), '--computer', ctx.computer);
  let out;
  try { out = execFileSync(HEL, args, { input: source }).toString(); }
  catch (e) { out = e.stdout.toString(); }   // code 1 = programme refusé : la sortie JSON est là quand même
  const r = JSON.parse(out);
  return { errors: r.errors.map((d) => `${d.line}: ${d.message}`), warnings: r.warnings.map((d) => `${d.line}: ${d.message}`) };
};
const jsCheck = (source, ctx) => {
  const r = analyze(source, toJsCtx(ctx));
  return { errors: r.errors.map((d) => `${d.line}: ${d.msg}`), warnings: r.warnings.map((d) => `${d.line}: ${d.msg}`) };
};

/* ── 1. Mêmes messages que hel.js sur tout le corpus ── */
const ON_WARNING = /^\d+: Variable « (on|off) » utilisée avant d'être définie$/;
for (const c of CORPUS) {
  test(`parité vérification — ${c.name}`, { skip: buildError ?? false }, () => {
    const js = jsCheck(c.source, c.ctx);
    /* écart voulu n° 1 : on / off sont des valeurs écrites en dur, pas des variables (hel.js les signalait à tort) */
    js.warnings = js.warnings.filter((w) => !ON_WARNING.test(w));
    assert.deepEqual(cppCheck(c.source, c.ctx), js);
  });
}

/* ── 2. Mêmes messages sur les 13 programmes d'exemple d'Arena (engine-cpp/tests/fixtures) ── */
const programs = [];
const walk = (dir) => {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) walk(p);
    else if (name.endsWith('.program')) programs.push(p);
  }
};
walk(join(ENGINE, 'tests', 'fixtures'));
test('les 13 programmes d\'exemple sont trouvés', () => assert.equal(programs.length, 13));
for (const p of programs) {
  test(`parité vérification — exemple ${p.slice(ENGINE.length + 1)}`, { skip: buildError ?? false }, () => {
    const source = readFileSync(p, 'utf8');
    const js = jsCheck(source);
    js.warnings = js.warnings.filter((w) => !ON_WARNING.test(w));
    assert.deepEqual(cppCheck(source), js);
  });
}

/* ── 3. Écarts voulus : le C++ fait foi (réponses de Gwenaël du 29/11 et corrections) ── */
const SONDE_TEMP = '1: Sonde « temp » lue sans « ask » préalable (valeur nominale en simulation)';
const MACHINES = 'engine, cooler, alarm, generator, airlock, lights, shields, reactor';
const SONDES = 'temp, pressure, fuel, hull, o2, motion, voltage, x, y';
const ECARTS = [
  { name: 'unwait seul = annule l\'attente en cours (Gwenaël)', source: 'wait(temp=650)\nif time =< (152)\nthen unwait\n',
    cpp: { errors: [], warnings: [SONDE_TEMP] } },
  { name: 'unwait mal écrit : le message cite les deux formes', source: 'unwait 2\n',
    cpp: { errors: ['1: Syntaxe : unwait  ou  unwait "2"'], warnings: [] } },
  { name: 'engine = start (state) : exemple Notion § 4 (on / off, Gwenaël)',
    source: 'create command start_engine (state, power)\n    engine = start (state)\n    put power(engine) to (power)\nstart_engine (on, 3000)\n',
    cpp: { errors: [], warnings: [] } },
  { name: 'start (état) écrit en dur : on ou off seulement', source: 'engine = start (3)\nengine = start ("oui")\nengine = start (off)\n',
    cpp: { errors: ['1: start (état) attend on ou off, pas « 3 »', '2: start (état) attend on ou off, pas « "oui" »'], warnings: [] } },
  { name: 'start (état) sur un appareil inconnu', source: 'truc = start (on)\n',
    cpp: { errors: [`1: Machine « truc » inconnue — connues : ${MACHINES}`], warnings: [] } },
  { name: 'start (état) vide', source: 'engine = start ()\n',
    cpp: { errors: ['1: Syntaxe : <appareil> = start (<état>) — l\'état est on ou off'], warnings: [] } },
  { name: 'start (état) avec un nom composé déclaré', source: 'engine 2 = start (off)\n', ctx: { devices: ['engine 2'] },
    cpp: { errors: [], warnings: [] } },
  { name: 'ask start : erreur claire, rien d\'inventé (exemple Notion § 6)',
    source: 'wait(temp=650)\nif alert from 166.016.016\n    ask start\nthen unwait\n',
    cpp: { errors: [`3: « ask start » n'est pas défini : « start » est un mot du langage, pas un composant à lire — composants lisibles : ${SONDES}`], warnings: [SONDE_TEMP] } },
  { name: 'wait mal écrit : message clair (hel.js affichait une erreur JavaScript)', source: 'wait foo\n',
    cpp: { errors: ['1: wait : syntaxe invalide'], warnings: [] } },
  { name: 'and / or seulement comme mots entiers dans wait (hel.js coupait « sensor » en « sens »)',
    source: 'ask temp\nwait(sensor = 3 or temp = 4)\n',
    cpp: { errors: [], warnings: ['2: Variable « sensor » utilisée avant d\'être définie'] } },
  { name: 'majuscules acceptées pour les boucles (règle du moteur C++, inchangée)', source: 'ALWAYS REPEAT\n    ask temp\n',
    cpp: { errors: [], warnings: [] } },
  { name: 'lignes indentées sous confirm : erreur claire (étape D ; avant, sautées en silence)',
    source: 'approb engine = on to 166.016.002\nconfirm (150)\n    show "ok"\nelse\n    send "NO RESPONSE"\n',
    cpp: { errors: ['3: Lignes indentées sous « confirm » : la page ne définit pas ce bloc — la suite s\'écrit au même niveau que confirm (seul un else, au même niveau, est prévu si la confirmation n\'arrive pas)'], warnings: [] } },
];
for (const e of ECARTS) {
  test(`écart voulu — ${e.name}`, { skip: buildError ?? false }, () => {
    const cpp = cppCheck(e.source, e.ctx);
    assert.deepEqual(cpp, e.cpp);
    assert.notDeepEqual(jsCheck(e.source, e.ctx), cpp, 'si hel.js donne maintenant la même chose, déplacer ce cas dans le corpus');
  });
}

/* ── 4. La liste des commandes (docs/COMMANDES.md) est fabriquée depuis la table du C++ ── */
test('docs/COMMANDES.md est à jour avec la table des commandes du C++', { skip: buildError ?? false }, () => {
  const expected = execFileSync(HEL, ['commandes', '--markdown']).toString();
  const actual = readFileSync(join(ROOT, 'docs', 'COMMANDES.md'), 'utf8');
  assert.equal(actual, expected, 'refaire le fichier : engine-cpp/build/hel commandes --markdown > docs/COMMANDES.md');
});
