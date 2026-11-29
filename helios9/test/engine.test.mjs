/* ═══════════════════════════════════════════════════════════
   HELIOS-9 · tests du moteur HEL-Lang (spec Notion validée)
   ───────────────────────────────────────────────────────────
   Exécution :  npm test
   Couvre : 1) tous les programmes du seed analysent sans
   erreur ni avertissement inattendu ;
   2) grand-finale.program (vitrine 3D) spécifique ;
   3) sémantique du langage validé (check/dif, while/else,
   commandes personnalisées/return, repeat, approb/confirm,
   log, interruptions de wait, Command useless) ;
   4) le cache d'analyse.
   ═══════════════════════════════════════════════════════════ */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { analyze, parseProgram, simulate, evalExpr } from '../js/lang/hel.js';
import { seedComputers, seedSharedRoot } from '../js/data/seed.js';

/* ── Utilitaires ─────────────────────────────────────── */
function* walk(node, prefix = '') {
  if (!node) return;
  const children = node.children ?? [];
  for (const child of children) {
    const next = `${prefix}${child.name}/`;
    if (Array.isArray(child.children)) yield* walk(child, next);
    else if (/\.program$/.test(child.name)) yield { path: `${prefix}${child.name}`, content: child.content ?? '', node: child };
  }
}
const allSeedFiles = () => {
  const out = [];
  for (const computer of seedComputers()) for (const f of walk(computer.fs)) out.push({ ...f, computer });
  for (const f of walk(seedSharedRoot())) out.push({ ...f, computer: null });
  return out;
};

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
const outputs = (lines) => lines.filter((l) => l.type === 'out').map((l) => l.text);

/* ── 1. Seed ─────────────────────────────────────────── */
test('le seed embarque au moins 13 programmes HEL-Lang', () => {
  assert.ok(allSeedFiles().length >= 13, `attendu ≥13 fichiers, obtenu ${allSeedFiles().length}`);
});

for (const file of allSeedFiles()) {
  test(`analyse propre : ${file.path}`, () => {
    const ctx = file.computer ? { computer: file.computer } : {};
    const { errors, warnings } = analyze(file.content, ctx);
    assert.deepEqual(errors, [], `erreurs:\n${JSON.stringify(errors, null, 2)}`);
    const unexpected = warnings.filter((w) => !/n'est pas installé/.test(w.msg));
    assert.deepEqual(unexpected, [], `avertissements inattendus:\n${JSON.stringify(unexpected, null, 2)}`);
  });
}

test('grand-finale.program : analyse propre et se termine en simulation', async () => {
  const propulsion = seedComputers().find((c) => c.id === 'c-engine');
  const grand = [...walk(propulsion.fs)].find((f) => f.path.endsWith('grand-finale.program'));
  assert.ok(grand, 'grand-finale.program introuvable dans PROPULSION-1/Showcase');
  const { errors, warnings } = analyze(grand.content, { computer: propulsion });
  assert.deepEqual(errors, []);
  assert.deepEqual(warnings, []);

  const kinds = [];
  const events = [];
  const result = await simulate(parseProgram(grand.content), {
    computer: propulsion,
    paceMs: 0,
    cyclePauseMs: 0,
    emit: (type, text) => { if (type === 'err') kinds.push(`err:${text}`); },
    onEvent: (evt) => events.push(evt),
  });
  assert.equal(result.ok, true, `simulation en échec (${kinds.join(' | ')})`);
  const types = new Set(events.map((e) => e.type));
  for (const required of ['program-start', 'cycle', 'line', 'set', 'ask', 'machine', 'show', 'send', 'done']) {
    assert.ok(types.has(required), `événement Atelier 3D manquant : ${required}`);
  }
  const done = events.findLast((e) => e.type === 'done');
  assert.equal(done?.ok, true);
});

/* ── 2. Fonctions & expressions ──────────────────────── */
test('evalExpr : arithmétique, comparaisons, priorité, arrondi', () => {
  assert.equal(evalExpr('2 + 3 * 4', new Map()), 14);
  assert.equal(evalExpr('(2 + 3) * 4', new Map()), 20);
  assert.ok(evalExpr('fuel >= 60', new Map([['fuel', 61.9]])));
  assert.ok(!evalExpr('temp > 650', new Map([['temp', 644]])));
  assert.equal(evalExpr('10 / 3', new Map()), 3.33);          // 2 décimales
  assert.equal(evalExpr('simp(12.7)+', new Map()), 13);
  assert.equal(evalExpr('simp(12.7)-', new Map()), 12);
  assert.equal(evalExpr('abs(-15)', new Map()), 15);
  assert.equal(evalExpr('min(3, 7)', new Map()), 3);
  assert.equal(evalExpr('max(3, 7)', new Map()), 7);
  assert.ok(evalExpr('btwn(630, 600, 700)', new Map()));      // strictement entre
  assert.ok(!evalExpr('btwn(650, 650, 700)', new Map()));     // borne exclue
  assert.equal(evalExpr('random(2, 2)', new Map()), 2);       // bornes incluses
});

/* ── 3. Conditions : not / else if / check + if dif ──── */
test('else if : enchaîne les branches, seule la prise s’exécute', async () => {
  const { result, lines } = await runSource('temp = 400\nif temp > 700\n    show "a"\nelse if temp > 100\n    show "b"\nelse\n    show "c"\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] b']);
});

test('not inverse un condition', async () => {
  const { result, events } = await runSource('engine = off\nif not engine = on\n    then start engine\n');
  assert.equal(result.ok, true);
  const machines = events.filter((e) => e.type === 'machine');
  assert.equal(machines.length, 1);
  assert.equal(machines[0].action, 'start');
});

test('analyse propre : check + if dif ; erreur sans check', () => {
  const ok = analyze('ask temp\ncheck temp/last_temp\nif dif\n    then show temp\n');
  assert.deepEqual(ok.errors, []);
  const bad = analyze('ask temp\nif dif\n    then show temp\n');
  assert.ok(bad.errors.some((e) => /sans « check »/.test(e.msg)), 'if dif sans check doit échouer');
});

test('check + if dif : le programme complet s’exécute', async () => {
  const { result } = await runSource('ask temp\ncheck temp/last_temp\nif dif\n    then log "delta"\n');
  assert.equal(result.ok, true);
});

/* ── 4. Boucles ─────────────────────────────────────── */
test('repeat (3) exécute le corps exactement 3 fois', async () => {
  const { result, lines } = await runSource('x = 0\nrepeat (3)\n    x = x + 1\nshow x\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] x = 3']);
});

test('while … else : le else s’exécute une fois quand la condition tombe', async () => {
  const { result, lines } = await runSource('x = 0\nwhile x < 3\n    x = x + 1\nelse\n    show "fini"\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] fini']);
});

test('while … else : le else s’exécute même si le corps n’est jamais entré', async () => {
  const { result, lines } = await runSource('x = 10\nwhile x < 3\n    x = x + 1\nelse\n    show "fini"\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] fini']);
});

test('while combiné and', async () => {
  const { result, lines } = await runSource('x = 0\nengine = on\nwhile x < 2 and engine = on\n    x = x + 1\nshow x\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] x = 2']);
});

test('break quitte uniquement la boucle courante', async () => {
  const { result, lines } = await runSource('x = 0\nalways repeat\n    repeat (5)\n        x = x + 1\n        if x >= 2\n            break\n    stop repeat\nshow x\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] x = 2']);
});

test('continue passe à l’itération suivante', async () => {
  const { result, lines } = await runSource('x = 0\nsomme = 0\nrepeat (4)\n    x = x + 1\n    if x = 2\n        continue\n    somme = somme + x\nshow somme\n');
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] somme = 8']); // 1+3+4
});

test('break en dehors d’une boucle est une erreur', () => {
  const { errors } = analyze('break\n');
  assert.ok(errors.some((e) => /break en dehors/.test(e.msg)));
});

/* ── 5. Commandes personnalisées ──────────────────────── */
test('commande personnalisée + return ; result exposé à l’appelant', async () => {
  const { result, lines } = await runSource(
    'create command carre (n)\n    y = n * n\n    return y\ncarre (4)\nshow result\n'
  );
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] result = 16']);
});

test('prime « temp\' » lit la valeur de la commande personnalisée', async () => {
  const { result, lines } = await runSource(
    "create command loi (n)\n    n2 = n * 10\n    return n2\nloi (7)\nshow n2'\n"
  );
  assert.equal(result.ok, true);
  assert.deepEqual(outputs(lines), ['[sortie] 70']);
});

test('commande personnalisée : paramètre manquant = erreur', () => {
  const { errors } = analyze('create command go (a, b)\n    show a\ngo (1)\n');
  assert.ok(errors.some((e) => /paramètre\(s\) obligatoire\(s\) manquant/.test(e.msg)));
});

test('commande personnalisée : paramètre en trop = erreur', () => {
  const { errors } = analyze('create command go (a)\n    show a\ngo (1, 2)\n');
  assert.ok(errors.some((e) => /paramètre\(s\) en trop/.test(e.msg)));
});

test('commande personnalisée inconnue = erreur', () => {
  const { errors } = analyze('rapide (3)\n');
  assert.ok(errors.some((e) => /inconnue/.test(e.msg)));
});

test('une erreur dans une commande arrête la commande, pas le programme', async () => {
  const { result, lines } = await runSource(
    'create command fragile (a)\n    x = 1 / 0\n    show "jamais affichée"\nfragile (1)\nshow "toujours affichée"\n'
  );
  assert.equal(result.ok, true);
  assert.ok(outputs(lines).some((l) => l.includes('toujours affichée')));
});

/* ── 6. Réseau : approb / confirm / reply / receive ─── */
test('confirm (5) sans réponse possible : la branche else s’exécute', async () => {
  const { result, lines } = await runSource(
    'approb engine = on to 166.016.002\nconfirm (5)\nelse\n    send "NO RESPONSE"\n'
  );
  assert.equal(result.ok, true);
  assert.ok(lines.some((l) => l.text.includes('NO RESPONSE')));
});

test('confirm (150) : la confirmation simulée arrive, else exclu', async () => {
  const { result, lines } = await runSource(
    'approb engine = on to 166.016.002\nconfirm (150)\nelse\n    send "NO RESPONSE"\n'
  );
  assert.equal(result.ok, true);
  assert.ok(!lines.some((l) => l.text.includes('NO RESPONSE')));
});

test('receive only wtd (…) from (…) filtre par type et expéditeur', async () => {
  const { result, lines } = await runSource(
    'receive only wtd (alert) from (166.016.016)\nreply "DONE"\n',
    { fakeInbox: [{ type: 'alert', from: '166.016.016', text: 'TEST ALERTE' }] }
  );
  assert.equal(result.ok, true);
  assert.ok(lines.some((l) => l.text.includes('166.016.016')));
});

/* ── 7. Attentes & interruptions ─────────────────────── */
test('wait (n) suivi d’une interruption résout dans le temps', async () => {
  const { result, events } = await runSource('wait (30)\nif time => 2\n    then unwait\n');
  assert.equal(result.ok, true);
  assert.ok(events.some((e) => e.type === 'wait'));
});

test('interruption sans effet utile → Command useless at line N.', async () => {
  const { lines } = await runSource(
    'wait (50)\nif alert from 166.016.016\n    ask hull\n',
    { fakeInbox: [{ type: 'alert', from: '166.016.016', text: 'TEST' }] }
  );
  assert.ok(lines.some((l) => /Command useless at line \d+\./.test(l.text)));
});

/* ── 8. Journal ──────────────────────────────────────── */
test('log + show log : le journal est consultable et non destructif', async () => {
  const { result, lines } = await runSource('log "Moteur arrêté"\nshow log\n');
  assert.equal(result.ok, true);
  assert.ok(outputs(lines).some((l) => l.includes('Moteur arrêté')));
});

test('clear log vide le journal', async () => {
  const { result, lines } = await runSource('log "temp"\nclear log\nshow log\n');
  assert.equal(result.ok, true);
  assert.ok(outputs(lines).some((l) => l.includes('journal] vide')));
});

/* ── 9. Gestion des erreurs ──────────────────────────── */
test('commande inconnue : « Syntax unknown and undefined. »', () => {
  const { errors } = analyze('blorfle 42\n');
  assert.deepEqual(errors.map((e) => e.msg), ['Syntax unknown and undefined.']);
});

test('erreur d’exécution : printf format « Error at line N: … »', async () => {
  const { result, lines } = await runSource('x = 1\ny = x + variable_absente\n');
  assert.equal(result.ok, false);
  assert.ok(lines.some((l) => /^Error at line \d+: /.test(l.text)));
});

/* ── 10. Cache & performance ─────────────────────────── */
test('analyse mise en cache : même référence, LRU cohérent', () => {
  const { content } = [...walk(seedComputers()[0].fs)][0];
  const a = analyze(content, { computer: { id: 'c-engine' } });
  const b = analyze(content, { computer: { id: 'c-engine' } });
  assert.equal(a, b, 'le cache doit renvoyer la même référence');
});

test('performance : analyse < 15 ms en régime d’amorçage', () => {
  const { content } = [...walk(seedComputers()[0].fs)][0];
  analyze(content, { computer: { id: 'c-engine' } }); // amorce
  const t0 = performance.now();
  for (let i = 0; i < 200; i++) analyze(`${content}\n# ping ${i}`, { computer: { id: 'c-engine' } });
  const avg = (performance.now() - t0) / 200;
  assert.ok(avg < 15, `analyse trop lente : ${avg.toFixed(2)} ms en moyenne`);
});
