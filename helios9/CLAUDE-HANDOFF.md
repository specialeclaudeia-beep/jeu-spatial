# CLAUDE-HANDOFF — HELIOS-9 / HEL-Lang

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.


**Date :** 2026-11-29  
**Projet :** HELIOS-9 — Atelier de programmation embarquée pour le RV Cassiopeia (vaisseau spatial, projet de jeu).  
**Format :** application web statique autonome + moteur C++ porté du moteur JavaScript.  
**Intégration cible :** Godot (GDExtension ou module statique), aujourd'hui pas encore validée.

> Ce document est un repère pour un agent/développeur qui prend la suite. Il ne remplace pas les sources de vérité : exécuter les tests et lire `docs/ARCHITECTURE.md`, `PARITY-AUDIT-2026-11-28.md` et les contrats du moteur avant de modifier quoi que ce soit.

---

## 1. État actuel — honnête

### Terminé et livré

- Application web autonome (sans framework, sans CDN, sans dépendance runtime).
- HEL-Lang v1 : parseur, validateur statique, simulateur (`js/lang/hel.js`) — ancien moteur JS ; **depuis le 29/11, la référence est le moteur C++**.
- Moteur C++17 dans `engine-cpp/`, portage 1:1 du comportement JS.
- Pont `js/bridge/helBridge.js` : WASM par défaut, repli automatique sur `hel.js`, événements aplatis compatibles Atelier 3D.
- WASM précompilé commis dans `js/bridge/wasm/`.
- Phase 2 : commande joystick `x% / y% power` (voir section 5).
- Tests et doc de parité à jour au moment de la création de ce fichier.

### Vérifications passées sur la machine de travail

| Vérification | Commande | Résultat |
|---|---|---|
| Analyse syntaxique JS | `npm run check` | OK |
| JS (modèle web) + pont + power | `npm test` | **80/80** (106/106 après l'étape A du 29/11) |
| Moteur C++ natif | `cd engine-cpp && make test` | **126/126** (+ 101/101 de `test_noms` après l'étape A) |
| CLI C++ | `cd engine-cpp && ./build/hel run … --joystick …` | OK |
| Build WASM phase 2 | `make wasm` (closure Emscripten disponible) | Réussi, puis scratch purgé |

### Limites connues — ne pas les présenter comme terminées

- La GUI n'a pas été testée en navigateur dans cette session (TEST / Atelier 3D / STOP doivent être validés par l'utilisateur ou Playwright disponible).
- La GUI n'a **pas de contrôle manette** : `x%/y% power` est codé et testé côté moteur, mais `ctx.joystick` n'est passé par aucun écran.
- L'Atelier 3D n'affiche pas encore les puissances `power` ; aucun mapping `machine/power → effet visuel/son/propulseur` réel.
- `engine-cpp/godot/godot_adapter.cpp` a été vérifié en syntaxe ; la GDExtension Godot n'a **pas** été compilée/liée ni exécutée dans Godot.
- L'analyse statique (`analyze`) n'est pas portée en C++ ; elle reste fournie par `js/lang/hel.js`.
- WASM régénéré ; ensuite tout l'Emscripten de scratch a été purgé. Un rebuild `.wasm` exige Emscripten (voir section 7).
- Pas de git ; l'archive zip est le livrable.

---

## 2. Architecture

```text
GUI starship-ide (index.html, js/*)
        │
        ▼
js/bridge/helBridge.js
        │
        ├── WASM (défaut) ──► engine-cpp (compilé, ABI hel_engine.h)
        │
        └── js/lang/hel.js (repli automatique si WASM indisponible)

js/lang/hel.js fournit aussi analyze() — présente dans les 2 backends, absente du C++.
```

Principes :

- ~~hel.js est la source de vérité comportementale~~ → **depuis le 29/11 : le moteur C++ est la source de vérité** (règle de Gwenaël). Si JS et C++ divergent, c'est le JS qu'on corrige pour suivre le C++ (tant que le JS existe), puis on ajoute les deux tests. Aucun repli silencieux vers le JS : le pont l'annonce dans le terminal.
- **La GUI ne parle jamais au moteur directement** : toujours via `helBridge.js`.
- **Aucun framework frontend et aucun CDN** : licence/robustesse/offline priment.
- **ABI additive uniquement** : `hel_engine_run_ex` est figée ; la phase 2 passe par `hel_engine_run_ex2`.
- **Le moteur livre des événements, pas des pixels** : `machine`, `power`, `show`, `send`… l'UI/Atelier/Godot décide de la mise en scène.

Fichiers clés :

| Fichier | Rôle |
|---|---|
| `js/lang/hel.js` | Parseur + validateur + simulateur JS (ancien moteur du modèle web ; suit le C++) |
| `js/lang/spec.js` | Métadonnées HEL-Lang : sondes, machines, aide latérale |
| `js/bridge/helBridge.js` | Pont GUI ↔ moteurs ; sérialisation inbox/nominales/joystick ; rejeu pacement + STOP ; repli JS |
| `js/bridge/wasm/hel_engine.{js,wasm}` | WASM précompilé commis |
| `engine-cpp/src/*.cpp/.hpp` | Moteur C++17 (`ast`, `lexer`, `sensors`, `expr`, `parser`, `interpreter`, `capi`) |
| `engine-cpp/cli/hel.cpp` | CLI `hel run|parse` ; flags `--joystick`, `--nominal`, `--default-nominal` |
| `engine-cpp/godot/hel_engine.h` | ABI C publique (`run`, `run_ex`, `run_ex2`) |
| `engine-cpp/godot/godot_adapter.cpp` | Façade prévue GSPlugin/GDExtension (non compilée) |
| `engine-cpp/godot/INTEGRATION-GODOT.md` | Checklist d'intégration Godot |
| `docs/ARCHITECTURE.md` | Architecture détaillée, transport WASM, décisions structurantes |
| `PARITY-AUDIT-2026-11-28.md` | Audit initial de parité JS/C++ |
| `test/` | Tests Node : `engine`, `parity`, `power`, `bridge` |
| `engine-cpp/tests/test_main.cpp` | Tests C++ natifs (126 vérifications) |
| `engine-cpp/tests/fixtures/` | 13 programmes du seed, dont `PROPULSION-1/Showcase/grand-finale.program` |

---

## 3. Commandes

### Ouvrir l'application

```bash
cd starship-ide
python3 -m http.server 8080 --bind 0.0.0.0
# puis ouvrir http://localhost:8080
```

`package.json` expose aussi `npm start` (même effet). Aucun `npm install` n'est requis.

### Tests JS / pont

```bash
npm run check       # syntaxe des modules importés
npm test            # 80 vérifications (moteur JS + ponts + power)
```

### Tests C++ natifs

```bash
cd engine-cpp
make                # CLI + tests
make test           # test_main 126/126 puis test_noms 101/101 (étape A)
./build/hel run tests/fixtures/PROPULSION-1/Showcase/grand-finale.program
```

CLI avec manette / nominales (les valeurs ne sont jamais définitives dans le moteur) :

```bash
./build/hel run programme.program \
  --joystick -506,0 \
  --nominal engine=4000,'cooler=1500' \
  --default-nominal 3000
```

> Syntaxe `--nominal` : `machine=watts[;machine2=watts;*=watts]`. La valeur `*` s'applique aux appareils sans nominal explicite.

### WASM

```bash
cd engine-cpp
EMCC=/chemin/vers/emcc make wasm
```

Ou : environnement standard avec `emcc` dans le PATH. Expérience historique sur cette machine :
`apt install emscripten` échoue (conflit node-acorn ↔ nodejs 20) ; procédure validée = `apt-get download` de toute la closure + `dpkg-deb -x` dans un scratch, puis `EM_CONFIG` + `LD_LIBRARY_PATH`. Voir `docs/ARCHITECTURE.md`, section Emscripten. Le scratch actuel est absent du livrable : le WASM est déjà généré.

---

## 4. HEL-Lang — points critiques

- Indentation : **4 espaces**. Pas de tabulation.
- `then`/`else` : même indentation que l'hôte ; blocs indentés.
- `check …` puis `if dif` : le `check` alimente le `if dif` suivant, une seule fois.
- `x'` : référence à la valeur "prime" exposée après une commande personnalisée **ou** après un `x%/y% power`.
- Machines connues : `engine`, `cooler`, `alarm`, `generator`, `airlock`, `lights`, `shields`, `reactor`, `x`/`y` étant des **sondes**, pas des machines.
- Sondes : `temp`, `pressure`, `fuel`, `hull`, `o2`, `motion`, `voltage`, **`x`**, **`y`**.
- `frequency(n)` ignoré (parité JS). `confirm(n<20)` échoue volontairement (parité JS).
- `always repeat` équivaut à une boucle infinie (bornée à 3 cycles de simulation).

---

## 5. Phase 2 — `x% / y% power` (spécification actuelle)

Syntaxe :

```hel
x% power cible(x')
y% power cible(y')
```

Sémantique :

```text
eff = nominale(cible) × |axe| / 1000        (arrondi 2 décimales)
```

- `eff` est **toujours positif** (pas de puissance signée).
- La **cible** est n'importe quel appareil ayant une puissance nominale (`engine` n'est qu'un exemple).
- La cible passe à `eff` en émettant l'événement :
  `type=machine`, `line=N`, `data={machine, action=power, value=eff}`.
- La valeur est exposée dans la portée **prime** sous la lettre d'axe :
  `x' = eff` pour `x% power`, `y' = eff` pour `y% power`.
- `x`/`y` sont des capteurs-sondes ; lecture `ask x`, conditions (`if x < 0`), etc. ; **pas de dérive**.

Nominale par appareil :

- Fournie par l'hôte (`ctx.nominalPower` côté JS, `SimContext::nominalPower` côté C++).
- Repli : `ctx.defaultNominalPower` (2000 documenté), surchargeable.
- Joker : `*` pour tout appareil sans nominal explicite.
- **Aucune table définitive n'est codée en dur dans le moteur.** Le jeu/Godot/utilisateur choisit.

Pont web :

- `helBridge.js` transporte les axes et nominales via `hel_engine_run_ex2` (ajout additif).
- Si un module WASM antérieur à phase 2 est chargé, repli transparent sur `hel_engine_run_ex` (axes = 0).
- `hel.js` reçoit les mêmes valeurs via `simulate(..., { joystick: { x, y }, nominalPower, defaultNominalPower })`.

**Constate :** aucun bouton / slider web n'envoie ces valeurs pour l'instant ; le chemin est vérifié en natif/WASM/pont, pas en GUI.

---

## 6. Contrat ABI C (`godot/hel_engine.h`)

Exports :

```c
const char* hel_engine_version(void);
const char* hel_engine_run(const char* source);
const char* hel_engine_run_ex(const char* source, unsigned seed,
                              const char* localIp, const char* fakeInbox);
const char* hel_engine_run_ex2(const char* source, unsigned seed,
                               const char* localIp, const char* fakeInbox,
                               double joystickX, double joystickY,
                               double defaultNominalPower,
                               const char* nominalSpec);
void hel_engine_free(const char* s);
```

`fakeInbox` : une entrée par ligne ; champs séparés par U+001F (`\x1f`) ; exemple :
`"alert\x1f166.016.016\x1fDANGER"`.

`nominalSpec` : `machine=watts[;machine2=watts;*=watts]`.

`ex2` est un **sur-ensemble additif** : `run_ex` reste inchangée. Sortie JSON unique :

```json
{"ok":true,"outputs":1,"lines":[…],"events":[…],"log":[…]}
```

Le pointeur retourné appartient au moteur et doit être libéré avec `hel_engine_free`.

---

## 7. WASM — build et livrable

- Le fichier commis est `js/bridge/wasm/hel_engine.js` + `hel_engine.wasm` (`EXPORT_NAME=HelEngineModule`).
- `helBridge.js` importe ces deux fichiers ; `js/bridge/wasm/hel_engine.js` doit passer `node --check`.
- Le scratch d'Emscripten n'est ni dans le livrable, ni nécessaire à l'exécution.
- Pour reconstruire : suivre `docs/ARCHITECTURE.md` (closure Emscripten + `dpkg-deb -x`, pas d'`apt install` complet ici).

---

## 8. Persistance / déploiement

- Pas de git dans le livrable. La copie de référence du chantier est l'archive `starship-ide.zip` (exclusions : `node_modules/`, `engine-cpp/build/`, `.scratch/`, `*.pyc`).
- L'application web est 100 % statique : déployer tel quel derrière HTTP (le jeu Godot pourra charger la page en webview).
- Port 8080 de la machine de travail appartient à un serveur Python utilisateur actif au moment de la rédaction : ne pas le tuer.

---

## 9. Règles à respecter en continuant

1. Ne pas ajouter de fonctionnalité GUI avant de stabiliser la sémantique moteur par des tests.
2. Tout ajout de sémantique doit passer dans **les deux moteurs** et **les deux suites de tests** :
   - JS (modèle web, suit le C++) : `npm test` ;
   - C++ : `cd engine-cpp && make test`.
3. Conserver l'ABI : aucun ajout qui casse `hel_engine_run_ex`.
4. Aucune dépendance réseau runtime côté page web.
5. Ne pas coder de valeur nominale définitive pour un appareil dans le moteur.
6. Ne pas masquer un repli silencieux : `helBridge.status()` doit continuer à annoncer `wasm`, `js` ou `null`.
7. Ne pas déclarer "Godot intégré / manette / Atelier poweré / navigateur OK" sans preuve d'exécution.

---

## 10. Suite logique des travaux

Ordre recommandé :

1. **Sanity browser smoke test** (http server + TEST/Atelier/STOP + console Atelier).
2. **Bouton/manette web** : brancher `ctx.joystick` depuis l'UI le moins invasive possible ; valider STEP visuel.
3. **Atelier 3D** : mapper événement `machine`/`action=power` sur un retour visuel (jauge, propulseur, lampe…).
4. **Godot** : construire la GDExtension/module via `engine-cpp/godot/INTEGRATION-GODOT.md`, compiler, lier, exécuter `p4test` exemple ; valider `run_ex2` avec manette réelle.
5. **Analyse statique portée** (optionnelle) en C++ **uniquement** si le jeu/Godot doit s'affranchir totalement du JS.
6. **Packaging final** : zip/webview, doc de déploiement, versionning.

---

## 11. Documents à lire en priorité

- `README.md` — usage, installation, limites, intégration jeu
- `docs/ARCHITECTURE.md` — architecture, recette Emscripten, phase 2, décisions
- `PARITY-AUDIT-2026-11-28.md` — audit initial JS/C++
- `engine-cpp/README.md` — build, WASM, tests natifs
- `engine-cpp/godot/INTEGRATION-GODOT.md` — intégration Godot
- `engine-cpp/godot/hel_engine.h` — contrat ABI
- `js/bridge/helBridge.js` — comment la GUI passe du code au moteur
*{
  Le moteur C++ fait foi (29/11). Tant que npm test et make test ne sont pas verts, ne pas livrer.
}*
