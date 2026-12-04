/* ═══════════════════════════════════════════════════════════
   executor.hpp — le moteur PAS À PAS de HEL-Lang (étape C, 29/11/2026)

   Un Executor fait tourner UN programme sur UN ordinateur, tick après tick
   (60 ticks = 1 seconde de jeu). Il ne tourne jamais « d'un coup » :
     - runTick() avance d'un tick : les instructions s'exécutent jusqu'à ce
       que le programme attende (wait, confirm, cadence d'une boucle…) ou que
       le budget d'instructions du tick soit épuisé ; il reprend au tick
       suivant exactement là où il s'était arrêté ;
     - always repeat tourne vraiment sans fin (un tour par tick, ou un tour
       tous les n ticks avec frequency (n)) ;
     - wait attend vraiment (aucune limite de 5000 ticks).
   Tout l'état (où on en est, quelles boucles, quelles attentes) est rangé
   dans des piles explicites : aucune exception C++, aucun fil (thread).
   Les actions des commandes simples sont celles de la table des commandes
   (commands.cpp, champ « exec »), réutilisées telles quelles.

   Le chef d'orchestre (orchestrator.hpp) fait avancer plusieurs ordinateurs
   ensemble. Le TEST (interpreter.hpp, Simulate) utilise ce même moteur, en
   mode TEST, pendant une durée bornée.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <memory>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>
#include "runtime.hpp"
#include "parser.hpp"

namespace hel {

constexpr int TICKS_PER_SECOND = 60;          // Gwenaël, 29/11 : 60 ticks par seconde
constexpr int DEFAULT_BUDGET = 1000;          // instructions au plus par tick et par ordinateur
constexpr long long TEST_CONFIRM_TICKS = 20;  // TEST seulement : la confirmation simulée arrive après 20 ticks
constexpr int TEST_KEY_PRESS_TICKS = 4;       // TEST seulement : une touche simulée reste tenue 4 ticks
constexpr size_t MAX_INBOX = 1000;            // boîte de réception : au-delà, les plus anciens messages partent (étape D)

struct ExecConfig {
    bool testMode = true;          // TEST : sondes, touches et confirmations simulées ; sinon tout vient du jeu
    std::string localIp;           // vide → 166.016.900
    uint64_t seed = 42;
    int budget = DEFAULT_BUDGET;   // instructions au plus par tick
    bool traceLines = false;       // un événement « line » pour chaque instruction (TEST : oui)
    bool keepEvents = true;        // étape G : faux = les événements ne sont pas fabriqués (le jeu ne lit que les lignes)
    std::unordered_map<std::string, double> nominalPower;   // nominales données par le jeu (« * » = toutes)
    double defaultNominalPower = 2000.0;                    // TEST seulement
    /* Table des appareils (étape D) : avec exactDevices, seuls « devices » (et les noms de
       nominalPower) existent ; sinon, la liste de démonstration d'Arena (TEST sans jeu). */
    std::vector<std::string> devices;
    bool exactDevices = false;
    std::unordered_map<std::string, double> sensors;   // 0.17 : capteurs du jeu (nom → valeur de départ)
    std::vector<Message> inbox;    // messages déjà arrivés
    double joystickX = 0.0, joystickY = 0.0;
};

enum class ExecStatus { Ready, Running, Finished, Failed };

class Executor {
public:
    /** Le programme doit vivre plus longtemps que l'Executor (il n'est pas copié). */
    Executor(const Program& program, const ExecConfig& cfg);
    ~Executor();
    Executor(const Executor&) = delete;
    Executor& operator=(const Executor&) = delete;

    /** Prépare l'exécution : lit tous les calculs une fois, range les commandes personnalisées,
        refuse un « then » sans hôte. Ne consomme aucun tick. */
    void begin();
    /** Avance d'un tick. */
    void runTick();

    ExecStatus status() const;
    long long tick() const;            // ticks déjà joués par cet ordinateur
    size_t frameCount() const;         // profondeur des piles (tests)
    RuntimeState& state();
    const RuntimeState& state() const;

    /* Entrées venues du jeu (mode réel). */
    void setJoystick(double x, double y);
    void setSensor(const std::string& name, double value);
    void setKeysDown(const std::vector<std::string>& keys);
    void deliver(const Message& message);

    /* Réseau (étape D), appelé par le chef d'orchestre après chaque tick. */
    /** Les messages envoyés depuis le dernier appel (puis la liste est vidée). */
    std::vector<OutMessage> takeOutbox();
    /** La demande approb n° id est partie au tour de réseau « round » ; delivered = au moins un
        destinataire l'a reçue. Une confirmation doit arriver à un tour plus tard que « round ». */
    void markApprobSent(int approbId, long long round, bool delivered);

    /** Arrête l'exécution en la marquant finie (durée de TEST atteinte, par exemple). */
    void endNow();

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

} // namespace hel
