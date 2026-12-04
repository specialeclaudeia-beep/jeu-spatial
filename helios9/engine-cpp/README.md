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
>
> **Étape C (29/11/2026).** Le moteur tourne **pas à pas** (`src/executor.cpp`) : 60 ticks par seconde
> de jeu, piles explicites (blocs, boucles, attentes, confirmations, appels), calculs lus une seule fois
> au démarrage (`src/exprtree.hpp`), **aucune exception C++** (le moteur compile avec `-fno-exceptions`,
> vérifié par `make test`), un budget de 1000 instructions par tick et par ordinateur. `always repeat`
> tourne vraiment sans fin, `wait` attend vraiment. Le **chef d'orchestre** (`src/orchestrator.cpp`) fait
> avancer tous les ordinateurs ensemble : create / start / update_inputs / tick / pause / resume / stop /
> destroy, chacun son contexte. Mode réel : sondes, joystick, touches et nominales viennent du jeu (une
> valeur absente = erreur, rien d'inventé). Le TEST (`Simulate`, `hel_engine_run*`) utilise le même moteur
> en mode TEST, borné à 600 ticks (10 s de jeu) par défaut. Nouveaux : `hel_engine_run_ex3`, `hel_orch_*`,
> `hel run --ticks N`, `hel orchestre`. Version `hel-engine 0.12.0-cpp`.
>
> **Étape D (29/11/2026).** **Table des appareils du jeu** : en mode réel (et en TEST si on le demande,
> `exactDevices`), seuls les appareils donnés par le jeu existent ; un appareil hors table est une erreur
> de vérification (`start`, `stop`, `= start (…)`, `put`, `x%/y% power`). La liste d'Arena (`MACHINES`)
> ne sert plus qu'au TEST sans table. **Réseau** (`src/network.cpp`) : après chaque tick, le chef
> d'orchestre remet les envois (`RuntimeState::outbox`) aux ordinateurs visés (même IP, ou tous pour une
> diffusion), lus au tick suivant ; jamais à soi-même ; TEST et vrai réseau séparés ; destinataire
> injoignable = erreur chez l'expéditeur, qui continue ; boîte de réception bornée (1000).
> **`confirm`** attend une vraie réponse de l'ordinateur visé (`Executor::markApprobSent`, rien
> d'automatique hors TEST). Un bloc indenté sous `confirm` est refusé. **UPLOAD** (`src/installer.cpp`) :
> machines (`addMachine`), versions, local/partagé, hors ligne, programme vérifié sur chaque machine.
> Nouveaux : `hel_engine_check_ex`, `hel_orch_create_ex`, `hel_orch_set_online`, `hel_orch_devices`,
> `hel_orch_add_machine`, `hel_orch_remove_machine`, `hel_orch_set_machine_online`, `hel_orch_upload`,
> `hel_orch_installed`, `hel_orch_installations` ; `hel check --appareils`, `hel orchestre --ip --appareils`.
> Version `hel-engine 0.13.0-cpp`.

> **Étape E (29/11/2026) : branché dans le jeu.** Les sources de `src/` sont compilées DANS l'extension
> « lumiere » du jeu (`labo-lumiere/cpp/SConstruct` les ajoute ; pas de deuxième extension). La classe
> Godot `Helios9` (`labo-lumiere/cpp/src/helios9.h/.cpp`) enveloppe le chef d'orchestre ; le jeu s'en sert
> dans `scripts/helios9/ordinateurs_bord.gd`. Nouveau : `Orchestrator::programDevices(id)` /
> `hel_orch_program_devices` = les appareils que le programme commande (dans l'ordre du texte, sans
> doublon ; en mode réel, seulement ceux de la table) : le jeu les sort de sa répartition automatique des
> poussées. Tests : `tests/test_branchement.cpp` (42). Version `hel-engine 0.14.0-cpp`.
>
> **Étape G (29/11/2026) : mesures, et le pire cas rendu 5 fois moins cher.** `hel mesure` mesure le temps d'un
> tick avec 1, 10, 50 et 100 ordinateurs (programmes de `scripts/helios9/mesures/` à la racine du dépôt ; options
> `--ordinateurs`, `--ticks`, `--repetitions`, `--evenements`, `--seulement`, `--markdown` ; `make mesure`). Le
> pire cas (100 ordinateurs qui calculent sans jamais attendre) passait de 25,6 ms à environ 5 ms par tick :
> - **les événements qu'on peut couper** : `ExecConfig::keepEvents`, `Orchestrator::setEventsKept(false)` (classe
>   Godot : `set_events_kept`) ; ils ne sont alors même pas fabriqués (le jeu ne lit que les lignes et l'état des
>   appareils). Par défaut ils sont gardés (TEST, éditeur, outils) ; `hel orchestre --sans-evenements`.
> - **des calculs plus rapides** (`src/expr.cpp`) : nombres, variables, comparaisons et `+ − × ÷ %` lus sans
>   détour ; `numberToText` avec `snprintf` (même texte que `ostream`) ; les données d'un événement dans un petit
>   tableau (`EventData`) au lieu d'une table.
> - **mêmes résultats** : 299 programmes × 4 façons de les lancer (1 196 sorties) comparés au moteur d'avant :
>   0 différence. Tests : `tests/test_mesures.cpp` (60). La version est écrite UNE fois, dans `src/version.hpp`.
>   Le budget reste 1000 instructions par tick. Version `hel-engine 0.17.0-cpp` (0.17 : capteurs de l'atelier lisibles par ask).


Portage 1:1 du moteur JavaScript (`js/lang/hel.js` — qui était la source de vérité
sémantique) : parseur + interpréteur du langage HELIOS-9, déterministe,
sans dépendance, ~3 000 lignes.

## Contenu

    src/            ast, lexer, sensors, expr + exprtree (calculs précompilés), commands (LA table des commandes),
                    parser, analyzer (vérification), executor (moteur pas à pas), orchestrator (chef d'orchestre),
                    network (le réseau, étape D), installer (machines et UPLOAD, étape D),
                    interpreter (le TEST, borné), capi (ABI C), json
    cli/hel.cpp     outil `hel run|check|parse <fichier.program> …`, `hel orchestre a.program b.program …`
                    et `hel commandes [--json|--markdown]`
    tests/          test_main.cpp (126 vérifications) + test_noms_et_puissance.cpp (101, étape A)
                    + test_verification.cpp (611, étape B) + test_pas_a_pas.cpp (98, étape C)
                    + test_reseau.cpp (234, étape D) + test_branchement.cpp (42, étape E)
                    + fixtures/ (13 programmes du seed)
    godot/          hel_engine.h (ABI C publique) · godot_adapter.cpp · INTEGRATION-GODOT.md

## Build & tests natifs (g++ 14 ou clang++ ≥ 15)

    make            # CLI + tests
    make test       # 126 + 101 + 611 + 98 + 234 vérifications, et le moteur compilé sans exceptions
    make cli
    ./build/hel run tests/fixtures/PROPULSION-1/Showcase/grand-finale.program [--ticks 600] [--budget 1000]
    ./build/hel orchestre a.program b.program [--test] [--ticks 600] [--joystick 500,0]
                    [--nominal "engine 2=4000"] [--appareils "alarm"] [--ip "166.016.001,166.016.002"]
                    [--sensors "temp=650"] [--keys "c"] [--quiet] [--mesure]
    ./build/hel check <fichier.program | -> [--devices "engine 2;thruster left"] [--appareils "engine 2"] [--json]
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
`hel_engine_run_ex3` (durée du TEST en ticks), `hel_engine_free`. Sortie JSON de run :
`{ok, outputs, ticks, testLimit, lines[{type,text,tick}], events[{…,tick}], log[], errors[], warnings[]}`.
Chef d'orchestre (étape C) : `hel_orch_new / free / create / start / update_inputs / deliver / tick /
pause / resume / stop / destroy / output / status` (numéros entiers, un seul fil, voir l'en-tête).

## Ce qui n'est PAS porté (volontairement)

- ~~**Analyse statique** (`analyze` du JS)~~ — portée en C++ à l'étape B (`src/analyzer.cpp`).
  La page web modèle utilise encore celle de `js/lang/hel.js` (plus développée).
- **Cadence paceMs / cyclePauseMs** — le TEST C++ calcule ses 600 ticks d'un coup (chaque ligne porte
  son tick) ; la GUI web rejoue les lignes avec la cadence demandée (et STOP fonctionne). Dans le jeu,
  le chef d'orchestre avance d'un tick à chaque appel de `tick()` (étape C).
- **Graine Math.random** — ici : xorshift64* déterministe (graine 32→64 bits, fmix).
  hel.js utilisait Math.random (non rejouable).
- **Cache d'analyse LRU, benchmarks** — spécifiques au JS.

## Sémantique figée par les tests

- 59 tests JS d'origine + 12 tests de la commande joystick/power + 9 tests de pont (80/80 verts)
  — depuis le 29/11, c'est le moteur C++ qui fait foi (hel.js le suit).
- 126 vérifications natives (`make test`) — mêmes cas, en C++.
- 13 fixtures du seed parsent et simulent sans erreur (`grand-finale.program`
  inclus ; événements Atelier 3D : program-start…done).

