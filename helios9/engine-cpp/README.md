# engine-cpp — moteur HEL-Lang en C++17

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.

>
> **Étape B (29/11/2026).** La vérification des programmes (l'ancien `analyze` du JS) est faite en
> C++ (`src/analyzer.cpp`), avec les mêmes messages. Toutes les commandes sont décrites UNE fois
> dans la table `src/commands.cpp` (forme, vérifications, action, aide, mots colorés) : le parseur,
> la vérification, l'interpréteur et l'éditeur la lisent. Une ligne mal écrite donne toujours une
> erreur (sorte `Kind::Bad` + message), jamais un saut silencieux ; `hel_engine_run*` vérifie avant
> d'exécuter et refuse un programme qui a une erreur. Nouveaux : `hel_engine_check`,
> `hel_engine_commands`, `hel check`, `hel commandes`. Liste lisible : `../docs/COMMANDES.md`.


Portage 1:1 du moteur JavaScript (`js/lang/hel.js` — qui était la source de vérité
sémantique) : parseur + interpréteur du langage HELIOS-9, déterministe,
sans dépendance, ~3 000 lignes.

## Contenu

    src/            ast, lexer, sensors, expr, commands (LA table des commandes), parser, analyzer (vérification),
                    interpreter, capi (ABI C), json
    cli/hel.cpp     outil `hel run|check|parse <fichier.program> …` et `hel commandes [--json|--markdown]`
    tests/          test_main.cpp (126 vérifications) + test_noms_et_puissance.cpp (101, étape A)
                    + test_verification.cpp (611, étape B) + fixtures/ (13 programmes du seed)
    godot/          hel_engine.h (ABI C publique) · godot_adapter.cpp · INTEGRATION-GODOT.md

## Build & tests natifs (g++ 14 ou clang++ ≥ 15)

    make            # CLI + tests
    make test       # 126 + 101 + 611 vérifications
    make cli
    ./build/hel run tests/fixtures/PROPULSION-1/Showcase/grand-finale.program
    ./build/hel check <fichier.program | -> [--devices "engine 2;thruster left"] [--json]
    ./build/hel parse <fichier.program>     # dump des instructions normalisées
    ./build/hel commandes                   # la table des commandes avec l'aide

## Construire le module WASM (pont navigateur de la GUI)

Le module WASM commité vit dans `../js/bridge/wasm/` et est chargé par
`js/bridge/helBridge.js`. Pour le régénérer :

1. Installer Emscripten. Sur cette machine, `apt install emscripten` est
   **bloqué** (conflit node-acorn ↔ nodejs 20) ; la recette utilisée est
   « download-only » (`apt-get download` + `dpkg-deb -x` dans un scratch),
   puis :

       EM=/chemin/vers/em-root
       export EM_CONFIG=/chemin/vers/em-config   # LLVM_ROOT / BINARYEN_ROOT / NODE_JS / FROZEN_CACHE
       export LD_LIBRARY_PATH=$EM/usr/lib/x86_64-linux-gnu   # libbinaryen.so
       EMCC="bash $EM/usr/share/emscripten/emcc" make wasm

   et fournir `acorn` aux scripts d'Emscripten (node-acorn extrait idem) via
   un lien `emscripten/node_modules/acorn`. Détails complets dans la section
   « Emscripten » de `docs/ARCHITECTURE.md`.

2. Ou un `emcc` standard (Debian `apt-get install emscripten`, macOS brew,
   officiel) : `make wasm` (EMCC=emcc par défaut).

    make wasm       # régénère js/bridge/wasm/hel_engine.{js,wasm}

## Contrat d'API pour les hôtes

Voir `godot/hel_engine.h` : `hel_engine_version`, `hel_engine_run`,
`hel_engine_run_ex` (graine 32 bits, localIp, fakeInbox U+001F/\\n), `hel_engine_run_ex2`,
`hel_engine_check` (vérification seule), `hel_engine_commands` (la table pour l'éditeur),
`hel_engine_free`. Sortie JSON de run : `{ok, outputs, lines[], events[], log[], errors[], warnings[]}`.

## Ce qui n'est PAS porté (volontairement)

- ~~**Analyse statique** (`analyze` du JS)~~ — portée en C++ à l'étape B (`src/analyzer.cpp`).
  La page web modèle utilise encore celle de `js/lang/hel.js` (plus développée).
- **Cadence paceMs / cyclePauseMs** — la simulation C++ est instantanée ;
  la GUI rejoue les lignes avec la cadence demandée (et STOP fonctionne).
- **Graine Math.random** — ici : xorshift64* déterministe (graine 32→64 bits, fmix).
  hel.js utilisait Math.random (non rejouable).
- **Cache d'analyse LRU, benchmarks** — spécifiques au JS.

## Sémantique figée par les tests

- 59 tests JS d'origine + 12 tests de la commande joystick/power + 9 tests de pont (80/80 verts)
  — depuis le 29/11, c'est le moteur C++ qui fait foi (hel.js le suit).
- 126 vérifications natives (`make test`) — mêmes cas, en C++.
- 13 fixtures du seed parsent et simulent sans erreur (`grand-finale.program`
  inclus ; événements Atelier 3D : program-start…done).

