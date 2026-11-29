/* interpreter.hpp — simulation HEL-Lang (port async simulate de hel.js).
   Pas de sleep/timers : la simulation avance au pas (tick) en mode accéléré ;
   SIM_CYCLES = 3 cycles pour les boucles `always` (borne de sécurité 500 ops). */
#pragma once
#include <string>
#include <vector>
#include <functional>
#include <unordered_map>
#include "runtime.hpp"
#include "parser.hpp"

namespace hel {

struct SimContext {
    std::string localIp;            // vide → 166.016.900
    std::vector<Message> fakeInbox; // messages de départ (tests)
    uint64_t seed = 42;             // rng déterministe (xorshift64*)
    double joystickX = 0.0;         // position joystick −1000…1000 (bornée par le moteur)
    double joystickY = 0.0;
    std::unordered_map<std::string, double> nominalPower;   // nominale par appareil (hôte) ; absente → defaultNominalPower
    double defaultNominalPower = 2000.0;                    // repli — aucune table définitive n'est livrée
    std::function<void(const std::string& type, const std::string& text)> onEmit;   // lignes terminal
    std::function<void(const EngineEvent&)> onEvent;                                // événements machine
    std::function<void()> onClearScreen;                                            // clear screen
};

struct SimResult {
    bool ok = false;
    int outputs = 0;
    bool aborted = false;
    RuntimeState state;             // état final complet (lignes, events, journal, machines…)
};

SimResult Simulate(const Program& program, const SimContext& ctx = {});

} // namespace hel
