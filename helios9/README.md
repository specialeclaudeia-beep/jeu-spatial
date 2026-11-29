# HELIOS-9 — Atelier de programmation embarquée

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.


**Éditeur de code pour les ordinateurs du RV Cassiopeia** — un véritable IDE fonctionnel,
pensé pour s'intégrer plus tard au jeu spatial (Godot) comme écran de programmation des calculateurs de vaisseau.

Interface sobre, moderne, sans effets superflus : fond `#111715`, vert `#38D66B`, vert foncé `#176B3A`, rouge `#F04444`.

---

## Lancer l'application

L'application est **100 % autonome** (aucune dépendance, aucune ressource réseau).
Elle utilise des modules ES : il faut donc la servir via HTTP (l'ouverture directe en `file://` est bloquée par les navigateurs).

```bash
cd starship-ide

# Option 1 — Python (déjà présent partout)
python3 -m http.server 8080

# Option 2 — Node
npx serve .          # ou : npx http-server -p 8080
```

Puis ouvrir **http://localhost:8080** dans un navigateur.

> Aucun `npm install` n'est nécessaire. Aucun build. Aucun CDN.

### Vérification / tests automatisés

```bash
npm test        # 80 vérifications (node --test) : moteur JS (analyse, simulation),
                # pont réellement branché sur le moteur C++ WASM, commande joystick/power
npm run check   # vérification syntaxique de tous les modules
```

---

## 🆕 Atelier 3D — exécuter son code sur le pont moteurs

Le bouton **ATELIER 3D** (barre supérieure) ouvre une scène Three.js où **LUTIN-9**,
une mascotte humanoïde procédurale façon lutin Scratch, exécute réellement votre programme HEL-Lang :

- à chaque `ask`, le lutin **marche jusqu'à la sonde concernée** (pastille de température, colonne de pression…), s'arrête, la lit ;
- à chaque `start`/`stop`, il **désigne la machine** (moteur, refroidissement, boucliers…) et le voyant s'allume ;
- `show` flotte en texte au-dessus de lui, `send` anime un **anneau de diffusion** depuis le mât antenne, `wait` le fait s'accroupir ;
- `if` surchauffé fait clignoter la **vignette d'alarme** ; à la fin, un tampon « SÉQUENCE TERMINÉE » scellé au sol du pont.

L'Atelier rejoue la **vraie simulation du moteur** (`js/lang/hel.js`) : les événements détectés
(`ask`, `machine`, `show`, `send`…) sont convertis en mise en scène, sans interprète dupliqué.
Le ruban « Fil d'exécution » en bas surligne la commande en cours, façon Scratch.
Vitesse de relecture ×1 → ×8, panneau variables / sondes / journal en direct.

### `PROPULSION-1/Showcase/grand-finale.program` — la vitrine

Un programme **long, complexe et 100 % HEL-Lang** (aucune fioriture étrangère au langage) :
montée en température moteur, surchauffe détectée → coupure moteur + klaxon + diffusion `OVERHEAT`,
garde coque (`integrite_min = 90`), boucliers, check/dif + journal, rappels O₂ / tension. À ouvrir dans l'Atelier 3D : c'est le test de non-régression "spectacle".

## Ce que fait l'application (et ce qu'elle ne fait pas)

### ✅ Fonctionnel
- **Vraie édition de code** : numéros de lignes, coloration HEL-Lang, indentation automatique
  (Enter intelligent, Tab / Maj+Tab, désindentation au Backspace), sélection, curseur vert,
  commentaire `Ctrl+/`, sauvegarde `Ctrl+S`, exécution `Ctrl+Entrée`.
- **Onglets multiples** : ouverture simultanée, fermeture (avec garde « non enregistré »),
  point orange si modifié, icône verte = local, icône bleue = partagé.
- **Explorateur réel** : créer / renommer (F2) / supprimer (Suppr) fichiers et dossiers,
  **glisser-déposer** pour déplacer (local ↔ partagé migre la portée), dossiers pliables/dépliables,
  cible de création = dossier sélectionné.
- **4 ordinateurs fictifs** : PROPULSION-1 (en ligne), SÉCURITÉ-1 (en ligne),
  NAVIGATION-1 (lien dégradé), HABITAT-1 (hors ligne). Sélection → toute l'UI se synchronise
  (composants, fichiers locaux, état de liaison — **hors ligne = UPLOAD refusé**, TEST permis).
- **TEST** : analyse statique réelle (grammaire, sondes, machines, indentation, chaînes)
  avec surbrillance des lignes en erreur + **exécution simulée** (sondes dérivent : la température
  monte et finit par déclencher le branchement `OVERHEAT`). N'installe **jamais** le programme.
- **UPLOAD** : enregistre puis déploie — local : la machine concernée seule ; **partagé : diffusion
  à toutes les machines en ligne** qui exécutent le programme (confirmation avec liste des postes ;
  les hors ligne sont signalées et laissées sur l'ancienne version). Numéros de version incrémentés,
  badges `v3` dans l'explorateur et la barre de statut.
- **STOP** : interrompt TEST ou UPLOAD en cours (bouton armé, rouge pulsant, uniquement actif pendant une opération).
- **Terminal** : sorties `show`, messages `send`, erreurs syntaxe/exécution, résultats de test —
  typés et colorés, redimensionnable (poignée), masquable / restaurable, compteur d'erreurs.
- **Persistance locale** (`localStorage`) des fichiers, onglets, dossiers et versions installées.
  « réinit. démo » (barre de statut) restaure les données d'origine.
- **Atelier 3D** (voir plus haut) : exécution visuelle, panneau d'état en direct, fil d'exécution cliquable.
- **Moteur optimisé** : analyse statique mise en cache (LRU 50 entrées, ~2–3 ms par analyse en régime),
  analyse incrémentale à chaque frappe, simulation à `paceMs: 0` pour le relai visuel.

### ❌ Hors périmètre (par choix, cf. cahier des charges §8)
- Le véritable moteur d'exécution HEL-Lang pour le jeu.
- La communication réseau réelle entre calculateurs.
- Le contrôle des composants / la simulation électrique / le pont Godot.
> L'architecture est prête pour les accueillir : voir « Intégration au jeu » plus bas.

---

## HEL-Lang (langage validé — pages Notion de référence)

HEL-Lang reproduit ici le **langage électrique programmable** décrit dans la page Notion
« Langage électrique programmable — commandes et règles validées » (dont les ajouts validés du 2026-11-28).
Exemple réel :

```
seuil = 640
always repeat frequency(120)
    ask temp
    if temp > 650
        then stop engine
        send "OVERHEAT"
    else
        send "RAS"
```

| Construction | Rôle |
|---|---|
| `nom = valeur` | affectation (la variable est créée par la 1ʳᵉ affectation ; `last_x` = valeur précédente) |
| `always repeat [frequency(n)]` | boucle sans fin — `n` en ticks (cadence nominale) |
| `repeat (10)` | boucle exactement n fois |
| `while <condition>` / `else` | répète tant que c'est vrai ; `else` exécuté une fois à la fin |
| `stop repeat` | arrête la boucle courante uniquement |
| `break` / `continue` | sortir / passer à l'itération suivante de la boucle courante |
| `if` / `else if` / `else` / `then` | conditionnelles (indentation = blocs, 4 espaces) |
| `check x / y` puis `if dif` | comparaison différée — alimente le `if` immédiatement suivant |
| `not` / `and` / `or` / `btwn(x, y, z)` | logique booléenne |
| `ask <sonde>` | lire : `temp` `pressure` `fuel` `hull` `o2` `motion` `voltage` `x` `y` |
| `x% power cible(x′)` | joystick : `eff = nominale(cible) × |axe| / 1000` ; `x′ = eff` en portée prime (`y%` symétrique) |
| `show <texte\|var>` / `clear screen` | écrire dans le terminal local / effacer l'écran |
| `log <texte\|var>` / `show log` / `clear log` | journal d'activité du PC (survivant à `clear screen`) |
| `start` / `stop / put <machine>` | actionneurs : `engine` `cooler` `alarm` `generator` `airlock` `lights` `shields` `reactor` |
| `sup <var>` | supprimer la valeur (la variable existe toujours) |
| `send` / `alert` / `respond` / `reply "…"` | messages (diffusion si sans destinataire) |
| `receive [only wtd (message, alert[, approb])] [from (ip)]` | réception filtrée |
| `approb <action> [to <ip>]` / `confirm [(n)]` | action demandée à distance + attente de confirmation (else au-delà du délai) |
| `wait (n)` / `wait(x=y)[+/-]` | attendre n ticks ou une condition (suffixe `+` = ≥, `-` = ≤) |
| `unwait "2"` · `if … then unwait` | interruption d'attente |
| `time` | temps écoulé dans le `wait` ; parenthèses = secondes (`time => (152)`), sans = ticks |
| `create command nom (p1, p2)` / `return` | commandes personnalisées (paramètres tous obligatoires) |
| `min` `max` `abs` `simp` `random` | fonctions mathématiques (arrondi à 2 décimales) |
| `# commentaire` | commentaires |

Expression : nombres, chaînes, `+ - * / %`, parenthèses, comparaisons (`= == != < > <= >=` ; graphies
du jeu `=>` / `=<` acceptées), `not` unaire, `-` unaire. Le temps du jeu se compte en **ticks**, pas en secondes.
Indentation par **4 espaces** (les tabulations sont refusées). Erreurs au format `Error at line N: …` ;
la commande sans effet produit l'avertissement distinct `Command useless at line N.`

---

## Structure du projet

```
starship-ide/
├── index.html                  # ossature (topbar / sidebar / éditeur / terminal / statusbar)
├── package.json                # « type: module » — aucun outil de build
├── css/
│   ├── base.css                # palette, grille générale, barre de statut, scrollbars
│   ├── topbar.css              # TEST / UPLOAD / STOP / ADD NEW FILE
│   ├── sidebar.css             # carte machine, composants, aide HEL, explorateur
│   ├── editor.css              # onglets, surface d'édition (pre + textarea), coloration
│   ├── terminal.css            # console, poignée de redimensionnement
│   └── modal.css               # boîtes de dialogue
├── js/
│   ├── main.js                 # assemblage (câblage des évènements)
│   ├── store.js                # état global, persistance, opérations (fichiers/dossiers/onglets)
│   ├── tabs.js                 # barre d'onglets
│   ├── editor.js               # éditeur (gouttière, surbrillance, indentation auto, diagnostics)
│   ├── explorer.js             # arborescence local/partagé + glisser-déposer
│   ├── sidebar.js              # identité calculateur, composants, aide commandes cliquable
│   ├── terminal.js             # rendu console + redimensionnement
│   ├── statusbar.js            # barre de statut (chemin, dirty, version installée, Ln/Col)
│   ├── topbar.js               # états actifs/inactifs des boutons + horloge vaisseau
│   ├── data/seed.js            # ordinateurs, composants, programmes d'exemple (dont Showcase/grand-finale.program)
│   ├── atelier/                # ── Atelier 3D ──
│   │   ├── atelier.js          # orchestrateur (scène, caméra orbitale, rejeu des événements)
│   │   ├── room.js             # Pont moteurs procédural (15 stations animées)
│   │   ├── lutin.js            # LUTIN-9, humanoïde procédural (poses idle/walk/point/panic…)
│   │   ├── fx.js               # anneaux de diffusion, flashes au sol
│   │   └── tween.js            # mini moteur de tween + easings
│   ├── vendor/three.module.min.js  # Three.js 0.160.0 (embarqué, zéro CDN)
│   ├── lang/
│   │   ├── spec.js             # métadonnées HEL-Lang (sondes, machines, aide)
│   │   ├── hel.js              # parseur + validateur statique + simulateur (ancien moteur JS ; le C++ fait foi)
│   │   └── highlighter.js      # coloration syntaxique (HTML par ligne)
│   ├── sim/
│   │   ├── session.js          # opération courante (TEST/UPLOAD) + annulation (STOP)
│   │   ├── runner.js           # TEST : validation puis simulation
│   │   └── uploader.js         # UPLOAD : enregistrement, diffusion multi-machines, versions
│   └── ui/
│       ├── dom.js              # el(), escapeHtml(), sleep() annulable…
│       ├── icons.js            # icônes SVG inline (aucune ressource externe)
│       ├── dialogs.js          # modales (confirmation, saisie de nom)
│       └── fileActions.js      # enregistrer / fermer avec garde / ADD NEW FILE
├── test/
│   ├── engine.test.mjs         # moteur JS historique
│   ├── parity.test.mjs         # parité fixtures JS/C++
│   ├── power.test.mjs          # sémantique x%/y% power (côté JS)
│   └── bridge.test.mjs         # pont GUI → WASM (Import réel)
└── README.md
```

Choix d'architecture : **zéro framework**. Les modules ES sont des composants
(`mountX()` + abonnement au `store` par évènements) : lisibles, testables, et réutilisables
tels quels dans une webview Godot.

---

## Intégration au jeu (plus tard)

Points d'extension prévus :

1. **Exécution réelle** — remplacer/étendre `js/sim/runner.js` par un pont vers le moteur Godot
   (`window.godotBridge.runProgram(path)`), en conservant l'API `runTest()` et le canal d'émission
   `emit(type, text)` → le terminal restera identique.
2. **Fichiers réels** — `store.js` isole tout l'accès au système de fichiers. Remplacer les graines
   de `seed.js` + la persistance `localStorage` par des appels `godotBridge.fs.*`.
3. **HEL-Lang** — la grammaire vit dans `js/lang/` (parseur, validation, coloration) et ne dépend
   d'aucun DOM : réutilisable pour la complétion, un LSP, ou côté éditeur de niveau.
4. **Thème** — toute la palette est en variables CSS (`css/base.css : :root`).
5. **Atelier 3D** — la scène et la mascotte (`js/atelier/`) sont sans framework et n'importent
   three.js que dynamiquement : la vue est un bon modèle de « pont d'inspection » réutilisable côté Godot.

---

## Notes de conception

- Le **vert foncé `#176B3A`** demandé pour les variables est, à l'écran, porté par une variante
  légèrement éclaircie (`#35A065`, « vert profond ») : `#176B3A` est illisible tel quel en texte
  13 px sur `#111715`. Les surfaces (bordures, accents) gardent bien `#176B3A`.
- Les **badges hors ligne** HABITAT-1 illustrent la règle : UPLOAD refusé proprement, TEST toujours
  utilisable (simulation locale indépendante du réseau).
- Version de l'atelier : **HELIOS-9 v1.0.0 · HEL-Lang v1.0.0**.
