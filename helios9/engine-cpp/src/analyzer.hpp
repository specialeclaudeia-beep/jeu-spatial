/* ═══════════════════════════════════════════════════════════
   analyzer.hpp — vérification d'un programme HEL-Lang, en C++ (étape B, 29/11/2026)

   Port de analyze() de l'ancien éditeur web (js/lang/hel.js), avec les mêmes
   messages. Les vérifications propres à chaque commande sont dans la table des
   commandes (commands.cpp, champ « check ») ; ce fichier fait le reste :
   tabulations, indentation, guillemets, « then » sans hôte, commandes
   personnalisées déclarées deux fois, bloc attendu sous une boucle ou un if.

   Deux listes en sortie :
     - errors   : le programme ne peut pas tourner (« Error at line N: … ») ;
     - warnings : il tourne, mais quelque chose est suspect.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <string>
#include <vector>
#include <unordered_map>
#include <unordered_set>
#include "parser.hpp"
#include "sensors.hpp"

namespace hel {

struct Diagnostic {
    int line = 0;
    std::string msg;
};

/** Ce que l'hôte (le jeu, ou un test) sait de l'ordinateur qui va exécuter le programme. */
struct AnalyzeContext {
    /** Appareils déclarés par l'hôte (noms de l'atelier, comme « engine 2 »), en plus de la liste de base. */
    std::vector<std::string> devices;
    /** Étape D : vrai = « devices » est LA table des appareils donnée par le jeu. La liste de
        démonstration d'Arena (engine, cooler…) n'existe pas, et un appareil hors table est une
        erreur pour start, stop, = start (…), put et x%/y% power. Toujours vrai en mode réel. */
    bool exactDevices = false;
    /** Vrai si l'hôte donne la liste des appareils installés sur cet ordinateur. */
    bool hasInstalled = false;
    std::vector<std::string> installed;
    std::string computerName;
    /** 0.17 (04/12/2026) : les capteurs posés dans l'atelier (nom → valeur au hangar). Ce sont des sondes
        comme temp ou o2 : « ask radar1 » les lit. */
    std::unordered_map<std::string, double> sensors;
};

struct Analysis {
    std::vector<Diagnostic> errors;
    std::vector<Diagnostic> warnings;
    bool ok() const { return errors.empty(); }
};

/** Cadre ouvert pendant la lecture (boucle, condition, commande personnalisée…). */
enum class FrameKind { Always, Repeat, While, If, ElseIf, Else, Command, Confirm };
struct Frame { int indent = 0; FrameKind kind = FrameKind::Always; };

/** État de la vérification, donné aux fonctions « check » de la table des commandes. */
struct CheckCtx {
    const AnalyzeContext& ctx;
    Analysis& out;
    std::vector<std::string> knownMachines;                 // dans l'ordre d'affichage
    std::unordered_set<std::string> knownMachineSet;
    std::unordered_set<std::string> defined;                // variables et sondes déjà connues
    std::unordered_map<std::string, std::vector<std::string>> commandDefs;   // create command → paramètres
    std::vector<Frame> frames;
    bool pendingCheck = false;                              // un « check » vient juste d'être lu

    CheckCtx(const AnalyzeContext& c, Analysis& o) : ctx(c), out(o) {}
    void error(int line, std::string msg) { out.errors.push_back({ line, std::move(msg) }); }
    void warn(int line, std::string msg)  { out.warnings.push_back({ line, std::move(msg) }); }
    /** Une sonde lisible : celles de base (temp, o2, x, y…) ou un capteur donné par le jeu. */
    bool sensor(const std::string& name) const { return isSensorName(name) || ctx.sensors.count(name) != 0; }
    bool insideLoop() const;
    bool insideCommand() const;
    /** Vérifie une expression : caractères invalides, variables inconnues, parenthèses. */
    void checkExpr(const std::string& expr, int line);
    /** Vérifie une condition (« alert from <ip> » et « message approb … » sont acceptés tels quels). */
    void checkCond(const std::string& cond, int line);
};

Analysis analyze(const ParsedProgram& parsed, const AnalyzeContext& ctx = {});
Analysis analyzeSource(const std::string& source, const AnalyzeContext& ctx = {});

/** Diagnostics en JSON : {"ok":…,"errors":[{"line":…,"message":…}],"warnings":[…]} */
std::string analysisJson(const Analysis& a);
/** Les deux listes, sans accolades : "errors":[…],"warnings":[…] (pour les sorties du moteur). */
std::string analysisJsonFields(const Analysis& a);

} // namespace hel
