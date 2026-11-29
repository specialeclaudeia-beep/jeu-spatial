/* ═══════════════════════════════════════════════════════════
   Données d'exemple — RV Cassiopeia
   ───────────────────────────────────────────────────────────
   Ordinateurs fictifs, composants, systèmes de fichiers locaux
   et partagés. Les contenus .program sont écrits dans HEL-Lang
   (jamais Python/JS — cf. cahier des charges).
   ═══════════════════════════════════════════════════════════ */

let n = 0;
const id = (prefix) => `${prefix}-${(n += 1).toString().padStart(3, '0')}`;
const folder = (name, children = []) => ({ id: id('d'), type: 'folder', name, children });
const file = (name, content, installedVersion = 0, installedOn = null) => ({
  id: id('f'),
  type: 'file',
  name,
  content,
  installedVersion,          // 0 = jamais installé
  installedOn,               // partagés : ids des machines sur lesquelles la version installée tourne
});

/* ───────── Contenu des programmes d'exemple ─────────
   Écrits dans le HEL-Lang validé (page Notion « commandes et
   règles validées » + ajouts du 2026-11-28). Aucune extension. */

const MAIN_PROGRAM = `# PROPULSION-1 · Boucle thermique moteur MK-IV
# Surchauffe -> arrêt d'urgence + alerte bus

seuil = 650
always repeat frequency(120)
    ask temp
    if temp > seuil
        then stop engine
        send "OVERHEAT"
    else
        send "RAS"
`;

const COOLING_PROGRAM = `# PROPULSION-1 · Régulation du refroidissement
# Enclenche le RC-1 quand le moteur dépasse 590 °C

coolant = 0
always repeat frequency(60)
    ask temp
    if temp > 590
        then start cooler
        show "refroidissement actif"
    else
        then stop cooler
        show "refroidissement coupé"
`;

const FUEL_PROGRAM = `# PROPULSION-1 · Correction de mélange carburant
# Arrêt réacteur si la pression cuve chute

mix = 21
always repeat frequency(30)
    ask pressure
    if pressure < 0.95
        then stop reactor
        send "MIXTURE LEAN — pression en chute"
    else
        show mix
`;

const ALARM_PROGRAM = `# SÉCURITÉ-1 · Détection périmètre arrière
# Toute détection déclenche alarme + diffusion

always repeat frequency(240)
    ask motion
    if motion = 1
        then start alarm
        send "INTRUSION SECTEUR-C"
    else
        then stop alarm
`;

const AIRLOCK_PROGRAM = `# SÉCURITÉ-1 · Verrouillage du sas
# Sas fermé si pression extérieure anormale

cycles = 0
always repeat frequency(120)
    ask pressure
    if pressure < 0.80
        then stop airlock
        send "SAS VERROUILLÉ — dépression"
    else
        show "sas nominale"
`;

const AUTOPILOT_PROGRAM = `# NAVIGATION-1 · Station-keeping (PARTAGÉ)
# Maintien de position basse atmosphère
# Déployé sur PROPULSION-1 et NAVIGATION-1

drift = 0
always repeat frequency(60)
    ask hull
    if hull < 90
        then stop engine
        send "STRUCTURE CRITIQUE — abandon maintien"
    else
        send "STATION-KEEP OK"
`;

const ORBIT_PROGRAM = `# NAVIGATION-1 · Correction d'orbite
# Correction douce, cadence jeu (ticks)

always repeat frequency(10)
    ask voltage
    if voltage < 24
        send "BUS FAIBLE — correction reportée"
    else
        show "correction appliquée"
`;

const OXYGEN_PROGRAM = `# HABITAT-1 · Supervision O₂ (poste HORS LIGNE)
# Ce programme est archivé ici pour référence.

always repeat frequency(60)
    ask o2
    if o2 < 19.5
        then start alarm
        send "O2 BAS — HABITAT"
    else
        show "O2 nominale"
`;

const DOCKING_PROGRAM = `# PARTAGÉ · Poignée d'arrimage (protocole v6)
# Échange de telemetrie avec la station / autre vaisseau

attempt = 0
always repeat frequency(30)
    ask pressure
    if pressure > 1.15
        then stop airlock
        send "HARD DOCK ABORT — surpression"
    else
        send "PING DOCK"
`;

const THERMAL_COMMON_PROGRAM = `# PARTAGÉ · Bibliothèque thermique commune
# Logique partagée moteur + habitat + navigation

warn_level = 600
crit_level = 650
always repeat frequency(60)
    ask temp
    check temp/last_temp
    if dif
        log "delta thermique détecté"
    if temp > crit_level
        send "THERMAL CRITICAL"
    else if temp > warn_level
        send "THERMAL WARNING"
    else
        send "THERMAL OK"
`;

const PANIC_PROGRAM = `# PARTAGÉ · Gestionnaire de panique (noyaux)
# Déployé sur tous les postes — ne pas modifier sans laisser-passer

safe = 1
always repeat frequency(240)
    ask hull
    if hull < 60
        then stop engine
        stop reactor
        start alarm
        send "PANIC — ARRÊT GÉNÉRAL"
    else
        send "PANIC IDLE"
`;

const TEST_PROGRAM = `# Bac à sable — test.program
# L'exemple ci-dessous illustre une commande personnalisée :
# « create command » + appel avec paramètres obligatoires.

seuil = 640
create command diagnostic (sonde)
    show sonde
    log "diagnostic demandé"

always repeat frequency(120)
    ask temp
    diagnostic (temp)
    if temp > seuil
        then stop engine
        send "OVERHEAT"
    else
        send "RAS"
`;

/* « Grand Finale » — la démonstration de l'Atelier 3D.
   HEL-Lang validé : sondes, check/dif, else if, log.
   La dérive naturelle des sondes fait monter la tension —
   3 actes garantis :
   1) AUTO-TEST nominal  2) garde thermique active  3) crise + arrêt moteur. */
const GRAND_FINALE_PROGRAM = `# GRAND FINALE — SÉQUENCE DE DÉCOLLAGE D'URGENCE
# RV Cassiopeia · Pont moteurs · HELIOS-9 / LUTIN-9
# Acte I  : auto-test + mise en pression
# Acte II : garde thermique active (le réacteur chauffe)
# Acte III: crise thermique → arrêt moteur + boucliers + alarme

seuil_attention = 640
seuil_critique = 644
integrite_min = 90
fuel_min = 20
o2_min = 18
tension_min = 22

show "GRAND FINALE — séquence engagée"
start reactor
start lights
start airlock
start generator
send "AUTO-TEST EN COURS"
ask hull
if hull < integrite_min
    then show "COQUE ENCRASSÉE — MODE PRUDENCE"
    start shields
else
    show "COQUE NOMINALE"
ask fuel
if fuel < fuel_min
    then send "CARBURANT BAS — RECETTE ÉCLAIR"
    show fuel

always repeat frequency(120)
    ask temp
    ask pressure
    ask fuel
    ask o2
    ask voltage
    show temp
    check temp/last_temp
    if dif
        log "delta thermique détecté"
    if temp > seuil_critique
        then stop engine
        start alarm
        start shields
        start cooler
        send "OVERHEAT CRITIQUE — MOTEUR COUPÉ"
    else if temp > seuil_attention
        then start cooler
        send "SURCHAUFFE — REFROIDISSEMENT ACTIF"
    else
        send "SYSTÈMES NOMINAUX"
    if voltage < tension_min
        then start generator
        send "BUS FAIBLE — GÉNÉRATEUR EN APPUI"
    if o2 < o2_min
        then start alarm
        send "O2 BAS — CONFINEMENT SAS"
    if pressure > 1.4
        then show "PRESSION HAUTE — PURGE LENTE"
    show fuel
`;

/* ───────── Ordinateurs fictifs du RV Cassiopeia ───────── */

export function seedComputers() {
  return [
    {
      id: 'c-engine',
      name: 'PROPULSION-1',
      role: 'Calculateur moteur principal · soute',
      ip: '166.016.001',
      port: 2222,
      model: 'HELIOS ECU-40',
      status: 'online',                       // online | degraded | offline
      statusNote: 'Connecté',
      uptime: '47 j · 06:12:48',
      components: [
        { id: 'cmp-engine',    icon: 'engine',      name: 'Moteur principal MK-IV',  state: 'ok',   machineKey: 'engine',    note: 'nominal' },
        { id: 'cmp-temp',      icon: 'thermometer', name: 'Capteur de température CT-7', state: 'ok', machineKey: null,     note: '648 °C' },
        { id: 'cmp-gen',       icon: 'zap',         name: 'Générateur principal GN-2', state: 'ok', machineKey: 'generator', note: '27.4 V' },
        { id: 'cmp-batt',      icon: 'battery',     name: 'Batterie tampon BT-9',    state: 'warn', machineKey: null,        note: 'charge 62 %' },
        { id: 'cmp-cooler',    icon: 'fan',         name: 'Refroidissement RC-1',    state: 'ok',   machineKey: 'cooler',    note: 'en veille' },
        { id: 'cmp-fuelvalve', icon: 'droplet',     name: 'Soupapes carburant VL-3', state: 'ok',   machineKey: null,        note: '2/2 ouvertes' },
        { id: 'cmp-reactor',   icon: 'reactor',     name: 'Réacteur auxiliaire HX-1', state: 'ok',  machineKey: 'reactor',   note: 'appoint thermique' },
        { id: 'cmp-airlock',   icon: 'lock',        name: 'Sas de soute SAS-2',      state: 'ok',   machineKey: 'airlock',   note: 'fermé' },
        { id: 'cmp-shields',   icon: 'shield',      name: 'Déflecteurs DK-4',        state: 'ok',   machineKey: 'shields',   note: 'en ligne' },
        { id: 'cmp-alarm',     icon: 'bell',        name: 'Klaxon soute KX-9',       state: 'warn', machineKey: 'alarm',     note: 'test hebdo dû' },
        { id: 'cmp-lights',    icon: 'lightbulb',        name: 'Éclairage pont moteurs',  state: 'ok',   machineKey: 'lights',    note: 'nominal' },
      ],
      fs: folder('racine', [
        folder('Engine', [
          file('main.program', MAIN_PROGRAM, 3),
          file('cooling.program', COOLING_PROGRAM, 2),
          file('fuel-mix.program', FUEL_PROGRAM, 1),
        ]),
        folder('Showcase', [
          file('grand-finale.program', GRAND_FINALE_PROGRAM, 1),
        ]),
        file('test.program', TEST_PROGRAM, 0),
      ]),
    },

    {
      id: 'c-security',
      name: 'SÉCURITÉ-1',
      role: 'Passerelle sécurité · sas & périmètre',
      ip: '166.016.002',
      port: 2223,
      model: 'HELIOS SGW-12',
      status: 'online',
      statusNote: 'Connecté',
      uptime: '12 j · 22:41:03',
      components: [
        { id: 'cmp-motion', icon: 'radar',  name: 'Capteur de mouvement MV-2', state: 'ok',   machineKey: null,      note: 'zone C' },
        { id: 'cmp-alarm',  icon: 'bell',   name: 'Alarme AL-1',               state: 'ok',   machineKey: 'alarm',   note: 'armée' },
        { id: 'cmp-cams',   icon: 'camera', name: 'Caméras périmètre (×4)',    state: 'ok',   machineKey: null,      note: 'flux OK' },
        { id: 'cmp-airlock',icon: 'lock',   name: 'Verrouillage sas VL-SAS',   state: 'ok',   machineKey: 'airlock', note: 'verrouillé' },
      ],
      fs: folder('racine', [
        folder('Security', [
          file('alarm.program', ALARM_PROGRAM, 5),
          file('airlock.program', AIRLOCK_PROGRAM, 2),
        ]),
      ]),
    },

    {
      id: 'c-nav',
      name: 'NAVIGATION-1',
      role: 'Ordinateur de vol · capteurs stellaires',
      ip: '166.016.003',
      port: 2224,
      model: 'HELIOS NAV-7',
      status: 'degraded',
      statusNote: 'Lien dégradé (paquet 4.2 %)',
      uptime: '3 j · 14:57:20',
      components: [
        { id: 'cmp-gyro',    icon: 'compass', name: 'Gyroscope GY-1',            state: 'ok',   machineKey: null,      note: 'dérive 0.02°/h' },
        { id: 'cmp-star',    icon: 'star',    name: 'Capteur stellaire ST-4',    state: 'ok',   machineKey: null,      note: '4 étoiles verrouillées' },
        { id: 'cmp-reactor', icon: 'reactor', name: 'Réacteur RTG-7',            state: 'ok',   machineKey: 'reactor', note: 'nominal' },
        { id: 'cmp-antenna', icon: 'antenna', name: 'Antenne longue portée LGA', state: 'warn', machineKey: null,      note: 'gain −6 dB' },
      ],
      fs: folder('racine', [
        folder('Navigation', [
          file('autopilot.program', AUTOPILOT_PROGRAM, 7),
          file('orbit-corr.program', ORBIT_PROGRAM, 4),
        ]),
      ]),
    },

    {
      id: 'c-habitat',
      name: 'HABITAT-1',
      role: 'Confort & survie · niveau pont D',
      ip: '166.016.014',
      port: 2225,
      model: 'HELIOS HAB-3',
      status: 'offline',
      statusNote: 'Hors ligne (dernier contact il y a 6 j)',
      uptime: '—',
      components: [
        { id: 'cmp-o2',     icon: 'wind',      name: 'Capteur O₂',          state: 'off', machineKey: null, note: 'injoignable' },
        { id: 'cmp-co2',    icon: 'flask',     name: 'Capteur CO₂',         state: 'off', machineKey: null, note: 'injoignable' },
        { id: 'cmp-lights', icon: 'lightbulb', name: 'Éclairage de bord',   state: 'off', machineKey: 'lights', note: 'injoignable' },
        { id: 'cmp-hydro',  icon: 'leaf',      name: 'Arrosage serre hydroponique', state: 'off', machineKey: null, note: 'injoignable' },
      ],
      fs: folder('racine', [
        folder('habitat', [
          file('oxygen.program', OXYGEN_PROGRAM, 1),
        ]),
      ]),
    },
  ];
}

/** Arborescence PARTAGÉE : visible depuis tous les ordinateurs. */
export function seedSharedRoot() {
  return folder('partagés', [
    folder('net', [
      file('docking-handshake.program', DOCKING_PROGRAM, 6, ['c-engine', 'c-nav', 'c-security']),
    ]),
    folder('lib', [
      file('thermal-common.program', THERMAL_COMMON_PROGRAM, 4, ['c-engine', 'c-nav']),
    ]),
    folder('kernel', [
      file('panic-handler.program', PANIC_PROGRAM, 9, ['c-engine', 'c-security', 'c-nav']),
    ]),
  ]);
}

/** Ids stables pour le seed initial (surchargés à la première sauvegarde). */
export const SEED_ID_COUNTER_START = 1000;
