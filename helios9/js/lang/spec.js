/* ═══════════════════════════════════════════════════════════
   HEL-Lang — métadonnées du langage (aide, validation, simulation)
   Aligné sur la page Notion « Langage électrique programmable —
   commandes et règles validées » (dont ajouts validés du 2026-11-28).
   ═══════════════════════════════════════════════════════════ */

/** Sondes disponibles (composants lisibles par « ask »). */
export const SENSORS = [
  { name: 'temp',     unit: '°C',  baseline: 636, note: 'Température du moteur' },
  { name: 'pressure', unit: 'bar', baseline: 1.01, note: 'Pression cuve carburant' },
  { name: 'fuel',     unit: '%',   baseline: 62,  note: 'Niveau de carburant' },
  { name: 'hull',     unit: '%',   baseline: 98,  note: 'Intégrité structurelle' },
  { name: 'o2',       unit: '%',   baseline: 20.9, note: 'Niveau O₂ à bord' },
  { name: 'motion',   unit: 'bool', baseline: 0,  note: 'Détection de mouvement (0/1)' },
  { name: 'voltage',  unit: 'V',   baseline: 27.4, note: 'Tension du bus électrique' },
  { name: 'x',         unit: 'axe', baseline: 0,    note: 'Position X du joystick (−1000…1000)' },
  { name: 'y',         unit: 'axe', baseline: 0,    note: 'Position Y du joystick (−1000…1000)' },
];

/** Machines / actionneurs connus de HEL-Lang. */
export const MACHINES = [
  'engine', 'cooler', 'alarm', 'generator',
  'airlock', 'lights', 'shields', 'reactor',
];

/** Types de messages valides dans « receive only wtd (…) ». */
export const MESSAGE_TYPES = ['message', 'alert', 'approb'];

/** Groupes affichés dans l'aide latérale (clic = insérer le gabarit). */
export const COMMAND_GROUPS = [
  {
    id: 'conditions',
    label: 'Conditions',
    items: [
      { sig: 'if … then … else',        desc: 'Condition + branche alternative',             template: 'if temp > 650\n    then stop engine\nelse\n    send "RAS"' },
      { sig: 'else if …',               desc: 'Enchaîner des conditions alternatives',       template: 'else if temp > 640\n    then start cooler' },
      { sig: 'check x / y',             desc: 'Comparer deux valeurs ; le if suivant utilise le résultat', template: 'check temp/last_temp\nif dif\n    then log "delta thermique"' },
      { sig: 'dif / = / > / <',         desc: 'Comparateurs utilisés après un check',        template: 'check temp/last_temp\nif >\n    then show temp' },
      { sig: 'and / or / not',          desc: 'Combiner et inverser des conditions',         template: 'if temp => 650 and engine = on\n    then send "RAS" to 166.016.001 frequency(12)' },
      { sig: 'btwn(x, y, z)',           desc: 'Vrai si x est strictement entre y et z',      template: 'if btwn(temp, 600, 650)\n    then show "zone surveillée"' },
      { sig: 'while <condition>',       desc: 'Répéter tant que la condition est vraie',     template: 'while temp =< 650\n    wait (12)' },
      { sig: 'while … else',            desc: 'else exécuté une seule fois quand la condition devient fausse', template: 'while temp =< 650\n    wait (12)\nelse\n    send "DANGER"' },
      { sig: 'break',                   desc: 'Quitter immédiatement la boucle courante',    template: 'break' },
      { sig: 'continue',                desc: 'Passer directement à l’itération suivante',   template: 'continue' },
    ],
  },
  {
    id: 'boucles',
    label: 'Boucles & répétitions',
    items: [
      { sig: 'always repeat',                desc: 'Répéter indéfiniment (cadence des ticks du jeu)', template: 'always repeat\n    ask temp\n    show temp' },
      { sig: 'always repeat frequency(n)',   desc: 'Répéter selon la fréquence indiquée (ticks)',      template: 'always repeat frequency(12)\n    ask temp' },
      { sig: 'repeat (10)',                  desc: 'Répéter exactement n fois',                        template: 'repeat (10)\n    ask temp' },
      { sig: 'stop repeat',                  desc: 'Arrêter uniquement la boucle courante',            template: 'stop repeat' },
      { sig: 'pause / resume',               desc: 'Mettre en pause / reprendre la boucle concernée',  template: 'pause' },
    ],
  },
  {
    id: 'donnees',
    label: 'Données & composants',
    items: [
      { sig: 'ask <composant>',    desc: 'Lire un composant (temp, pressure, fuel, hull, o2, motion, voltage, x, y)', template: 'ask temp' },
      { sig: 'nom = valeur',       desc: 'Affecter une valeur (variable créée à la 1ʳᵉ affectation)',            template: 'seuil = 650' },
      { sig: 'sup <variable>',     desc: 'Supprimer la valeur actuelle (la variable existe toujours)',           template: 'sup temp' },
      { sig: 'show <texte|var>',   desc: 'Afficher sur l’écran du PC local (pas sur le réseau)',                 template: 'show temp' },
      { sig: 'start <machine>',    desc: 'Démarrer un composant (engine, cooler, alarm…)',                       template: 'start engine' },
      { sig: 'stop <machine>',     desc: 'Arrêter un composant',                                                 template: 'stop engine' },
      { sig: 'put prop(cible) to (v)', desc: 'Définir une valeur sur un composant',                               template: 'put power(engine) to (3000)' },
      { sig: 'x% power cible(s′)', desc: 'Cible proportionnelle : |axe|/1000 × nominale ; s′ = valeur calculée', template: 'ask x\nif x < 0\n    then x% power engine(x\')' },
    ],
  },
  {
    id: 'reseau',
    label: 'Communication réseau',
    items: [
      { sig: 'send "…" to <ip>',                  desc: 'Message normal (sans destinataire = tout le réseau)',     template: 'send "RAS" to 166.016.001' },
      { sig: 'send "…" … frequency(12)',          desc: 'Envoi cadencé (p. ex. dans un while)',                    template: 'send "RAS" to 166.016.001 frequency(12)' },
      { sig: 'alert "…"',                         desc: 'Message prioritaire',                                     template: 'alert "SURCHAUFFE" to 166.016.001' },
      { sig: 'respond "…"',                       desc: 'Diffusion à tout le réseau',                              template: 'respond "BALISE"' },
      { sig: 'reply "…"',                         desc: 'Répondre uniquement à l’expéditeur du dernier message',   template: 'reply "DONE"' },
      { sig: 'receive',                           desc: 'Recevoir tous les messages',                              template: 'receive' },
      { sig: 'receive only wtd (alert)',          desc: 'Ne retenir que certains types (message, alert, approb)',  template: 'receive only wtd (alert)' },
      { sig: '… from (ip)',                       desc: 'Filtrer aussi par adresse d’expéditeur',                  template: 'receive only wtd (alert, message) from (192.168.1.10)' },
      { sig: 'approb <action> [to <ip>]',         desc: 'Demander à un ordinateur distant d’effectuer une action', template: 'approb engine = on to 166.016.002' },
      { sig: 'confirm (150)',                     desc: 'Attendre la confirmation (délai en ticks ; illimité sans argument)', template: 'confirm (150)\nelse\n    send "NO RESPONSE"' },
    ],
  },
  {
    id: 'attentes',
    label: 'Attentes & interruptions',
    items: [
      { sig: 'wait (120)',              desc: 'Attendre 120 ticks',                                template: 'wait (120)' },
      { sig: 'wait(temp=650)',          desc: 'Attendre une égalité exacte',                       template: 'wait(temp=650)' },
      { sig: 'wait(temp=650)+',         desc: 'Attendre que la valeur atteigne ≥ 650',             template: 'wait(temp=650)+' },
      { sig: 'wait(temp=650)-',         desc: 'Attendre que la valeur descende ≤ 650',             template: 'wait(temp=650)-' },
      { sig: 'wait (alert from ip)',    desc: 'Attendre une alerte provenant d’une IP',            template: 'wait (alert from 166.016.016)' },
      { sig: 'if … then unwait',        desc: 'Interruption : un événement met fin à l’attente',   template: 'wait(temp=650)\nif alert from 166.016.016\n    then unwait' },
      { sig: 'unwait "2"',              desc: 'Annuler le 2ᵉ wait de la boucle (haut en bas)',     template: 'unwait "2"' },
      { sig: 'time => (152)',           desc: 'Temps écoulé — parenthèses = secondes, sinon ticks', template: 'if time => (152)\n    then stop engine' },
    ],
  },
  {
    id: 'commandes',
    label: 'Commandes personnalisées',
    items: [
      { sig: 'create command nom (…)',  desc: 'Définir un groupe d’instructions réutilisable',      template: 'create command start_engine (state, power)\n    engine = start (state)\n    put power(engine) to (power)' },
      { sig: 'start_engine (on, 3000)', desc: 'Appel — tous les paramètres sont obligatoires',      template: 'start_engine (on, 3000)' },
      { sig: 'return <valeur>',         desc: 'Renvoyer une valeur vers l’endroit où la commande a été appelée', template: 'return temp' },
      { sig: 'temp’',                   desc: 'Valeur provenant de la commande personnalisée précédente', template: "show temp'" },
    ],
  },
  {
    id: 'math',
    label: 'Calculs & fonctions',
    items: [
      { sig: '+ - * / %',               desc: 'Opérations de base (arrondi à 2 décimales)',        template: 'total = fuel % 100' },
      { sig: 'simp(x)+ / simp(x)-',     desc: 'Arrondi au supérieur / à l’inférieur',              template: 'entier = simp(12.7)+' },
      { sig: 'min(x,y) / max(x,y)',     desc: 'Plus petite / plus grande valeur',                  template: 'pire = min(temp, 500)' },
      { sig: 'abs(x)',                  desc: 'Valeur absolue',                                    template: 'delta = abs(temp - redline)' },
      { sig: 'random(x,y) [d|c]',       desc: 'Entier aléatoire inclusif ; d = dixièmes, c = centièmes', template: 'delta = random(-5, 5)' },
    ],
  },
  {
    id: 'terminal',
    label: 'Écran & journal',
    items: [
      { sig: 'show "…" / show x',   desc: 'Afficher du texte ou une valeur (écran local)',        template: 'show "température extérieure"' },
      { sig: 'clear screen',        desc: 'Effacer l’écran du terminal du PC',                    template: 'clear screen' },
      { sig: 'log "…" / log x',     desc: 'Enregistrer un événement dans le journal du PC',       template: 'log "Moteur arrêté"' },
      { sig: 'show log',            desc: 'Afficher le journal d’activité',                       template: 'show log' },
      { sig: 'clear log',           desc: 'Effacer le journal d’activité',                        template: 'clear log' },
    ],
  },
];
