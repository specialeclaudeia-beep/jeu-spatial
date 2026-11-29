/* ═══════════════════════════════════════════════════════════
   atelier.js — ATELIER 3D · exécution visuelle du code
   ───────────────────────────────────────────────────────────
   « Comme le lutin Scratch, mais grandeur nature » :
   le programme HEL-Lang (analyse + simulation, instantanées)
   est REJOUÉ dans une scène 3D temps réel. LUTIN-9 marche
   de station en station, actionne les machines, diffuse sur
   le bus ; l'interface montre variables, sondes, journal et
   le fil d'exécution surligné.

   Architecture : simulate() est joué une fois avec paceMs=0
   pour produire la liste d'événements, puis un « metteur en
   scène » asynchrone les rejoue à rythme humain. Le même
   moteur sert à TEST : aucune divergence de comportement.

   Aucune dépendance importée statiquement : three.js est
   chargé en import() dynamique à la première ouverture.
   ═══════════════════════════════════════════════════════════ */

import * as store from '../store.js';
import { analyze, simulate } from '../bridge/helBridge.js';
import { beginOperation, abortCurrentOperation } from '../sim/session.js';
import { EASING, createTweens } from './tween.js';
import { Lutin9 } from './lutin.js';
import { buildRoom } from './room.js';
import { createFx } from './fx.js';

/* ── Références DOM ── */
let overlay = null;
let stage = null;
let canvas = null;
let bubbleEl = null;
let captionEl = null;
let bannerEl = null;
let vignetteEl = null;
let stampEl = null;
let fallbackEl = null;
let ribbonEl = null;
let journalEl = null;
let varsEl = null;
let sondesEl = null;
let statusTextEl = null;
let statusDotEl = null;
let programNameEl = null;
let btnRerun = null;
let btnStop = null;
let btnClose = null;
let btnSpeed = null;

/* ── État du moteur 3D ── */
let THREE = null;
let renderer = null;
let scene = null;
let camera = null;
let lutin = null;
let room = null;
let fx = null;
let tweens = null;
let rafId = null;
let lastFrame = 0;
let orbit = { theta: 0.62, phi: 1.05, radius: 11.4, target: null };
let userDragging = false;
let lastPointer = { x: 0, y: 0 };
let initialized = false;
let initFailed = false;

/* ── État de la pièce jouée ── */
const state = {
  running: false,
  speed: 1,
  timers: [],
  varChips: new Map(),   /* nom → élément */
};

const SENSOR_META = {
  temp:     { unit: '°C',  max: 800,  label: 'TEMP' },
  pressure: { unit: 'bar', max: 2,    label: 'PRESSION' },
  fuel:     { unit: '%',   max: 100,  label: 'CARBURANT' },
  hull:     { unit: '%',   max: 100,  label: 'COQUE' },
  o2:       { unit: '%',   max: 100,  label: 'O₂' },
  motion:   { unit: '',    max: 1,    label: 'MOUVEMENT' },
  voltage:  { unit: 'V',   max: 30,   label: 'TENSION' },
};

/* ═══════════════════════════════════════════════════════════
   Ouverture / fermeture
   ═══════════════════════════════════════════════════════════ */

export async function openAtelier() {
  cacheDom();
  overlay.hidden = false;
  document.body.classList.add('atelier-open');
  if (!initialized && !initFailed) {
    try {
      await initThree();
      initialized = true;
    } catch (error) {
      initFailed = true;
      console.error('[atelier] WebGL indisponible :', error);
      fallbackEl.hidden = false;
      setJournal(['WebGL indisponible — l’Atelier 3D ne peut pas démarrer.', `Détail : ${error?.message ?? error}`]);
      return;
    }
  }
  if (initFailed) return;
  startLoop();
  resizeRenderer();
  /* Démonstration automatique : on lance le programme actif,
     ou grand-finale.program par défaut. Légère latence pour
     laisser la scène apparaître. */
  window.setTimeout(() => { runActiveProgram(); }, 420);
}

export function closeAtelier() {
  cacheDom();
  if (state.running) abortAtelier();
  overlay.hidden = true;
  document.body.classList.remove('atelier-open');
  stopLoop();
}

export function isAtelierOpen() {
  return overlay ? !overlay.hidden : false;
}

function cacheDom() {
  if (overlay) return;
  overlay = document.getElementById('atelier-overlay');
  stage = document.getElementById('atelier-stage');
  canvas = document.getElementById('atelier-canvas');
  bubbleEl = document.getElementById('atelier-bubble');
  captionEl = document.getElementById('atelier-caption');
  bannerEl = document.getElementById('atelier-banner');
  vignetteEl = document.getElementById('atelier-vignette');
  stampEl = document.getElementById('atelier-stamp');
  fallbackEl = document.getElementById('atelier-fallback');
  ribbonEl = document.getElementById('atelier-ribbon');
  journalEl = document.getElementById('atelier-journal');
  varsEl = document.getElementById('atelier-vars');
  sondesEl = document.getElementById('atelier-sondes');
  statusTextEl = document.getElementById('atelier-status-text');
  statusDotEl = document.getElementById('atelier-status-dot');
  programNameEl = document.getElementById('atelier-program-name');
  btnRerun = document.getElementById('atelier-rerun');
  btnStop = document.getElementById('atelier-stop');
  btnClose = document.getElementById('atelier-close');
  btnSpeed = document.getElementById('atelier-speed');

  btnRerun?.addEventListener('click', () => runActiveProgram());
  btnStop?.addEventListener('click', () => abortAtelier());
  btnClose?.addEventListener('click', () => closeAtelier());
  btnSpeed?.addEventListener('click', () => {
    state.speed = state.speed >= 4 ? 1 : state.speed * 2;
    btnSpeed.textContent = `Vitesse ×${state.speed}`;
  });

  /* Drag = orbite · molette = zoom · Échap = fermer */
  canvas.addEventListener('pointerdown', (event) => { userDragging = true; lastPointer = { x: event.clientX, y: event.clientY }; canvas.setPointerCapture(event.pointerId); });
  canvas.addEventListener('pointermove', (event) => {
    if (!userDragging) return;
    const dx = event.clientX - lastPointer.x;
    const dy = event.clientY - lastPointer.y;
    orbit.theta -= dx * 0.0052;
    orbit.phi = Math.min(1.32, Math.max(0.35, orbit.phi - dy * 0.0038));
    lastPointer = { x: event.clientX, y: event.clientY };
  });
  const stopDrag = () => { userDragging = false; };
  canvas.addEventListener('pointerup', stopDrag);
  canvas.addEventListener('pointercancel', stopDrag);
  canvas.addEventListener('wheel', (event) => {
    event.preventDefault();
    orbit.radius = Math.min(17, Math.max(5.5, orbit.radius + Math.sign(event.deltaY) * 1.1));
  }, { passive: false });
  window.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && isAtelierOpen()) closeAtelier();
  });
  window.addEventListener('resize', () => { if (isAtelierOpen()) resizeRenderer(); });
}

/* ═══════════════════════════════════════════════════════════
   Initialisation three.js (première ouverture uniquement)
   ═══════════════════════════════════════════════════════════ */

async function initThree() {
  THREE = await import('../vendor/three.module.min.js');

  renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.18;
  renderer.outputColorSpace = THREE.SRGBColorSpace;

  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(55, 1, 0.1, 120);
  orbit.target = new THREE.Vector3(0, 1.05, 0);

  room = buildRoom(THREE, scene);
  lutin = new Lutin9(THREE);
  lutin.position.set(room.lutinSpawn.x, 0, room.lutinSpawn.z);
  scene.add(lutin.group);
  fx = createFx(THREE, scene);
  tweens = createTweens();

  buildSondesPanel();
}

function resizeRenderer() {
  if (!renderer || !stage) return;
  const rect = stage.getBoundingClientRect();
  const width = Math.max(320, Math.floor(rect.width));
  const height = Math.max(240, Math.floor(rect.height));
  renderer.setSize(width, height, false);
  camera.aspect = width / height;
  camera.updateProjectionMatrix();
}

function startLoop() {
  stopLoop();
  lastFrame = performance.now();
  const tick = (now) => {
    rafId = requestAnimationFrame(tick);
    const dt = Math.min(0.05, (now - lastFrame) / 1000);
    lastFrame = now;

    tweens?.update(now);
    lutin?.update(dt);
    room?.update(dt, now / 1000);
    fx?.update(dt);

    if (!userDragging) orbit.theta += dt * 0.05;    /* dérive cinéma lente */

    const { theta, phi, radius, target } = orbit;
    camera.position.set(
      target.x + radius * Math.sin(phi) * Math.sin(theta),
      target.y + radius * Math.cos(phi),
      target.z + radius * Math.sin(phi) * Math.cos(theta),
    );
    camera.lookAt(target);

    positionBubble();
    renderer.render(scene, camera);
  };
  rafId = requestAnimationFrame(tick);
}

function stopLoop() {
  if (rafId != null) cancelAnimationFrame(rafId);
  rafId = null;
}

/* ═══════════════════════════════════════════════════════════
   Lancement d'un programme dans l'atelier
   ═══════════════════════════════════════════════════════════ */

async function runActiveProgram() {
  if (state.running || !initialized) return;

  /* Contexte : fichier actif, sinon grand-finale.program par défaut */
  let context = store.getActiveFileContext();
  if (!context) {
    const found = store.findFileByName('grand-finale.program');
    if (found) { store.openFile(found.node.id); context = store.getActiveFileContext(); }
  }
  if (!context) {
    stamp('AUCUN PROGRAMME', 'Ouvrez un .program — par exemple PROPULSION-1 → Showcase → grand-finale.program.', 'warn');
    return;
  }

  const name = context.node.name;
  const owner = context.owner ?? store.getActiveComputer();
  const source = store.getBuffer(context.id) ?? '';
  programNameEl.textContent = `${name} · ${owner?.name ?? 'local'}`;

  setRunningUi(true);
  clearHud();
  buildRibbon(source);
  room.resetMachines();
  clearTimers();
  hideVignette();
  hideStamp();

  /* Analyse + simulation instantanées — la mise en scène rejoue ensuite */
  const session = beginOperation('atelier');
  store.setRunning(true);
  const analysis = analyze(source, { computer: owner });
  if (analysis.errors.length > 0) {
    const first = analysis.errors[0];
    journal([`Analyse : ${analysis.errors.length} erreur(s).`, `Ligne ${first.line} — ${first.msg}`]);
    stamp('PROGRAMME INVALIDE', `${analysis.errors.length} erreur(s) — corrigez dans l’éditeur puis relancez.`, 'error');
    setStatus('Échec — programme invalide', 'error');
    setRunningUi(false);
    store.setRunning(false);
    session.end();
    return;
  }

  const events = [];
  try {
    /* paceMs: 0 — l'exécution moteur prend ~1 ms ; la mise en scène rejoue ensuite */
    await simulate(
      source,
      { computer: owner, signal: session.signal, paceMs: 0, cyclePauseMs: 0, emit: () => {}, onEvent: (evt) => events.push(evt) },
    );
  } catch (error) {
    journal([`Erreur interne du simulateur : ${error?.message ?? error}`], 'error');
  }

  journal([`▸ ${name} — ${events.length} événements, ${analysis.ordered.length} instructions.`, 'Mise en scène LUTIN-9…']);
  store.printLine('info', `Atelier 3D — exécution visuelle de ${name} (simulation — rien n’est installé).`);

  await cinematicIntro();

  let aborted = false;
  for (const evt of events) {
    if (session.signal.aborted) { aborted = true; break; }
    await playEvent(evt);
    if (session.signal.aborted) { aborted = true; break; }
  }

  if (aborted) {
    tweens.cancelAll();
    lutin.setPose('idle');
    clearTimers();
    hideBubble();
    stamp('ARRÊTÉ', 'Exécution interrompue par l’utilisateur (STOP).', 'warn');
    setStatus('Arrêté par l’utilisateur', 'warn');
    store.printLine('warn', 'Atelier 3D — exécution arrêtée par l’utilisateur (STOP).');
  } else {
    const failed = events.some((e) => e.type === 'error');
    if (failed) {
      const err = events.find((e) => e.type === 'error');
      stamp('ÉCHEC', `Erreur ligne ${err.line ?? '—'} — ${err.message ?? ''}`, 'error');
      setStatus(`Échec — ligne ${err.line ?? '—'}`, 'error');
      lutin.setPose('panic');
      store.printLine('err', `Atelier 3D — échec (ligne ${err.line ?? '?'}).`);
    } else {
      stamp('SÉQUENCE TERMINÉE', 'Tous les systèmes exécutés — voir le résumé ci-contre.', 'success');
      setStatus('Séquence terminée', 'ok');
      lutin.setPose('wave');
      journal(['✔ Séquence terminée sans erreur.']);
      store.printLine('ok', `Atelier 3D — ${name} terminé (3 cycles simulés).`);
    }
  }

  setRunningUi(false);
  store.setRunning(false);
  session.end();
}

function abortAtelier() {
  abortCurrentOperation();   /* session.js : bascule le signal — la boucle s'arrête */
}

/* ═══════════════════════════════════════════════════════════
   Metteur en scène : un événement HEL-Lang → une action 3D
   ═══════════════════════════════════════════════════════════ */

const pause = (seconds) => new Promise((resolve) => {
  const timer = window.setTimeout(resolve, (seconds * 1000) / state.speed);
  state.timers.push(timer);
});
const microPause = () => pause(0.05);

async function playEvent(evt) {
  switch (evt.type) {
    case 'program-start': return;
    case 'cycle':
      showBanner(`CYCLE ${evt.cycle} / 3`);
      journal([`──── cycle ${evt.cycle}/3 ────`]);
      return pause(0.5);
    case 'line':
      setRibbonLine(evt.line);
      return microPause();
    case 'set':
      setVar(evt.name, evt.value);
      journal([`set ${evt.name} = ${fmtValue(evt.value)}`]);
      return microPause();
    case 'ask': return doAsk(evt);
    case 'show':
      journal([`[sortie] ${evt.text}`]);
      showFloater(evt.text);
      return pause(0.5);
    case 'send': return doSend(evt);
    case 'machine': return doMachine(evt);
    case 'wait':
      lutin.setPose('crouch');
      setStatus('En attente…', 'dim');
      journal([`wait ${evt.ticks ?? '?'} ticks (temps accéléré)`]);
      await pause(1.15);
      lutin.setPose('idle');
      return;
    case 'error':
      journal([`✕ Ligne ${evt.line} — ${evt.message}`], 'error');
      return;
    case 'done':
      return;
    default: return;
  }
}

async function doAsk(evt) {
  const station = room.stations[evt.name];
  const meta = SENSOR_META[evt.name];
  journal([`ask ${evt.name} → ${station?.label ?? 'sonde'}`]);
  setStatus(`Lit ${station?.label ?? evt.name}…`, 'busy');
  if (station) {
    lutin.setPose('walk');
    await walkTo(station.x, station.z, station.face);
    lutin.setPose('read');
    if (evt.name === 'motion') room.radarPulse();
    if (evt.name === 'pressure') room.setPressureValue(evt.value);
    if (evt.name === 'temp') room.setTempValue(evt.value);
    await pause(0.85);
    lutin.setPose('idle');
  }
  setVar(evt.name, evt.value);
  setSonde(evt.name, evt.value);
  showFloater(`${evt.name} = ${fmtSensor(evt.name, evt.value)}`, meta?.unit === '' ? '#9fd3ff' : '#ffd9a0');
}

async function doSend(evt) {
  setStatus('Diffuse sur le bus vaisseau…', 'busy');
  journal([`« ${evt.message} » → bus`]);
  lutin.setPose('point');
  speak(evt.message, 2.3);
  showCaption(`BUS VAISSEAU — « ${evt.message} »`);
  /* Anneaux d'onde depuis la pointe du mât antenne */
  if (THREE) {
    const tip = new THREE.Vector3(3.55, 2.82, 2.15);
    fx.broadcastRing(tip, 0x38d66b);
  }
  await pause(1.45);
  lutin.setPose('idle');
}

async function doMachine(evt) {
  const station = room.stations[evt.machine];
  const starting = evt.action === 'start';
  journal([`${starting ? 'start' : 'stop'} ${evt.machine}`]);
  setStatus(`${starting ? 'Démarre' : 'Arrête'} ${evt.machine}…`, 'busy');
  if (station) {
    lutin.setPose('walk');
    await walkTo(station.x, station.z, station.face);
  }
  lutin.setPose('point');
  room.setMachineTarget(evt.machine, starting);
  if (evt.machine === 'alarm') setVignette(starting);
  if (evt.machine === 'engine' && starting) fx.floorFlash(-4.4, -3.1, 0x38d66b);
  if (evt.machine === 'shields' && starting) fx.floorFlash(0, 0.4, 0x38d66b);
  await pause(0.8);
  lutin.setPose('idle');
}

async function walkTo(x, z, faceYaw) {
  const from = lutin.position;
  const dx = x - from.x;
  const dz = z - from.z;
  const dist = Math.hypot(dx, dz);
  if (dist < 0.08) { lutin.faceTowards(x, z, 0.4); return; }
  const durationMs = (dist / (4.4 * state.speed)) * 1000;
  lutin.setPose('walk');
  await tweens.to(lutin.position, { x, z }, durationMs, {
    easing: EASING.quadInOut,
    onUpdate: () => lutin.faceTowards(x, z, 1 / 60),
  });
  lutin.faceTowards(x + Math.sin(faceYaw) * 0.01, z + Math.cos(faceYaw) * 0.01, 0.5);
  lutin.setPose('idle');
}

async function cinematicIntro() {
  setStatus('Initialisation du pont…', 'busy');
  journal(['LUTIN-9 entre en scène…']);
  const start = { theta: orbit.theta, radius: orbit.radius, phi: orbit.phi };
  const targetOrbit = { theta: 0.38, radius: 9.6, phi: 1.02 };
  await tweens.to(orbit, { theta: targetOrbit.theta, radius: targetOrbit.radius, phi: targetOrbit.phi }, 1250 / state.speed, { easing: EASING.cubicInOut });
  void start;
}

/* ═══════════════════════════════════════════════════════════
   HUD — bulles, captions, bannières, tampons, ruban
   ═══════════════════════════════════════════════════════════ */

function clearTimers() {
  for (const timer of state.timers) window.clearTimeout(timer);
  state.timers = [];
}
const after = (seconds, fn) => {
  const timer = window.setTimeout(fn, (seconds * 1000) / state.speed);
  state.timers.push(timer);
  return timer;
};

function speak(text, durationSec) {
  bubbleEl.textContent = text;
  bubbleEl.hidden = false;
  after(durationSec, () => { bubbleEl.hidden = true; });
}

function hideBubble() { bubbleEl.hidden = true; }

function showCaption(text) {
  captionEl.textContent = text;
  captionEl.classList.add('is-visible');
  after(2.3, () => captionEl.classList.remove('is-visible'));
}

function showBanner(text) {
  bannerEl.textContent = text;
  bannerEl.hidden = false;
  bannerEl.classList.remove('is-pulsing');
  void bannerEl.offsetWidth;              /* redéclenche l'animation */
  bannerEl.classList.add('is-pulsing');
  after(1.15, () => { bannerEl.hidden = true; });
}

function setVignette(on) { vignetteEl.classList.toggle('is-on', on); }
function hideVignette() { vignetteEl.classList.remove('is-on'); }

function showFloater(text, color = '#ffd9a0') {
  const el = document.createElement('div');
  el.className = 'atelier-floater';
  el.textContent = text;
  el.style.color = color;
  stage.appendChild(el);
  const from = lutin.position.clone();
  from.x += (Math.random() - 0.5) * 0.55;
  from.z += (Math.random() - 0.5) * 0.35;
  from.y += 1.15;
  floaters.push({ el, pos: from, life: 1.7, age: 0 });
}

/* Flottants (valeur de sonde au-dessus de LUTIN), projetés à chaque frame */
const floaters = [];

function positionBubbleAndFloaters() {
  /* Bulle au-dessus de LUTIN */
  if (!bubbleEl.hidden) positionEl(bubbleEl, 1.32);
  for (const floater of [...floaters]) {
    floater.age += 1 / 60;
    floater.pos.y += 0.0085;
    const k = floater.age / floater.life;
    if (k >= 1) { floater.el.remove(); floaters.splice(floaters.indexOf(floater), 1); continue; }
    positionEl(floater.el, null, floater.pos);
    floater.el.style.opacity = String(Math.max(0, 1 - k * k));
  }
}

/** Projette un point monde en coordonnées pixels de l'étage. */
function positionEl(el, heightOffset = null, worldPos = null) {
  if (!THREE || !camera || !stage) return;
  const source = worldPos ?? lutin.position.clone().setY(lutin.position.y + (heightOffset ?? 1.3));
  const v = new THREE.Vector3(source.x, source.y, source.z).project(camera);
  const rect = stage.getBoundingClientRect();
  const x = (v.x * 0.5 + 0.5) * rect.width;
  const y = (-v.y * 0.5 + 0.5) * rect.height;
  el.style.left = `${x}px`;
  el.style.top = `${y}px`;
}

function positionBubble() { positionBubbleAndFloaters(); }

/* ── Ruban "fil d'exécution" (Scratch-like) ── */
function buildRibbon(source) {
  clear(ribbonEl);
  const lines = source.split('\n');
  lines.forEach((raw, index) => {
    const text = raw.trim();
    if (!text) return;
    const chip = document.createElement('div');
    chip.className = 'atelier-chip';
    chip.dataset.line = String(index + 1);
    chip.innerHTML = `<span class="atelier-chip-ln">${index + 1}</span><span class="atelier-chip-text">${escapeHtml(text.length > 46 ? `${text.slice(0, 46)}…` : text)}</span>`;
    ribbonEl.appendChild(chip);
  });
}

function setRibbonLine(line) {
  if (!ribbonEl) return;
  for (const chip of ribbonEl.children) {
    const chipLine = Number(chip.dataset.line);
    chip.classList.toggle('is-active', chipLine === line);
    chip.classList.toggle('is-done', chipLine < line);
  }
  const active = ribbonEl.querySelector('.is-active');
  if (active) {
    const target = active.offsetLeft - ribbonEl.clientWidth / 2 + 140;
    ribbonEl.scrollTo({ left: Math.max(0, target), behavior: 'smooth' });
  }
}

/* ── Variables ── */
function setVar(name, value) {
  if (!varsEl) return;
  let chip = state.varChips.get(name);
  if (!chip) {
    chip = document.createElement('span');
    chip.className = 'atelier-var';
    chip.innerHTML = `<b></b><span></span>`;
    varsEl.appendChild(chip);
    state.varChips.set(name, chip);
  }
  chip.firstElementChild.textContent = name;
  chip.lastElementChild.textContent = fmtValue(value);
  chip.classList.remove('is-flash');
  void chip.offsetWidth;
  chip.classList.add('is-flash');
}

/* ── Sondes ── */
function buildSondesPanel() {
  if (!sondesEl || sondesEl.childElementCount) return;
  for (const [name, meta] of Object.entries(SENSOR_META)) {
    const row = document.createElement('div');
    row.className = 'atelier-sonde';
    row.dataset.sensor = name;
    row.innerHTML = `<span class="atelier-sonde-name">${meta.label}</span>
      <span class="atelier-sonde-bar"><i></i></span>
      <span class="atelier-sonde-value">—</span>`;
    sondesEl.appendChild(row);
  }
}

function setSonde(name, value) {
  if (!sondesEl) return;
  const row = sondesEl.querySelector(`[data-sensor="${name}"]`);
  if (!row) return;
  const meta = SENSOR_META[name];
  const pct = Math.max(0, Math.min(1, value / meta.max));
  row.querySelector('.atelier-sonde-bar i').style.width = `${pct * 100}%`;
  row.querySelector('.atelier-sonde-value').textContent = fmtSensor(name, value);
  const danger = name === 'temp' && value > 640;
  row.classList.toggle('is-hot', danger);
  row.classList.remove('is-flash');
  void row.offsetWidth;
  row.classList.add('is-flash');
}

/* ── Journal ── */
function journal(lines, kind = 'info') {
  if (!journalEl) return;
  for (const line of lines) {
    const row = document.createElement('div');
    row.className = `atelier-journal-line atelier-journal-${kind}`;
    row.textContent = line;
    journalEl.appendChild(row);
  }
  while (journalEl.childElementCount > 7) journalEl.firstElementChild.remove();
}

function setJournal(lines) { clear(journalEl); journal(lines); }

/* ── Statut LUTIN-9 ── */
function setStatus(text, kind = 'ok') {
  if (!statusTextEl) return;
  statusTextEl.textContent = text;
  statusDotEl.dataset.kind = kind;
}

/* ── Tampon final (SÉQUENCE TERMINÉE / ÉCHEC / ARRÊTÉ) ── */
function stamp(title, subtitle, kind = 'success') {
  stampEl.innerHTML = `<div class="atelier-stamp-title">${escapeHtml(title)}</div><div class="atelier-stamp-sub">${escapeHtml(subtitle)}</div>`;
  stampEl.dataset.kind = kind;
  stampEl.hidden = false;
  stampEl.classList.remove('is-in');
  void stampEl.offsetWidth;
  stampEl.classList.add('is-in');
}
function hideStamp() { stampEl.hidden = true; }

function clearHud() {
  state.varChips.clear();
  if (varsEl) clear(varsEl);
  if (journalEl) clear(journalEl);
  for (const row of sondesEl?.querySelectorAll('.atelier-sonde') ?? []) {
    row.classList.remove('is-hot');
    row.querySelector('.atelier-sonde-value').textContent = '—';
    row.querySelector('.atelier-sonde-bar i').style.width = '0%';
  }
  setStatus('Stand-by', 'dim');
}

function setRunningUi(running) {
  state.running = running;
  btnRerun.disabled = running;
  btnStop.disabled = !running;
}

/* ═══════════════════════════════════════════════════════════
   Utilitaires
   ═══════════════════════════════════════════════════════════ */

const escapeHtml = (text) => String(text).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const clear = (node) => { while (node.firstChild) node.removeChild(node.firstChild); };
const fmtValue = (v) => (typeof v === 'number' ? (Number.isInteger(v) ? String(v) : v.toFixed(2).replace(/\.?0+$/, '')) : String(v));
const fmtSensor = (name, v) => {
  switch (name) {
    case 'temp': return `${v.toFixed(0)} °C`;
    case 'pressure': return `${v.toFixed(2)} bar`;
    case 'fuel': case 'hull': case 'o2': return `${v.toFixed(1)} %`;
    case 'motion': return v >= 0.5 ? '1' : '0';
    case 'voltage': return `${v.toFixed(1)} V`;
    default: return fmtValue(v);
  }
};
