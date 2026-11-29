/* runtime.hpp — état d'exécution mutable (équivalent createRuntimeState). */
#pragma once
#include <string>
#include <vector>
#include <unordered_map>
#include <optional>
#include <functional>
#include <chrono>
#include "value.hpp"
#include "ast.hpp"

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
    std::string type;    // line, send, recv, cycle, set, ask, machine, confirm, log, show, error, warn, done, program-start, wait, check, call, sup
    int line = 0;
    std::string detail;  // message principal (error/warn/show/log/send…)
    long long ticks = 0;
    std::unordered_map<std::string, std::string> data;   // champs structurés pour l'adaptateur (ex : name, value, machine, action, ok)
};

struct RuntimeState {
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
    uint64_t seed = 42;

    std::function<void(const std::string&, const std::string&)> emitFn;   // pont hôte (facultatif)
    std::function<void(const EngineEvent&)> evtFn;                        // pont hôte (facultatif)

    void emit(const std::string& type, const std::string& text) {
        lines.emplace_back(type, text);
        if (emitFn) emitFn(type, text);
    }
    void evt(EngineEvent e) {
        if (evtFn) evtFn(e);
        events.push_back(std::move(e));
    }
};

} // namespace hel
