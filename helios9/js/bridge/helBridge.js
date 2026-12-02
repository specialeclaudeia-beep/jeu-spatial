/* ═══════════════════════════════════════════════════════════
   helBridge.js — pont GUI ↔ moteur HEL-Lang
   ───────────────────────────────────────────────────────────
   La GUI ne parle JAMAIS directement au moteur : elle passe par
   ce pont, ce qui permet de changer d'implémentation sans y
   toucher. Deux backends interchangeables :

   · « wasm » — moteur C++ (engine-cpp/, compilé via Emscripten).
     LE MOTEUR C++ FAIT FOI (règle de Gwenaël, 29/11/2026).
     Le module commis date du 28/11 (0.9.0) et n'est plus
     reconstruit : s'il est plus ancien que les sources C++, le
     pont l'écrit dans le terminal (STALE_WASM_NOTICE).
   · « js »   — hel.js historique (js/lang/hel.js), repli si le
     module WASM ne peut pas être chargé. Ce repli n'est JAMAIS
     silencieux : le pont l'écrit dans le terminal à chaque
     exécution (JS_FALLBACK_NOTICE) et status() le dit.
   STOP (ctx.signal) arrête tout : plus aucune ligne ni aucun
   événement n'est envoyé après l'arrêt (corrigé le 29/11).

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
import { analyze, isDeviceName } from '../lang/hel.js';
export { analyze };

/** Ligne affichée dans le terminal quand le moteur C++ (WASM) n'a pas pu être chargé. */
export const JS_FALLBACK_NOTICE = 'Moteur C++ (WASM) indisponible — exécution par hel.js, l\u2019ancien moteur JS, qui n\u2019est PAS la référence (le C++ fait foi).';

/** Version du moteur C++ des sources (engine-cpp/src/version.hpp, HEL_ENGINE_VERSION). Un test vérifie
    qu'elle est identique. Le module WASM commis date du 28/11 (0.9.0) et n'est plus reconstruit
    (décision du 29/11 : l'éditeur sera un écran Godot, plus de travail WASM). S'il est plus ancien
    que les sources, le pont le dit dans le terminal : il ne connaît pas les noms composés. */
export const ENGINE_SOURCE_VERSION = 'hel-engine 0.16.0-cpp';
export const STALE_WASM_NOTICE = (wasmVersion) =>
  `Module WASM plus ancien que le moteur C++ (${wasmVersion} au lieu de ${ENGINE_SOURCE_VERSION}) : il ne connaît ni les noms composés (« engine 2 »), ni la vérification des programmes de l'étape B, ni le moteur pas à pas de l'étape C (boucles sans fin, vraies attentes). Le moteur C++ du dossier engine-cpp fait foi.`;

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

function wasmVersion() {
  try { return wasmModule.ccall('hel_engine_version', 'string', [], []); } catch { return ''; }
}

/** Statut du pont : { backend: 'wasm'|'js'|null, error: Error|null, version: string,
    staleWasm: bool (module WASM plus ancien que les sources C++) } — toujours honnête. */
export async function status() {
  await init();
  const version = backend === 'wasm' ? wasmVersion() : (backend === 'js' ? 'hel.js (moteur JS historique)' : '');
  return { backend, error: initError, version, staleWasm: backend === 'wasm' && version !== ENGINE_SOURCE_VERSION };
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
    /* noms composés admis (« engine 2 ») ; « ; » et « = » ne peuvent pas apparaître dans un nom valide */
    if (!k || !(k === '*' || isDeviceName(k))) continue;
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
  const loaded = wasmVersion();
  if (loaded !== ENGINE_SOURCE_VERSION && !ctx?.signal?.aborted) { try { ctx?.emit?.('warn', STALE_WASM_NOTICE(loaded || '?')); } catch { /* terminal absent */ } }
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

  /* Rejeu rythmé. STOP (ctx.signal) arrête TOUT : plus aucune ligne ni aucun événement
     n'est envoyé après l'arrêt (avant le 29/11, les événements partaient quand même). */
  const pace = ctx?.paceMs ?? 0;
  const isAborted = () => Boolean(ctx?.signal?.aborted);
  let aborted = isAborted();
  for (const line of parsed.lines ?? []) {
    if (isAborted()) { aborted = true; break; }
    if (line.text === '(écran effacé)') { try { ctx?.onClearScreen?.(); } catch { /* atelier isolé */ } }
    ctx?.emit?.(line.type, line.text);
    if (pace > 0) await sleep(pace);
  }
  if (isAborted()) aborted = true;
  if (!aborted) {
    for (const e of parsed.events ?? []) {
      if (isAborted()) { aborted = true; break; }
      try { ctx?.onEvent?.(flatEvent(e)); } catch { /* atelier isolé */ }
    }
  }

  return { ok: !!parsed.ok, outputs: parsed.outputs ?? 0, aborted };
}

/* ── Exécution via hel.js (repli) — comportement d'origine, à l'identique ── */
async function simulateJs(source, ctx) {
  const mod = await import('../lang/hel.js');
  const parsed = mod.parseProgram(source);
  /* Repli VISIBLE : le moteur C++ est la référence ; si on tourne sur hel.js, on le dit dans le
     terminal à chaque exécution (avant le 29/11, seul un console.warn le signalait). */
  if (!ctx?.signal?.aborted) { try { ctx?.emit?.('warn', JS_FALLBACK_NOTICE); } catch { /* terminal absent */ } }
  /* STOP : plus aucune ligne ni aucun événement après l'arrêt */
  const signal = ctx?.signal;
  const live = (fn) => (typeof fn === 'function' ? (...args) => { if (!signal?.aborted) fn(...args); } : fn);
  return mod.simulate(parsed, {
    computer: ctx?.computer ?? null,
    signal,
    paceMs: ctx?.paceMs ?? 0,
    cyclePauseMs: ctx?.cyclePauseMs ?? 0,
    emit: live(ctx?.emit),
    onClearScreen: live(ctx?.onClearScreen),
    onEvent: live(ctx?.onEvent),
    fakeInbox: ctx?.fakeInbox,
    joystick: ctx?.joystick,
    nominalPower: ctx?.nominalPower,
    defaultNominalPower: ctx?.defaultNominalPower,
  });
}

/** Pour les tests uniquement : force le moteur du pont ('wasm' ou 'js') après l'initialisation. */
export async function _forceBackendForTests(name) {
  await init();
  if (name === 'js') { await tryLoadJs(); return; }
  if (name === 'wasm' && wasmModule) backend = 'wasm';
}

/* ── API publique (même surface que js/lang/hel.js côté GUI) ── */

/** Simulation — WASM si disponible, sinon hel.js. `source` = texte du programme. */
export async function simulate(source, ctx = {}) {
  await init();
  if (backend === 'wasm') return simulateWasm(source, ctx);
  if (backend === 'js') return simulateJs(source, ctx);
  return { ok: false, outputs: 0, aborted: false };
}
