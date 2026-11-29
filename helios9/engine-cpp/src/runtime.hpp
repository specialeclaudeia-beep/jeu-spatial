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
#include "value.hpp"
#include "ast.hpp"
#include "exprtree.hpp"

namespace hel {

struct Message {
    std::string type;   // message | alert | approb
    std::string from;
    std::string text;
};

struct ApprobRecord {
    int id = 0;
    std::string action;
    std::string target;
    long long tick = 0;
    bool resolved = false;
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

struct EngineEvent {
    std::string type;    // line, send, recv, cycle, set, ask, machine, confirm, log, show, error, warn, done, program-start, wait, check, call, sup, clear-screen
    int line = 0;
    std::string detail;  // message principal (error/warn/show/log/send…)
    long long ticks = 0; // wait : nombre de ticks attendus
    std::unordered_map<std::string, std::string> data;   // champs structurés pour l'adaptateur (ex : name, value, machine, action, ok)
    long long tick = 0;  // tick de l'ordinateur où l'événement a eu lieu (rempli par RuntimeState::evt)

    EngineEvent(std::string t = {}, int l = 0, std::string d = {}, long long tk = 0,
                std::unordered_map<std::string, std::string> dt = {})
        : type(std::move(t)), line(l), detail(std::move(d)), ticks(tk), data(std::move(dt)) {}
};

struct RuntimeState {
    /* Mode TEST (vrai) : sondes simulées (dérive), nominale 2000 par défaut, confirmation simulée.
       Mode réel (faux) : les valeurs viennent du jeu (update_inputs), rien n'est inventé. */
    bool testMode = true;
    std::unordered_set<std::string> keysDown;   // touches tenues (mode réel, « while "c" pressed »)

    /* Erreur d'exécution en cours (pas d'exceptions C++) : rangée par fail(), lue par le moteur. */
    std::optional<RuntimeError> err;
    void fail(std::string message, int line = 0) { if (!err) err = RuntimeError{ std::move(message), line }; }

    ExprCache cache;   // calculs déjà lus (précompilés au démarrage du programme)

    SensorState sensors;
    std::unordered_map<std::string, std::string> machines;  // engine → on/off…
    std::unordered_map<std::string, double> powers;         // puissances en cours par appareil (x%/y% power)
    std::unordered_map<std::string, double> nominalPower;   // nominale par appareil — fournie par l'hôte (jamais définitive)
    double defaultNominalPower = 2000.0;                    // repli simulateur — surchargeable par l'hôte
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
    std::optional<Message> lastReceived;
    std::vector<LogEntry> log;
    std::vector<LoopRecord> loopStack;
    long long obsCount = 0;
    std::unordered_map<std::string, int> keyPresses;   // while "c" pressed — cycles restants
    std::optional<ActiveWait> activeWait;
    std::unordered_map<std::string, const Stmt*> commands;   // déclarations create command
    std::function<void()> onClearScreen;
    std::vector<EngineEvent> events;      // collectés pendant la simulation (toujours)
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
        e.tick = ticks;
        if (evtFn) evtFn(e);
        events.push_back(std::move(e));
    }
};

} // namespace hel
