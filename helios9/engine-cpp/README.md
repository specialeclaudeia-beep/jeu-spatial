# engine-cpp — moteur HEL-Lang en C++17

Portage 1:1 du moteur JavaScript (`js/lang/hel.js`, la source de vérité
sémantique) : parseur + interpréteur du langage HELIOS-9, déterministe,
sans dépendance, ~3 000 lignes.

## Contenu

    src/            ast, lexer, sensors, expr, parser, interpreter, capi (ABI C), json
    cli/hel.cpp     outil `hel run|parse <fichier.program> [--seed N] [--events] [--joystick x,y] [--nominal k=v[;k=v]] [--default-nominal watts]`
    tests/          test_main.cpp (126 vérifications) + fixtures/ (13 programmes du seed)
    godot/          hel_engine.h (ABI C publique) · godot_adapter.cpp · INTEGRATION-GODOT.md

## Build & tests natifs (g++ 14 ou clang++ ≥ 15)

    make            # CLI + tests
    make test       # 126 vérifications (le port des cas comportementaux du JS)
    make cli
    ./build/hel run tests/fixtures/PROPULSION-1/Showcase/grand-finale.program
    ./build/hel parse <fichier.program>     # dump des instructions normalisées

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
`hel_engine_run_ex` (graine 32 bits, localIp, fakeInbox U+001F/\\n),
`hel_engine_free`. Sortie JSON unique : `{ok, outputs, lines[], events[], log[]}`.

## Ce qui n'est PAS porté (volontairement)

- **Analyse statique** (`analyze` du JS) — reste dans `js/lang/hel.js` ;
  la GUI s'en sert via le pont pour la surbrillance et l'Atelier.
- **Cadence paceMs / cyclePauseMs** — la simulation C++ est instantanée ;
  la GUI rejoue les lignes avec la cadence demandée (et STOP fonctionne).
- **Graine Math.random** — ici : xorshift64* déterministe (graine 32→64 bits, fmix).
  hel.js utilisait Math.random (non rejouable).
- **Cache d'analyse LRU, benchmarks** — spécifiques au JS.

## Sémantique figée par les tests

- 59 tests JS d'origine + 12 tests de la commande joystick/power + 9 tests de pont (80/80 verts)
  — hel.js reste l'oracle comportemental.
- 126 vérifications natives (`make test`) — mêmes cas, en C++.
- 13 fixtures du seed parsent et simulent sans erreur (`grand-finale.program`
  inclus ; événements Atelier 3D : program-start…done).

