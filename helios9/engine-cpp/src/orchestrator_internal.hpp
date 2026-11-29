/* orchestrator_internal.hpp — ce que le chef d'orchestre garde pour chaque ordinateur, chaque
   machine et chaque fichier installé. Interne au moteur : seuls orchestrator.cpp, network.cpp et
   installer.cpp l'utilisent (l'API publique est dans orchestrator.hpp). */
#pragma once
#include "orchestrator.hpp"
#include <map>

namespace hel {

constexpr const char* DEFAULT_IP = "166.016.900";

struct Orchestrator::Computer {
    int id = 0;
    ComputerSpec spec;
    ParsedProgram parsed;
    Analysis analysis;
    std::unique_ptr<Executor> exec;
    ComputerStatus status = ComputerStatus::Created;
    Inputs inputs;
    bool hasInputs = false;
    bool testLimit = false;
    Output pending;          // sortie écrite hors du moteur (programme refusé, réseau, UPLOAD)
    size_t droppedLines = 0;
    /* étape D */
    bool online = true;      // joignable par le réseau
    int machineId = 0;       // > 0 : programme installé par UPLOAD sur cette machine
    std::string file;        // … depuis ce fichier
    int version = 0;         // … dans cette version

    std::string ip() const { return spec.localIp.empty() ? std::string(DEFAULT_IP) : spec.localIp; }
    /** Le mode réel utilise toujours la table du jeu ; le TEST seulement si on le demande. */
    bool exactDevices() const { return !spec.testMode || spec.exactDevices; }
    bool live() const { return exec && (status == ComputerStatus::Running || status == ComputerStatus::Paused); }

    void applyInputs() {
        if (!exec || !hasInputs) return;
        exec->setJoystick(inputs.joystickX, inputs.joystickY);
        for (const auto& [name, value] : inputs.sensors) exec->setSensor(name, value);
        exec->setKeysDown(inputs.keysDown);
    }

    void syncStatus() {
        if (!exec) return;
        if (status != ComputerStatus::Running && status != ComputerStatus::Paused) return;
        switch (exec->status()) {
            case ExecStatus::Finished: status = ComputerStatus::Finished; break;
            case ExecStatus::Failed:   status = ComputerStatus::Failed; break;
            default: break;
        }
    }

    /** Si personne ne lit la sortie, on ne garde pas tout (mémoire) : les plus anciennes lignes partent. */
    void trimOutput() {
        if (!exec) return;
        RuntimeState& st = exec->state();
        if (st.lines.size() <= MAX_PENDING_LINES) return;
        const size_t drop = st.lines.size() - MAX_PENDING_LINES / 2;
        st.lines.erase(st.lines.begin(), st.lines.begin() + (long)drop);
        st.lineTicks.erase(st.lineTicks.begin(), st.lineTicks.begin() + (long)drop);
        droppedLines += drop;
        if (st.events.size() > MAX_PENDING_LINES) st.events.erase(st.events.begin(), st.events.end() - (long)(MAX_PENDING_LINES / 2));
    }
};

struct Orchestrator::Machine {
    int id = 0;
    MachineSpec spec;
    bool online = true;
    std::string ip() const { return spec.ip.empty() ? std::string(DEFAULT_IP) : spec.ip; }
};

struct Orchestrator::ProgramFile {
    std::string name;
    bool shared = false;
    int owner = 0;                       // programme local : sa machine
    int version = 0;                     // dernière version installée
    std::vector<int> installedOn;        // machines qui l'ont reçu (ordre d'installation)
    std::map<int, int> machineVersion;   // machine → version qu'elle fait tourner
    std::map<int, int> computerOf;       // machine → ordinateur (programme) qui le fait tourner
};

/** Contexte de vérification d'un ordinateur : ses appareils, son nom, la table exacte ou non. */
AnalyzeContext analyzeContextFor(const ComputerSpec& spec, bool exactDevices);

} // namespace hel
