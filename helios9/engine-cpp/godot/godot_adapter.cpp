/* godot_adapter.cpp — façade C++ minimale pour l’intégration Godot.
   ═══════════════════════════════════════════════════════════════
   Ce fichier n’utilise AUCUNE API Godot : c’est la frontière stable
   entre le moteur (engine-cpp/) et l’adaptateur GDExtension qui sera
   écrit avec godot-cpp. Deux usages :

   1) Adaptateur natif (GDExtension) : compiler ce fichier AVEC les
      sources du moteur et godot-cpp, puis exposer HelEngineAdapter
      à GDScript via la classe liée dans l’extension.
   2) CLI / tests : hel run <fichier.program> (voir cli/hel.cpp).

   Non compilé dans ce dépôt : godot-cpp n’est pas disponible hors
   ligne. Il n’appelle rien de fictif — chaque méthode mappe 1:1 sur
   l’ABI C (hel_engine.h) ou sur l’API C++ native.
   ═══════════════════════════════════════════════════════════════ */
#include "hel_engine.h"          // ABI C publique (versionnée, stable)
#include "../src/interpreter.hpp" // API C++ native (SimContext/SimResult) — option directe
#include "../src/parser.hpp"
#include <string>

/* Étape C (29/11/2026) : pour les ordinateurs du jeu (exécution continue), utiliser
   hel::Orchestrator (../src/orchestrator.hpp) directement en C++, ou les fonctions C
   hel_orch_* de hel_engine.h. HelEngineAdapter ci-dessous reste le bouton TEST. */
#include "../src/orchestrator.hpp"

namespace hel_godot {

class HelEngineAdapter {
public:
    /* Version du moteur, ex. "hel-engine 0.15.0-cpp". */
    static std::string version() { return hel_engine_version(); }

    /* Exécute un programme et renvoie le résultat JSON complet
       (lines / events / log). Voir godot/hel_engine.h pour le schéma. */
    static std::string run(const std::string& source) {
        const char* json = hel_engine_run(source.c_str());
        std::string out = json ? json : "{\"ok\":false}";
        hel_engine_free(json);
        return out;
    }

    /* Variante complète : graine 32 bits (déterminisme rejouable),
       adresse IP locale, boîte de réception simulée (entrées séparées
       par '\n', champs séparés par U+001F). */
    static std::string runEx(const std::string& source, unsigned int seed,
                             const std::string& localIp,
                             const std::string& fakeInbox) {
        const char* json = hel_engine_run_ex(source.c_str(), seed,
                                             localIp.c_str(), fakeInbox.c_str());
        std::string out = json ? json : "{\"ok\":false}";
        hel_engine_free(json);
        return out;
    }

    /* Variante native : accès aux lignes/événements typés sans JSON
       (pour une intégration profonde dans le jeu — ex : stations pilotées
       par HEL-Lang, dialogues « approb »). */
    static hel::SimResult runNative(const std::string& source,
                                    const hel::SimContext& ctx = {}) {
        hel::ParsedProgram parsed = hel::parseProgram(source);
        return hel::Simulate(parsed.program, ctx);
    }
};

} // namespace hel_godot
