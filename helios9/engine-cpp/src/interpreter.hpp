/* interpreter.hpp — le TEST d'un programme (bouton TEST de l'éditeur, outil hel, tests).
   Depuis l'étape C (29/11/2026), le TEST utilise LE MÊME moteur pas à pas que les ordinateurs
   du jeu (executor.hpp), en mode TEST : sondes, touches et confirmations simulées, et une durée
   bornée (600 ticks = 10 secondes de jeu par défaut). Il n'y a plus de simulation « d'un coup »
   (plus de 3 tours seulement pour always repeat, plus de limite de 500 opérations ni de 5000
   ticks par wait). Le TEST est séparé des programmes installés : il a son propre contexte. */
#pragma once
#include <string>
#include <vector>
#include <functional>
#include <unordered_map>
#include "runtime.hpp"
#include "parser.hpp"
#include "executor.hpp"

namespace hel {

constexpr long long TEST_DEFAULT_TICKS = 600;    // 10 secondes de jeu
constexpr size_t TEST_DEFAULT_MAX_LINES = 5000;  // le TEST s'arrête aussi si l'écran déborde

struct SimContext {
    std::string localIp;            // vide → 166.016.900
    std::vector<Message> fakeInbox; // messages de départ (tests)
    uint64_t seed = 42;             // rng déterministe (xorshift64*)
    double joystickX = 0.0;         // position joystick −1000…1000 (bornée par le moteur)
    double joystickY = 0.0;
    std::unordered_map<std::string, double> nominalPower;   // nominale par appareil (hôte) ; absente → defaultNominalPower
    double defaultNominalPower = 2000.0;                    // TEST seulement
    long long maxTicks = TEST_DEFAULT_TICKS;                // durée bornée du TEST
    size_t maxLines = TEST_DEFAULT_MAX_LINES;
    int budget = DEFAULT_BUDGET;                            // instructions au plus par tick
    std::function<void(const std::string& type, const std::string& text)> onEmit;   // lignes terminal
    std::function<void(const EngineEvent&)> onEvent;                                // événements machine
    std::function<void()> onClearScreen;                                            // clear screen
};

struct SimResult {
    bool ok = false;
    int outputs = 0;
    bool aborted = false;
    bool testLimit = false;         // le TEST a été arrêté par sa durée bornée (le programme tournait encore)
    long long ticks = 0;            // ticks joués
    RuntimeState state;             // état final complet (lignes, events, journal, machines…)
};

SimResult Simulate(const Program& program, const SimContext& ctx = {});

} // namespace hel
