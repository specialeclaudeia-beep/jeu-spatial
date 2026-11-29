/* ═══════════════════════════════════════════════════════════
   helBridge.js — pont GUI ↔ moteur HEL-Lang
   ───────────────────────────────────────────────────────────
   La GUI ne parle JAMAIS directement au moteur : elle passe par
   ce pont, ce qui permet de changer d'implémentation sans y
   toucher. Deux backends interchangeables :

   · « wasm » — moteur C++ (engine-cpp/, compilé via Emscripten).
     Sémantique validée par 111 vérifications natives (make test).
   · « js »   — hel.js historique (js/lang/hel.js), repli
     AUTOMATIQUE si le module WASM ne peut pas être chargé
     (navigateur ancien, fichier servi sans .wasm…). La GUI
     fonctionne dans les deux cas ; status() dit la vérité.

   L'analyse statique (`analyze`) reste fournie par hel.js dans
   les deux backends : elle n'est pas encore portée en C++
   (voir docs/INTEGRATION-GODOT.md, section « Périmètre »).

   Différences assumées du backend « wasm » (documentées) :
   · pas de cadence paceMs/cyclePauseMs en cours d'exécution —
     la simulation est instantanée ; le pont REJOUE les lignes
     avec la cadence demandée (et respecte STOP entre deux lignes) ;
   · `clear screen` est honoré en interposant sur le rejeu ;
   · la graine PRNG est déterministe (ctx.seed, défaut 42) —
     hel.js utilisait Math.random (non déterministe).
   Phase 2 (2026-11-29) — « x%/y% power » : axes joystick −1000…1000
   transportés vers le moteur via hel_engine_run_ex2 (sur-ensemble
   additif de hel_engine_run_ex) ; repli automatique sur ex si le
   module WASM est antérieur. Le pont ne dessine RIEN : il transmet
   seulement les axes et les nominales (ctx.joystick, ctx.nominalPower,
   ctx.defaultNominalPower) quand l'appelant les fournit ; sinon
   axes = 0 → comportement identique à avant.
   ═══════════════════════════════════════════════════════════ */

/* Analyse statique : hel.js reste la source (non portée en C++ à ce stade).
   Import statique pour conserver analyze() synchrone côté GUI — c'est le seul
   point du pont qui dépend de hel.js hors repli. */
import { analyze } from '../lang/hel.js';
export { analyze };

let backend = null;          // 'wasm' | 'js' — null tant que non initialisé
let wasmModule = null;
let initError = null;
let initPromise = null;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function tryLoadWasm() {
  const mod = await import('./wasm/hel_engine.js');
  const factory = mod.default ?? mod;
  wasmModule = await factory();
  backend = 'wasm';
}

async function tryLoadJs() {
  await import('../lang/hel.js');   // présence uniquement — les imports sont dynamiques
  backend = 'js';
}

async function init() {
  if (!initPromise) {
    initPromise = (async () => {
      try { await tryLoadWasm(); }
      catch (error) {
        initError = error;
        console.warn('[helBridge] Moteur WASM indisponible — repli sur js/lang/hel.js (comportement identique, moteur historique). Détail :', error?.message ?? error);
        try { await tryLoadJs(); }
        catch (error2) {
          initError = error2;
          backend = null;
          console.error('[helBridge] Aucun moteur disponible :', error2?.message ?? error2);
        }
      }
    })();
  }
  return initPromise;
}

/** Statut du pont : { backend: 'wasm'|'js'|null, error: Error|null, version: string } — toujours honnête. */
export async function status() {
  await init();
  let version = '';
  try {
    version = backend === 'wasm'
      ? wasmModule.ccall('hel_engine_version', 'string', [], [])
      : 'hel.js (moteur JS historique)';
  } catch { version = ''; }
  return { backend, error: initError, version };
}

/* ── Sérialisation de la boîte de réception simulée (tests/atelier) ── */
function serializeInbox(fakeInbox) {
  if (!Array.isArray(fakeInbox) || fakeInbox.length === 0) return '';
  return fakeInbox
    .map((m) => [m?.type ?? 'message', m?.from ?? '', m?.text ?? ''].join('\x1f'))
    .join('\n');
}

/* ── Sérialisation des nominales (« x% power ») : "machine=watts;*=watts" ── */
function serializeNominal(nominalPower) {
  if (!nominalPower || typeof nominalPower !== 'object') return '';
  const items = [];
  for (const [k, v] of Object.entries(nominalPower)) {
    if (!k || !/^[A-Za-z_]\w*$|^\*$/.test(k)) continue;
    const n = Number(v);
    if (Number.isFinite(n) && n > 0) items.push(`${k}=${n}`);
  }
  return items.join(';');
}

/* ── Normalisation JSON (WASM) → forme d'événements hel.js (à plat) ── */
const NUMERIC_RE = /^-?\d+(\.\d+)?$/;
function flatEvent(e) {
  const evt = { type: e.type, line: e.line ?? 0, ticks: e.ticks ?? 0 };
  for (const [k, v] of Object.entries(e.data ?? {})) {
    evt[k] = NUMERIC_RE.test(v) ? Number(v) : v;
  }
  if (e.detail !== undefined) evt.detail = e.detail;
  return evt;
}

/* ── Exécution via le moteur WASM, avec rejeu rythmé + STOP ── */
async function simulateWasm(source, ctx) {
  const inbox = serializeInbox(ctx?.fakeInbox);
  const localIp = ctx?.computer?.ip ?? '';
  const seed = (ctx?.seed ?? 42) >>> 0;
  const joy = ctx?.joystick;
  const jx = Number.isFinite(joy?.x) ? joy.x : (Number.isFinite(ctx?.joystickX) ? ctx.joystickX : 0);
  const jy = Number.isFinite(joy?.y) ? joy.y : (Number.isFinite(ctx?.joystickY) ? ctx.joystickY : 0);
  const defNom = (Number.isFinite(ctx?.defaultNominalPower) && ctx.defaultNominalPower > 0) ? ctx.defaultNominalPower : 2000;
  const nominalSpec = serializeNominal(ctx?.nominalPower);
  let json;
  try {
    json = wasmModule.ccall('hel_engine_run_ex2', 'string',
      ['string', 'number', 'string', 'string', 'number', 'number', 'number', 'string'],
      [String(source ?? ''), seed, localIp, inbox, jx, jy, defNom, nominalSpec]);
  } catch {
    /* moteur WASM antérieur à la phase 2 (sans ex2) — on retombe sur ex (axes à 0) */
    json = wasmModule.ccall('hel_engine_run_ex', 'string',
      ['string', 'number', 'string', 'string'],
      [String(source ?? ''), seed, localIp, inbox]);
  }
  let parsed;
  try { parsed = JSON.parse(json); }
  catch {
    ctx?.emit?.('err', 'helBridge — réponse moteur Illisible (JSON invalide).');
    return { ok: false, outputs: 0, aborted: false };
  }

  const pace = ctx?.paceMs ?? 0;
  let aborted = false;
  for (const line of parsed.lines ?? []) {
    if (ctx?.signal?.aborted) { aborted = true; break; }
    if (line.text === '(écran effacé)') { try { ctx?.onClearScreen?.(); } catch { /* atelier isolé */ } }
    ctx?.emit?.(line.type, line.text);
    if (pace > 0 && !aborted) await sleep(pace);
  }
  for (const e of parsed.events ?? []) {
    try { ctx?.onEvent?.(flatEvent(e)); } catch { /* atelier isolé */ }
  }

  return { ok: !!parsed.ok, outputs: parsed.outputs ?? 0, aborted };
}

/* ── Exécution via hel.js (repli) — comportement d'origine, à l'identique ── */
async function simulateJs(source, ctx) {
  const mod = await import('../lang/hel.js');
  const parsed = mod.parseProgram(source);
  return mod.simulate(parsed, {
    computer: ctx?.computer ?? null,
    signal: ctx?.signal,
    paceMs: ctx?.paceMs ?? 0,
    cyclePauseMs: ctx?.cyclePauseMs ?? 0,
    emit: ctx?.emit,
    onClearScreen: ctx?.onClearScreen,
    onEvent: ctx?.onEvent,
    fakeInbox: ctx?.fakeInbox,
    joystick: ctx?.joystick,
    nominalPower: ctx?.nominalPower,
    defaultNominalPower: ctx?.defaultNominalPower,
  });
}

/* ── API publique (même surface que js/lang/hel.js côté GUI) ── */

/** Simulation — WASM si disponible, sinon hel.js. `source` = texte du programme. */
export async function simulate(source, ctx = {}) {
  await init();
  if (backend === 'wasm') return simulateWasm(source, ctx);
  if (backend === 'js') return simulateJs(source, ctx);
  return { ok: false, outputs: 0, aborted: false };
}
