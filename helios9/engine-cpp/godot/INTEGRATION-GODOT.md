# HELIOS-9 — Intégrer le moteur HEL-Lang dans Godot

> **Mise à jour du 29/11/2026 (étape A, dans le dépôt du jeu) — à lire d'abord.**
> Le projet HELIOS-9 est rangé dans `helios9/` du dépôt du jeu. Règle de Gwenaël : **le moteur C++ (`engine-cpp/`) est la
> seule source de vérité** du langage HEL-Lang. `js/lang/hel.js` n'est plus « l'oracle » : c'est
> l'ancien moteur JS du modèle web, gardé d'accord avec le C++ tant qu'il existe. Le site web reste un
> modèle (disposition, couleurs) et n'est plus développé ; plus de travail WASM (le module commis
> date du 28/11 et ne connaît pas les noms composés — le pont le dit). Résumé : `helios9/LISEZMOI.md`.


> **Étape C (29/11/2026).** Pour le jeu, utiliser le **chef d'orchestre** (`src/orchestrator.hpp`, ou
> les fonctions C `hel_orch_*` de `hel_engine.h`) : les ordinateurs tournent en continu, le jeu appelle
> `tick()` 60 fois par seconde de jeu et donne ses entrées (`update_inputs` : stick gauche → joystick x/y,
> valeurs des sondes, touches tenues). Il lit ensuite la sortie de chaque ordinateur (lignes et événements
> « machine » : la puissance demandée pour chaque propulseur nommé). Le moteur compile sans exceptions
> C++ (comme godot-cpp par défaut). `hel_engine_run*` reste le bouton TEST (même moteur, durée bornée).
> Le branchement réel dans l'extension « lumiere » est l'étape E (pas de deuxième extension).

> **Étape D (29/11/2026) — ce que le jeu doit donner et lire.**
> - **La table des appareils de chaque ordinateur** : `nominalSpec` = `"haut gauche=6000;moteur central=200000;alarm"`
>   (nom de l'atelier, nominale = poussée max en N ; un nom sans `=` = appareil sans nominale). En mode réel,
>   rien d'autre n'existe. Pour l'éditeur (TEST avec les vrais appareils) : `hel_orch_create_ex(…, exactDevices=1)`
>   et `hel_engine_check_ex(source, table, 1, nom)`.
> - **L'état des appareils à appliquer** : `hel_orch_devices(orch, id)` → `{"devices":[{"name","state","power","nominal"}]}`
>   (ou les événements « machine » de `hel_orch_output`).
> - **Le réseau** marche tout seul pendant `hel_orch_tick` : chaque ordinateur a une adresse (`localIp`) ; le jeu dit
>   seulement qui est joignable (`hel_orch_set_online`, ou `hel_orch_set_machine_online`).
> - **UPLOAD** (bouton de l'éditeur, étape F) : décrire chaque machine une fois (`hel_orch_add_machine` : nom, adresse,
>   table des appareils), puis `hel_orch_upload(orch, fichier, source, partagé, machine)` ; le rapport (lignes à
>   afficher, version, machines mises à jour / ignorées) revient en JSON. `hel_orch_installed` donne l'ordinateur qui
>   fait tourner un fichier sur une machine ; `hel_orch_installations` donne tout (pour la sauvegarde de partie).

> **Étape E (29/11/2026) — FAIT : le moteur est dans le jeu.**
> - Les sources `src/*.cpp` (avec `capi.cpp`, sans `cli/` ni `tests/`) sont compilées dans l'extension « lumiere »
>   (`labo-lumiere/cpp/SConstruct`, objets rangés dans `cpp/obj/helios9/`). Une seule bibliothèque, mêmes commandes
>   de compilation que la lumière (`labo-lumiere/CLAUDE.md`).
> - Classe Godot **`Helios9`** (`labo-lumiere/cpp/src/helios9.h`) : `version`, `check`, `commands_json`, `create`,
>   `start`, `update_inputs`, `deliver`, `tick`, `pause`, `resume`, `stop`, `destroy`, `set_online`, `take_output`
>   (avec `hidden_types`), `devices`, `program_devices`, `device_states` (léger, à chaque tick), `status`,
>   `add_machine`, `upload`, `installed_computer`, `installed_version`, `installations`…
> - Côté jeu : `scripts/helios9/ordinateurs_bord.gd` (l'ordinateur de bord, ses appareils = les propulseurs, F6),
>   `vaisseau_physique.piloter_par_programme(ids)` + `helios_niveaux` (un propulseur nommé par un programme sort
>   de la répartition automatique). Tests : `scripts/tests_physique.gd` (`_tests_helios9`, 14 tests).
> - L'adaptateur `godot/godot_adapter.cpp` (`HelEngineAdapter`) reste un exemple : il n'est PAS compilé dans le jeu.

> **Étape F (29/11/2026) — FAIT : l'éditeur est un écran Godot** (`scenes/helios9.tscn`, `scripts/helios9/ecran_helios9.gd`).
> - Vérification en direct : `check(source, appareils, exact=true, "ordinateur de bord")` 0,35 s après la dernière touche.
> - Coloration : les mots viennent de `commands_json()` (`words`, premier mot de `syntax`, `keywords`, `sensors`).
> - TEST : une 2e instance `Helios9` (jamais le vrai ordinateur), `create(source, {test: true, test_ticks: 600,
>   devices, nominal, exact_devices: true})`, `tick` en temps réel, `take_output(id, true, [])` (événement `done`).
> - UPLOAD / RUN / STOP : `upload(fichier, source, false, machine)`, `start(id)`, `stop(id)` sur l'ordinateur de bord
>   du jeu (`ordinateurs_bord.gd` : `installer`, `relancer`, `arreter_fichier`). Aucun changement dans le C++.

> **Étape G (29/11/2026) — FAIT : mesures** (`hel mesure` dans le cloud, `scenes/mesure_helios9.tscn` sur le PC).
> - Le jeu coupe les événements : `set_events_kept(false)` juste après `ClassDB.instantiate("Helios9")`
>   (`ordinateurs_bord.gd`) ; il ne lit que `take_output(id, false, hidden)` et `device_states(id, noms)`.
> - L'écran HELIOS-9 garde les événements (2e instance, TEST) mais ne convertit que le bilan :
>   `take_output(id, true, [], ["done"])` (4e argument `event_types` : les autres sont jetés sans être convertis).
> - Version `hel-engine 0.17.0-cpp` (0.17 : capteurs de l'atelier lisibles par ask) (écrite une seule fois dans `src/version.hpp`).

Ce document est la **checklist d'intégration** entre le moteur C++ de `engine-cpp/`
et un jeu Godot 4 (GDExtension). Rien n'est inventé : le code d'appel réel est
dans `godot/godot_adapter.cpp` ; `godot/hel_engine.h` est l'ABI C publique.

## Ce qui est livré (vérifié)

| Élément | État |
|---|---|
| Moteur HEL-Lang en C++17 (parseur + interpréteur) | ✅ compilé, 126 + 101 vérifications natives vertes (`make test`, 29/11) |
| CLI (`hel run fichier.program`) | ✅ |
| Module WASM pour navigateur (Emscripten) | ✅ généré, chargé par la GUI (`js/bridge/helBridge.js`) |
| ABI C `hel_engine_version / run / run_ex / run_ex2 / free` | ✅ testée (native + WASM via ccall) |
| Façade `HelEngineAdapter` (`godot_adapter.cpp`) | ⚠️ code réel, non compilé ici (godot-cpp absent hors ligne) |
| Analyse statique (`analyze`) | ✅ portée en C++ à l'étape B (`src/analyzer.cpp`, `hel_engine_check`) |
| Exécution continue + chef d'orchestre (`hel_orch_*`) | ✅ étape C, 98 vérifications (`tests/test_pas_a_pas.cpp`) |
| Appareils du jeu, réseau, confirm, UPLOAD | ✅ étape D, 234 vérifications (`tests/test_reseau.cpp`) |
| GDExtension compilée | ❌ à écrire avec godot-cpp (étapes ci-dessous) |

## 1. Choisir la voie d'intégration

### Voie A — GDExtension (recommandée, Godot 4.2+)
Le moteur reste un module natif ; GDScript/C# consomme les résultats.

### Voie B — Module statique dans le binaire Godot
Compiler directement les sources `engine-cpp/src/*.cpp` (+ `godot/godot_adapter.cpp`)
dans Godot (module SCons `modules/helios9/`). Aucun chargement dynamique.
Plus simple pour un jeu solo, pas distribuable séparément.

## 2. Voie A — étapes concrètes

1. **Installer Godot 4.2+** et **godot-cpp** (clone + `scons`).
2. Créer `gdnative/` dans votre projet avec un `SConstruct` qui compile :
   - `engine-cpp/src/*.cpp` (ast, lexer, sensors, expr, commands, parser, analyzer, executor,
     orchestrator, network, installer, interpreter, capi)
   - `godot/godot_adapter.cpp`
   - votre classe `HelEngineExtension : public GDExtension`
3. Classe d'exposition minimale (brouillon réellement compilable avec godot-cpp) :
   ```cpp
   #include <godot_cpp/classes/ref.hpp>
   #include <godot_cpp/variant/utility_functions.hpp>
   #include "godot_adapter.cpp"

   class HelEngine : public godot::RefCounted {
       GDCLASS(HelEngine, godot::RefCounted)
   public:
       static godot::String version() {
           return godot::String::utf8(hel_godot::HelEngineAdapter::version().c_str());
       }
       static godot::String run_program(const godot::String& source) {
           return godot::String::utf8(
               hel_godot::HelEngineAdapter::run(std::string(source.utf8().get_data())).c_str());
       }
   protected:
       static void _bind_methods() {
           ClassDB::bind_static_method("HelEngine", D_METHOD("version"), &HelEngine::version);
           ClassDB::bind_static_method("HelEngine", D_METHOD("run_program", "source"),
                                       &HelEngine::run_program);
       }
   };
   ```
4. `extension_api.json` + `.gdextension` déclarés ; libextension compilée pour
   chaque cible (`target=template_debug|template_release`, plateformes desktop).
5. Côté GDScript :
   ```gdscript
   var json = JSON.parse_string(HelEngine.run_program(code_text))
   for line in json.lines: print(line.type, ": ", line.text)
   for evt in json.events: _dispatch_event(evt)
   ```

## 3. Mapper les événements du moteur vers le jeu

| `evt.type` | `evt.data` | Usage possible dans le jeu |
|---|---|---|
| `machine` | `machine`, `action` (start/stop/put), `value?` | faire vivre les stations (portes, alarmes, réacteur) |
| `ask` | `name`, `value` | SONDEs : afficher O2/fuel/temp… |
| `show` | `text`, `value` | console du terminal HELIOS-9 |
| `send` | `message`, `to`, `messageType` | bus réseau : pont `send` → réseau multijoueur |
| `recv` | `message`, `from`, `messageType` | messages entrants (fakeInbox côté jeu) |
| `approb` (event `send` type `message` `approb …`) | `message` | panneau « demande d'autorisation » dans le jeu |
| `confirm` | `action`, `ok` | réponse du jeu à l'approb (délai `CONFIRM_TICKS=20`) |
| `log` | `text` | journal de bord du capitaine |
| `error` / `warn` | `detail` | HUD d'erreur, cesser l'exécution |
| `wait` | `ticks` | synchroniser l'animation avec l'exécution |
| `done` | `ok`, `outputs`, `aborted` | fin de programme → feedback UI |

`approb` réel : la demande part comme un `message` préfixé `approb ` ; le jeu
doit répondre comme un message `DONE` (ou rien → `confirm(n)` avec `n < 20`
échoue volontairement). Sémantique complète : le moteur C++ (qui fait foi depuis le 29/11 ; `js/lang/hel.js` le suit) et
`engine-cpp/src/interpreter.cpp` (port 1:1).

## 4. Checklist de validation dans Godot

- [ ] `HelEngine.version()` renvoie `hel-engine 0.9.0-cpp`
- [ ] Les 13 fixtures (`engine-cpp/tests/fixtures/**/*.program`) s'exécutent :
      `hel run <fixture>` (CLI) doit afficher `ok=true`
- [ ] Un programme d'exemple avec `machine` commute bien l'état de la station
- [ ] `approb` → panneau ; réponse → `confirm` OK ; silence → branche `else`
- [ ] `clear screen` ne doit pas quitter le jeu (interception côté adaptateur)
- [ ] Graine fixée (`run_ex`, seed≠0) → même sortie bit-à-bit entre deux lancements
- [ ] Manette (phase 2) : axes joystick transmis via `run_ex2` (sur-ensemble additif) — jamais via `run_ex`
- [ ] Release : compiler en `template_release`, vérifier l'absence de `stdout` bloquant

## 5. Limites connues (honnêtes)

- Pas d'analyse statique côté C++ (`js/lang/hel.js#analyze` seulement).
  Le jeu doit valider les programmes **avant** soumission (ex. via la GUI web
  ou un futur port de `analyze`).
- Pas de cadence temps réel : le moteur est instantané ; le rythme est à
  gérer côté jeu (rejeu d'événements, comme `js/atelier/atelier.js`).
- Sondes déterministes par graine ; `Math.random` n'existe pas. Choisissez
  `seed` par partie (sauvegarde) pour une simulation rejouable.
- Interruptions `wait` : borne de sécurité `WAIT_MAX_TICKS = 5000` ticks.
- `frequency(n)` sur `send` est **ignoré** (comme dans la simulation TEST JS).

## 6. Rappels de build local (déjà validés sur cette machine)

```bash
cd engine-cpp && make        # CLI + tests natifs (sans Godot)
make test                    # 126 + 101 vérifications
make wasm                    # module navigateur (Emscripten requis hors dépôt)
./build/hel run tests/fixtures/PROPULSION-1/Showcase/grand-finale.program
```
