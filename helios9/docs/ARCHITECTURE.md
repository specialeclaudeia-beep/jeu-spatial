# HELIOS-9 — Architecture du moteur HEL-Lang (C++) et du pont GUI

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.


> Complément de `PARITY-AUDIT-2026-11-28.md`. Audit de parité : `docs/PARITY-AUDIT-2026-11-28.md`.

## 1. Vue d'ensemble

```
┌─────────────────────────── GUI (conservée, inchangée) ───────────────────────────┐
│ terminal/editeur/atelier (js/*.js)  ──►  helBridge (js/bridge/helBridge.js)      │
└──────────────────────────────────────────────┬──────────────────────────────────┘
                                               │ import unique, 2 backends
            ┌──────────────────────────────────┼─────────────────────────────────┐
            ▼                                  ▼                                 ▼
   WASM (défaut)                     repli JS (automatique)              analyse statique
   engine-cpp compilé                 js/lang/hel.js                      js/lang/hel.js
   via Emscripten                     (simulate historique)                (analyze, toujours)
            │                                  │                                 │
            └──────────────► moteur hel-engine (C++) ◄── fait foi depuis le 29/11 ─┘
                             (C++17, sans dépendance)
```

Principe : **la GUI n'importe plus `js/lang/hel.js` que par le pont**
(`js/bridge/helBridge.js`) pour la *simulation* ; l'analyse statique reste
fournie par hel.js (non portée à ce stade). Le moteur C++ est le même pour la
GUI (WASM), la CLI, les tests natifs et la future intégration Godot.

## 2. Backends du pont (interchangeables, sans divergence d'API)

| Backend | Quand | Sémantique | Différences assumées |
|---|---|---|---|
| `wasm` (défaut) | toujours, si `js/bridge/wasm/hel_engine.{js,wasm}` est servi | moteur C++ (port validé) | simulation **instantanée** ; le pont **rejoue** les lignes avec `paceMs` et respecte STOP entre deux lignes ; `clear screen` interposé sur « (écran effacé) » ; graine **déterministe** (`ctx.seed`, défaut 42) |
| `js` (repli auto) | WASM introuvable/échec de chargement | hel.js, comportement d'origine | `Math.random` (non déterministe) ; `paceMs`/`cyclePauseMs` natifs ; signal abort natif |

`helBridge.status()` → `{ backend: 'wasm' | 'js' | null, error, version }` — toujours honnête,
jamais de repli silencieux (console.warn tracé). Les événements WASM sont **normalisés à plat**
comme ceux de hel.js (`{type, line, ticks, …data}` avec valeurs numériques typées) —
le code de l'Atelier 3D (`js/atelier/atelier.js`) fonctionne inchangé.

## 3. Moteur C++ (`engine-cpp/`)

### Fichiers

| Fichier | Rôle |
|---|---|
| `src/value.hpp` | `Value = variant<double, string>` ; `num/truthy/compareOp` (=>, =<, dif) ; `round2` ; `RuntimeError/Break/Continue/Return` |
| `src/ast.hpp`    | Un seul `struct Stmt` + `Kind` (volontairement simple ; reflète hel.js) |
| `src/lexer.*`    | `tokenizeExpr`, `unquote`, opérateurs (incl. `dif`) |
| `src/sensors.*`  | Sondes : baselines, `readSensor` (drift), `hiddenDrift`, `formatSensor/Show` ; `x`/`y` joystick (−1000…1000, sans dérive) |
| `src/expr.*`     | Évaluateur d'expressions : descente récursive (`and/or/not`, `btwn/min/max/abs/simp/random`, `time`, `x'`, `result`) ; `TIME` sentinelle ; regex alert/approb/`dif`-nu |
| `src/commands.*` | **Étape B : LA table des commandes** — une ligne par commande : forme (regex + `fill`), vérification (`check`), action (`exec`, nullptr pour les structures), aide (forme, phrase, exemple, mots colorés). `classifyLine` lit une ligne avec la table ; `commandsJson` la donne à l'éditeur |
| `src/parser.*`   | `parseLines`, `stripComment`, `isDeviceName`, normalisation `then/else` (then branchAction / orphanThen), numérotation des `wait` par portée ; la lecture de chaque ligne est faite par `classifyLine` (table) |
| `src/analyzer.*` | **Étape B : vérification** (port de `analyze` de hel.js, mêmes messages) : tabulations, indentation, guillemets, then orphelin, commandes en double, bloc attendu ; le reste via le `check` de chaque ligne de la table |
| `src/interpreter.*` | `simulate` porté : `execBlock/execNode/execLoop/execWait/execConditional/execCall/execInterrupt` ; `NetworkBus` simplifié (inbox locale) ; pré-vol `orphanThen` ; `SIM_CYCLES=3`, `STEPS_LIMIT=500`, `CONFIRM_TICKS=20`, `WAIT_MAX_TICKS=5000` |
| `src/capi.cpp` + `godot/hel_engine.h` | **ABI C publique** : `hel_engine_version`, `hel_engine_run[_ex]`, `hel_engine_run_ex2` (manette+nominal, sur-ensemble additif), `hel_engine_check`, `hel_engine_commands`, `hel_engine_free` → JSON `{ok, outputs, lines[], events[], log[], errors[], warnings[]}` ; depuis 0.11 un programme qui a une erreur n'est pas exécuté |
| `src/json.hpp`   | Échappement JSON (sortie construite à la main, sans dépendance) |
| `cli/hel.cpp`    | `hel run|check|parse <fichier.program>`, `hel commandes [--json|--markdown]` |
| `tests/`         | `test_main.cpp` (126) + `test_noms_et_puissance.cpp` (101, étape A) + `test_verification.cpp` (611, étape B) + `fixtures/` (13 programmes du seed) |

### Décisions structurantes

1. **Un seul `Stmt`** (pas de variant d'AST) — reflète 1:1 hel.js, trivial à auditer et à livrer.
2. **Signaux** de contrôle (`Break/Continue/Return`) via exceptions — même schéma qu'en JS.
3. **`Value`** variant double/string — pas de `undefined` ; `vars` = optional<Value> (sup = nullopt).
4. **`primeScope`** optionnel sur l'état — `x'` lit le snapshot de la dernière commande (`execCall`).
5. **`pendingCheck`** — `if dif` exige un `check` immédiatement avant ; un check ne sert qu'une fois.
6. **Collecte préalable** des `create command` (`collectCommands`, récursif) comme en JS.
7. **Pré-vol orphanThen** — un « then » sans hôte invalide le programme entier (aucune ligne exécutée).
8. **`bodyOf`** = `thenBranch` ∪ `children` triés par ligne — branche réellement exécutée.
9. **Wait & interruptions** — les `if` qui suivent une `wait` sont consommés comme interruptions
   (déclenchement unique par wait) ; `wait(cond)` sans durée → borne 5000 ticks + message dim ;
   suffixes `wait(cond)+` / `wait(cond)-` réécrits en `=>` / `=<` au niveau 0.
10. **Confirm simulé** — `ok ssi ticks == null ou ticks >= 20` ; succès → `lastReceived = { from: 166.016.900|target, type message, text DONE }`.
11. **`engine` lisible comme variable** — `engine = on` reflété dans `machines` (spec S12).
12. **Déterminisme** — xorshift64* seedé (32→64 bits, fmix) ; aucune `Math.random`.
13. **Joystick `x`/`y`** — position de l'axe −1000…1000 bornée (NaN→0), capteurs
    lisibles (`ask x`) sans dérive ; `x% power <cible>(x')` met la cible à
    `nominale × |axe|/1000` et expose `x' = valeur transformée` dans la portée prime. La **nominale est fournie par appareil** (jamais définitive côté moteur) :
`ctx.nominalPower` / `ctx.defaultNominalPower` (repli simulateur documented 2000) ;
`*` comme joker ; l'hôte (jeu/Godot/tests) injecte — le moteur ne code aucune table.

### Écarts volontaires vs hel.js (documentés, pas cachés)

- ~~`analyze` non porté~~ : porté en C++ à l'étape B (29/11/2026), mêmes messages ; les écarts voulus
  sont listés et testés dans `test/verification-parite.test.mjs`.
- Pas de cadence `paceMs` moteur ; rejeu côté pont.
- `frequency(n)` sur `send` ignoré (comme hel.js en simulation).
- Événements WASM sérialisés en JSON ; nombres `x.y`/`-x` convertis en Number côté pont.
- Sondes : ordre d'appel du PRNG différent → les valeurs exactes diffèrent de hel.js
  (comportement statistique identique ; les oracles ne dépendent jamais des valeurs).

## 4. Emscripten sur cette machine (recette « download-only » validée)

`apt install emscripten` est **bloqué** (node-acorn ↔ nodejs 20). Solution employée :
déchargement `apt-get download` de `emscripten` et de ses dépendances (closure apt-cache),
dépaquetage `dpkg-deb -x` dans un scratch (hors livrable), puis :

    EM_ROOT=/home/user/.scratch/em-root          # 1,9 Go, JAMAIS dans le livrable
    cat > /home/user/.scratch/em-config <<EOF
    LLVM_ROOT = '/home/user/.scratch/em-root/usr/bin'
    BINARYEN_ROOT = '/home/user/.scratch/em-root/usr'
    NODE_JS = '/usr/bin/node'
    FROZEN_CACHE = True
    LLVM_ADD_VERSION = '19'
    CLANG_ADD_VERSION = '19'
    EOF
    # libbinaryen.so est cherché par wasm-opt ici :
    export LD_LIBRARY_PATH=$EM_ROOT/usr/lib/x86_64-linux-gnu
    # l'optimizer JS d'Emscripten exige node-acorn (extrait idem + lien) :
    #   $EM_ROOT/usr/share/emscripten/node_modules/acorn -> $EM_ROOT/usr/share/nodejs/acorn
    bash $EM_ROOT/usr/share/emscripten/emcc -v      # "Emscripten 3.1.69"

Le **livrable** (`js/bridge/wasm/hel_engine.{js,wasm}`) est régénéré par `make wasm`
et commité ; le scratch est **purgé** après build. Le module est ES6
(`MODULARIZE + EXPORT_ES6`, `EXPORT_NAME=HelEngineModule`), exporté :
`hel_engine_run[_ex]`, `hel_engine_version`, `hel_engine_free`, `malloc/free`.

## 5. Validation

| Suite | Commande | Résultat |
|---|---|---|
| JS (modèle web, suit le C++) + parse/simulate + power | `npm test` | **80/80** (59 + 12 power + 9 ponts) ; **106/106** après l'étape A (noms composés, STOP) |
| C++ natif (port des cas comportementaux) | `cd engine-cpp && make test` | **126/126** + **101/101** (`test_noms`, étape A) |
| 13 fixtures seed (parse + simulate) | `./build/hel run <fixture>` | `ok=true` partout |
| Pont WASM (node, import réel) | `npm test` (bridge.test.mjs) | `backend: 'wasm'`, événements plats OK ; axes joystick transportés via `hel_engine_run_ex2` |

## 6. Intégration Godot

Voir `engine-cpp/godot/INTEGRATION-GODOT.md` (checklist complète : GDExtension vs module
statique, SConstruct, classe exposée, mapping événements→jeu, pièges : `approb`→message
`DONE`, `CONFIRM_TICKS=20`, `WAIT_MAX_TICKS=5000`, graine rejouable, release
`template_release`).

## 7. Limites connues

- Seul `TEST`/`Atelier` empruntent le moteur C++ ; **l'analyse statique** (soulignement
  éditeur, pré-vol TEST) reste en JS — déterminante pour le comportement utilisateur tel quel.
- La GUI **n'a pas encore de contrôle manette** : `x%/y% power` est exécutable mais inerte
  côté page web tant qu'aucun appelant ne passe `ctx.joystick` au pont (axes = 0 par défaut).
  La CLI accepte `--joystick x,y [--nominal machine=w[;machine=w]...] [--default-nominal w]`.
- `wait(cond)` sans interruption peut consommer jusqu'à 5 000 ticks de simulation (rapide,
  ~ms) ; les programmes avec boucles `always` sont bornés à 3 cycles.
- `frequency(n)` ignoré (parité hel.js) ; `confirm(n<20)` échoue volontairement (parité).
- Interruptions : déclenchement unique par `wait` (parité §6).

## 8. Phase 2 — « x%/y% power » (2026-11-29)

Commande demandée (manette) : `x% power <cible>(<sortie'>)` (ex. `x% power engine(x')`).

**Sémantique (le moteur C++ fait foi ; hel.js suit) :**
- capteurs `x` / `y` −1000…1000, **sans dérive**, lisibles en `ask x` / condition ;
- `eff = nominale(cible) × |axe| / 1000` — toujours positive (pas de puissance signée) ;
- la cible reçoit `eff` : événement `machine` action `power` (valeur aplatie côté pont) ;
- `x' = eff` dans la **portée prime** (lisible ensuite comme après une commande) ;
- `cible` quelconques — tout appareil ayant une puissance nominale (`engine` n'est qu'un exemple) ;
- **nominale jamais livrée en dur** côté moteur : fournie par appareil via
  `ctx.nominalPower` (hôte) ou repli `ctx.defaultNominalPower` (2000 documenté, surchargeable) ;
  `*` joker pour « tous les appareils sans nominal explicite » ; aucun atelier ne dicte la valeur.

**Chemins supportés :** `hel.js` (évaluation navigateur) · moteur C++ natif (`make test` = 126,
CLI `--joystick`) · WASM (`make wasm`, `hel_engine_run_ex2` additive) · pont `helBridge.js`
(transmet `ctx.joystick`, `ctx.nominalPower`, `ctx.defaultNominalPower` si fournis ; repli
automatique sur `hel_engine_run_ex` si le module WASM est antérieur — axes = 0, identique).

**Hors périmètre (v1) :** aucun contrôle manette dans la GUI ; l'Atelier 3D n'a pas encore de
mapping `machine/power` → propulseur (reste du champ de phase ultérieure).
