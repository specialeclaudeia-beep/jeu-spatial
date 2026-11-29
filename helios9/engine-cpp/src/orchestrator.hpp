/* ═══════════════════════════════════════════════════════════
   orchestrator.hpp — le CHEF D'ORCHESTRE des ordinateurs du vaisseau (étape C, 29/11/2026)

   Un seul objet fait avancer TOUS les ordinateurs, tick après tick (60 ticks par
   seconde de jeu) : pas un fil (thread) par programme. Chaque ordinateur a son
   propre contexte (variables, appareils, écran, journal), qui vit tant qu'il tourne.

   Ce qu'on peut faire (API demandée par Gwenaël) :
     create        : donner un programme à un ordinateur (il est vérifié tout de suite)
     start         : le lancer (refusé si le programme a une erreur)
     update_inputs : donner au moteur ce que le jeu sait (joystick, sondes, touches)
     tick          : avancer tout le monde d'un tick (1/60 s)
     pause, resume : figer / reprendre un ordinateur
     stop          : l'arrêter (plus rien ne sort ensuite)
     destroy       : l'enlever
   Un ordinateur en TEST utilise le même moteur avec des appareils simulés et une
   durée bornée ; il ne touche jamais aux programmes installés.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <map>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>
#include "analyzer.hpp"
#include "executor.hpp"
#include "parser.hpp"
#include "runtime.hpp"

namespace hel {

struct ComputerSpec {
    std::string name;                 // nom de l'ordinateur (pour les messages)
    std::string localIp;              // vide → 166.016.900
    bool testMode = false;            // TEST : sondes, touches, confirmations simulées
    long long testTicks = 600;        // TEST : arrêt après ce nombre de ticks (0 = sans limite)
    uint64_t seed = 42;
    int budget = DEFAULT_BUDGET;      // instructions au plus par tick
    bool traceLines = false;          // un événement « line » par instruction (coûteux : pour l'éditeur)
    std::unordered_map<std::string, double> nominalPower;   // nominales données par le jeu (« * » = toutes)
    std::vector<std::string> devices;                       // appareils déclarés par le jeu (vérification)
    double defaultNominalPower = 2000.0;                    // TEST seulement
};

/** Ce que le jeu donne au moteur, à chaque tick si besoin. */
struct Inputs {
    double joystickX = 0.0, joystickY = 0.0;                 // stick gauche, −1000…1000
    std::unordered_map<std::string, double> sensors;         // valeurs des sondes (mode réel)
    std::vector<std::string> keysDown;                       // touches tenues (while "c" pressed)
};

enum class ComputerStatus { Created, Running, Paused, Finished, Failed, Stopped, Refused };
const char* computerStatusName(ComputerStatus s);   // « créé », « en marche »…

struct OutputLine { std::string type; std::string text; long long tick = 0; };
struct Output {
    std::vector<OutputLine> lines;
    std::vector<EngineEvent> events;
};

class Orchestrator {
public:
    Orchestrator();
    ~Orchestrator();
    Orchestrator(const Orchestrator&) = delete;
    Orchestrator& operator=(const Orchestrator&) = delete;

    /** Crée un ordinateur avec ce programme. Le programme est vérifié tout de suite
        (voir analysis()). Renvoie son numéro (toujours > 0). */
    int create(const std::string& source, const ComputerSpec& spec);
    /** Lance (ou relance depuis le début) l'ordinateur. false si le programme a une erreur
        (les lignes « Error at line … » sont alors dans sa sortie), s'il tourne déjà, ou s'il n'existe pas. */
    bool start(int id);
    /** id = 0 : pour tous les ordinateurs. */
    bool updateInputs(int id, const Inputs& inputs);
    /** Dépose un message dans la boîte de réception (le vrai réseau entre ordinateurs = étape D). */
    bool deliver(int id, const Message& message);
    /** Avance tous les ordinateurs en marche d'un tick (1/60 s), dans l'ordre de création. */
    void tick();
    bool pause(int id);
    bool resume(int id);
    bool stop(int id);
    bool destroy(int id);

    /** Ce que l'ordinateur a écrit et fait depuis le dernier appel (puis c'est vidé). */
    Output takeOutput(int id);

    bool exists(int id) const;
    ComputerStatus status(int id) const;
    const Analysis* analysis(int id) const;
    const RuntimeState* state(int id) const;   // nullptr avant start
    long long computerTicks(int id) const;     // ticks joués par cet ordinateur
    long long ticks() const;                   // ticks joués par le chef d'orchestre
    std::vector<int> ids() const;
    size_t count() const;
    /** {"id","name","status","test","ticks","steps","errors":n,"testLimit":bool} */
    std::string statusJson(int id) const;

    /** Si la sortie n'est pas lue, elle est coupée au-delà de ce nombre de lignes (mémoire). */
    static constexpr size_t MAX_PENDING_LINES = 20000;

private:
    struct Computer;
    std::map<int, std::unique_ptr<Computer>> computers_;
    int nextId_ = 1;
    long long ticks_ = 0;
    Computer* find(int id);
    const Computer* find(int id) const;
};

} // namespace hel
