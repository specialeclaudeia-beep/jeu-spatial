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

   Étape D (29/11/2026) :
     - LA TABLE DES APPAREILS vient du jeu (noms de l'atelier, nominale = poussée max en N).
       En mode réel, un appareil hors table n'existe pas (erreur de vérification).
     - LE RÉSEAU : après chaque tick, le chef d'orchestre remet les messages envoyés (send,
       message, alert, respond, reply, approb) à leurs destinataires ; ils les lisent au tick
       suivant. Les ordinateurs en TEST forment un réseau à part (jamais mêlé au vrai).
       confirm attend une vraie réponse : rien n'est confirmé tout seul.
     - UPLOAD : le jeu décrit ses machines (addMachine) ; upload installe un programme avec un
       numéro de version (port de l'outil UPLOAD de la page web d'Arena, sans ses faux délais).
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
    /* Étape D : vrai = devices + nominalPower forment LA table du jeu (rien d'autre n'existe).
       Le mode réel l'est toujours ; en TEST, l'éditeur le demande pour tester avec les vrais appareils. */
    bool exactDevices = false;
    std::unordered_map<std::string, double> sensors;        // 0.17 : capteurs du jeu (nom → valeur au hangar)
};

struct OutputLine { std::string type; std::string text; long long tick = 0; };
struct Output {
    std::vector<OutputLine> lines;
    std::vector<EngineEvent> events;
};

/** Une machine (un ordinateur du vaisseau) telle que le jeu la décrit, pour UPLOAD (étape D). */
struct MachineSpec {
    std::string name;                                      // nom donné dans l'atelier
    std::string ip;                                        // son adresse sur le réseau
    std::vector<std::string> devices;                      // SES appareils (table du jeu)
    std::unordered_map<std::string, double> nominalPower;  // leurs nominales (N)
    std::unordered_map<std::string, double> sensors;       // 0.17 : SES capteurs (nom → valeur au hangar)
    int budget = DEFAULT_BUDGET;
    uint64_t seed = 42;
};

/** UPLOAD d'un fichier programme. */
struct UploadRequest {
    std::string file;       // nom du fichier, ex. « main.program »
    std::string source;     // le programme
    bool shared = false;    // partagé (plusieurs machines) ; sinon local à « owner »
    int owner = 0;          // programme local : numéro de sa machine
};

struct UploadReport {
    bool ok = false;
    int version = 0;                    // version installée (0 : refusé)
    std::vector<OutputLine> lines;      // ce que le terminal de l'éditeur affiche
    std::vector<int> updated;           // machines mises à jour
    std::vector<int> skipped;           // machines hors ligne (elles gardent leur version)
    std::vector<int> computers;         // ordinateurs (programmes) qui font tourner la nouvelle version
};

/** Ce que le jeu donne au moteur, à chaque tick si besoin. */
struct Inputs {
    double joystickX = 0.0, joystickY = 0.0;                 // stick gauche, −1000…1000
    std::unordered_map<std::string, double> sensors;         // valeurs des sondes (mode réel)
    std::vector<std::string> keysDown;                       // touches tenues (while "c" pressed)
};

enum class ComputerStatus { Created, Running, Paused, Finished, Failed, Stopped, Refused };
const char* computerStatusName(ComputerStatus s);   // « créé », « en marche »…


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
    /** Le jeu dépose lui-même un message dans la boîte de réception (il est lu au tick suivant).
        Entre ordinateurs, c'est le réseau qui le fait, tout seul, après chaque tick. */
    bool deliver(int id, const Message& message);
    /** Avance tous les ordinateurs en marche d'un tick (1/60 s), dans l'ordre de création,
        puis le réseau remet les messages envoyés pendant ce tick. */
    void tick();
    /** Joignable par le réseau (vrai au départ). Hors ligne : il ne reçoit plus rien, et ce qu'on
        lui envoie donne une erreur chez l'expéditeur. Le jeu décide (câble coupé, machine éteinte…). */
    bool setOnline(int id, bool online);
    bool online(int id) const;
    /** L'état de ses appareils, pour que le jeu l'applique :
        {"id","devices":[{"name","state":"on"|"off","power":n|null,"nominal":n|null}]} */
    std::string devicesJson(int id) const;

    /* ═══ machines et UPLOAD (étape D) ═══ */
    /** Le jeu décrit une machine du vaisseau. Renvoie son numéro (> 0). */
    int addMachine(const MachineSpec& spec);
    /** Enlève la machine et arrête les programmes installés dessus. */
    bool removeMachine(int machineId);
    /** Une machine hors ligne n'est pas mise à jour par UPLOAD et ne reçoit plus de messages. */
    bool setMachineOnline(int machineId, bool online);
    bool machineExists(int machineId) const;
    /** Installe le programme (vérifié d'abord sur chaque machine visée) et le lance. */
    UploadReport upload(const UploadRequest& request);
    /** Numéro de l'ordinateur qui fait tourner ce fichier sur cette machine (0 : aucun). */
    int installedComputer(int machineId, const std::string& file) const;
    /** Version de ce fichier installée sur cette machine (0 : jamais installé). */
    int installedVersion(int machineId, const std::string& file) const;
    /** {"machines":[{"id","name","ip","online","programs":[{"file","version","computer","status"}]}],
        "files":[{"file","shared","version","installedOn":[…]}]} */
    std::string installationsJson() const;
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
    /** Étape E (29/11/2026) : les appareils que le programme de cet ordinateur commande, dans l'ordre où
        ils apparaissent dans le texte (nommés par start, stop, put, x% / y% power, « = start (…) », ou
        « appareil = valeur »). Avec la table du jeu, seuls ses appareils sont gardés. Le jeu s'en sert
        pour sortir ces propulseurs de sa répartition automatique des poussées (aucune compensation
        automatique : le programme les commande seul). */
    std::vector<std::string> programDevices(int id) const;

    /** Étape G (29/11/2026) : garder les événements (vrai au départ) ? Les événements (« set », « cycle »,
        « machine »…) servent à l'éditeur et aux tests ; le jeu ne lit que les lignes (show, erreurs…).
        Faux : ils ne sont plus fabriqués du tout, pour tous les ordinateurs (ceux qui tournent aussi).
        Rien d'autre ne change : mêmes lignes, mêmes appareils, même réseau. */
    void setEventsKept(bool keep);
    bool eventsKept() const;

    /** Si la sortie n'est pas lue, elle est coupée au-delà de ce nombre de lignes (mémoire). */
    static constexpr size_t MAX_PENDING_LINES = 20000;

private:
    struct Computer;
    struct Machine;
    struct ProgramFile;
    std::map<int, std::unique_ptr<Computer>> computers_;
    std::map<int, std::unique_ptr<Machine>> machines_;
    std::map<std::string, std::unique_ptr<ProgramFile>> files_;
    int nextId_ = 1;
    int nextMachine_ = 1;
    long long ticks_ = 0;
    bool keepEvents_ = true;
    Computer* find(int id);
    const Computer* find(int id) const;
    void routeNetwork();
    int install(Machine& m, const std::string& file, const std::string& source, int version);
};

} // namespace hel
