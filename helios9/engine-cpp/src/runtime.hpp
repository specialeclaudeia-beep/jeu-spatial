/* runtime.hpp — état d'exécution d'UN ordinateur (ses variables, ses appareils, son écran…).
   Depuis l'étape C (29/11/2026) : chaque ordinateur a son propre RuntimeState, qui vit tant que
   l'ordinateur tourne (exécution continue, tick après tick), et il n'y a plus d'exceptions C++ :
   une erreur est rangée dans « err » puis traitée par le moteur pas à pas (executor.cpp). */
#pragma once
#include <string>
#include <vector>
#include <unordered_map>
#include <unordered_set>
#include <optional>
#include <functional>
#include <initializer_list>
#include "value.hpp"
#include "ast.hpp"
#include "exprtree.hpp"

namespace hel {

struct Message {
    std::string type;   // message | alert | approb
    std::string from;
    std::string text;
    long long arrived = 0;   // tick de l'ordinateur au moment où le message est arrivé (étape D)
};

/** Un message qui part sur le réseau (étape D) : le chef d'orchestre le remet aux destinataires
    après le tick (il est lu par eux au tick suivant). */
struct OutMessage {
    std::string type;    // message | alert (une demande approb part comme un message, Notion § 12)
    std::string to;      // une adresse, « computer », ou « network » (diffusion)
    std::string text;
    int line = 0;
    int approbId = 0;    // > 0 : cet envoi est la demande approb n° approbId
};

struct ApprobRecord {
    int id = 0;
    std::string action;
    std::string target;
    long long tick = 0;
    bool resolved = false;
    long long sentAt = 0;       // tick du moteur au moment de l'envoi (une réponse doit arriver après)
    bool peerPresent = false;   // TEST : le destinataire est dans le TEST (pas de confirmation simulée)
};

struct LogEntry { long long tick = 0; std::string text; };

struct SensorState {
    std::unordered_map<std::string, double> values;
};

struct LoopRecord { std::string kind; bool paused = false; };

struct ActiveWait {
    int pos = 0;
    bool cancelled = false;
    std::vector<const Stmt*> fired;   // interruptions déjà déclenchées (déclenchement unique par wait)
};

/** Les champs d'un événement (name, value, machine, action, ok…) : quelques paires nom → texte,
    dans l'ordre où elles ont été écrites.
    Étape G (29/11/2026) : une petite liste au lieu d'une table de hachage (std::unordered_map).
    Un événement n'a que 1 à 4 champs, et fabriquer une table de hachage pour chacun était un des plus
    gros coûts du moteur (mesuré). On garde les mêmes façons de lire : find, count, at, [ ], for. */
class EventData {
public:
    using value_type = std::pair<std::string, std::string>;
    using iterator = std::vector<value_type>::iterator;
    using const_iterator = std::vector<value_type>::const_iterator;

    EventData() = default;
    EventData(std::initializer_list<value_type> init) {
        items_.reserve(init.size());
        for (const auto& kv : init) if (find(kv.first) == end()) items_.push_back(kv);   // comme une table : le premier gagne
    }

    std::string& operator[](const std::string& key) {
        for (auto& kv : items_) if (kv.first == key) return kv.second;
        items_.emplace_back(key, std::string());
        return items_.back().second;
    }
    iterator find(const std::string& key) {
        for (auto it = items_.begin(); it != items_.end(); ++it) if (it->first == key) return it;
        return items_.end();
    }
    const_iterator find(const std::string& key) const {
        for (auto it = items_.begin(); it != items_.end(); ++it) if (it->first == key) return it;
        return items_.end();
    }
    size_t count(const std::string& key) const { return find(key) != end() ? 1 : 0; }
    /** Le champ, ou un texte vide s'il n'existe pas (pas d'exception : le moteur compile sans). */
    const std::string& at(const std::string& key) const {
        static const std::string none;
        const auto it = find(key);
        return it != end() ? it->second : none;
    }
    iterator begin() { return items_.begin(); }
    iterator end() { return items_.end(); }
    const_iterator begin() const { return items_.begin(); }
    const_iterator end() const { return items_.end(); }
    size_t size() const { return items_.size(); }
    bool empty() const { return items_.empty(); }

private:
    std::vector<value_type> items_;
};

struct EngineEvent {
    std::string type;    // line, send, recv, cycle, set, ask, machine, confirm, log, show, error, warn, done, program-start, wait, check, call, sup, clear-screen
    int line = 0;
    std::string detail;  // message principal (error/warn/show/log/send…)
    long long ticks = 0; // wait : nombre de ticks attendus
    EventData data;      // champs structurés pour l'adaptateur (ex : name, value, machine, action, ok)
    long long tick = 0;  // tick de l'ordinateur où l'événement a eu lieu (rempli par RuntimeState::evt)

    EngineEvent(std::string t = {}, int l = 0, std::string d = {}, long long tk = 0,
                EventData dt = {})
        : type(std::move(t)), line(l), detail(std::move(d)), ticks(tk), data(std::move(dt)) {}
};

struct RuntimeState {
    /* Mode TEST (vrai) : sondes simulées (dérive), nominale 2000 par défaut, confirmation simulée.
       Mode réel (faux) : les valeurs viennent du jeu (update_inputs), rien n'est inventé. */
    bool testMode = true;
    /* Table des appareils (étape D). exactDevices vrai : seuls les appareils donnés par le jeu
       existent (mode réel, ou TEST avec la table du jeu). Faux : la liste de démonstration
       d'Arena (engine, cooler…) sert, en TEST seulement. */
    bool exactDevices = false;
    std::unordered_set<std::string> deviceNames;
    std::unordered_set<std::string> keysDown;   // touches tenues (mode réel, « while "c" pressed »)
    /* 0.17 : capteurs posés dans l'atelier (sondes données par le jeu). Valeur dans sensors.values :
       au départ celle du hangar, puis celle que le jeu donne (update_inputs). En TEST : celle du hangar. */
    std::unordered_set<std::string> gameSensors;

    /* Erreur d'exécution en cours (pas d'exceptions C++) : rangée par fail(), lue par le moteur. */
    std::optional<RuntimeError> err;
    void fail(std::string message, int line = 0) { if (!err) err = RuntimeError{ std::move(message), line }; }

    ExprCache cache;   // calculs déjà lus (précompilés au démarrage du programme)

    SensorState sensors;
    std::unordered_map<std::string, std::string> machines;  // engine → on/off…
    std::unordered_map<std::string, double> powers;         // puissances en cours par appareil (x%/y% power)
    std::unordered_map<std::string, double> nominalPower;   // nominale par appareil — fournie par l'hôte (jamais définitive)
    double defaultNominalPower = 2000.0;                    // repli simulateur — surchargeable par l'hôte
    std::unordered_set<std::string> defaultNominalNoticed;  // TEST : appareils déjà signalés « nominale par défaut »
    std::unordered_map<std::string, std::optional<Value>> vars;   // optional<Value> : nullopt = supprimée par sup
    std::optional<std::unordered_map<std::string, Value>> primeScope;
    std::optional<Value> lastReturn;

    std::string localIp = "166.016.900";
    long long steps = 0;
    int outputs = 0;
    int effectCount = 0;
    bool failed = false;
    long long ticks = 0;
    long long elapsedTicks = 0;
    std::optional<std::pair<std::string, std::string>> pendingCheck;
    std::vector<ApprobRecord> approbs;
    std::vector<ApprobRecord> pendingApprobs;
    std::vector<Message> inbox;
    std::vector<OutMessage> outbox;   // envois du tick en cours, que le réseau va remettre (étape D)
    std::optional<Message> lastReceived;
    bool lastReceivedUsed = false;   // Gwenaël, 02/12 : if message approb répond une seule fois à un message
    std::vector<LogEntry> log;
    std::vector<LoopRecord> loopStack;
    long long obsCount = 0;
    std::unordered_map<std::string, int> keyPresses;   // while "c" pressed — cycles restants
    std::optional<ActiveWait> activeWait;
    std::unordered_map<std::string, const Stmt*> commands;   // déclarations create command
    std::function<void()> onClearScreen;
    std::vector<EngineEvent> events;      // collectés pendant l'exécution (si keepEvents)
    /* Étape G : garder les événements ? Vrai par défaut (TEST, éditeur, ABI C). Le jeu ne lit que les
       lignes de ses ordinateurs : il les coupe (Orchestrator::setEventsKept), ce qui évite de les
       fabriquer pour rien. Les lignes (show, erreurs…) et tout le reste ne changent pas. */
    bool keepEvents = true;
    bool wantsEvents() const { return keepEvents || static_cast<bool>(evtFn); }
    std::vector<std::pair<std::string, std::string>> lines;  // type, texte — équivalent terminal
    std::vector<long long> lineTicks;                         // tick de chaque ligne (même ordre que lines)
    uint64_t seed = 42;

    std::function<void(const std::string&, const std::string&)> emitFn;   // pont hôte (facultatif)
    std::function<void(const EngineEvent&)> evtFn;                        // pont hôte (facultatif)

    void emit(const std::string& type, const std::string& text) {
        lines.emplace_back(type, text);
        lineTicks.push_back(ticks);
        if (emitFn) emitFn(type, text);
    }
    void evt(EngineEvent e) {
        if (!wantsEvents()) return;
        e.tick = ticks;
        if (evtFn) evtFn(e);
        if (keepEvents) events.push_back(std::move(e));
    }
};

} // namespace hel
