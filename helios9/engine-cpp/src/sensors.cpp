#include "sensors.hpp"
#include "lexer.hpp"
#include <cmath>
#include <cstdlib>
#include <sstream>
#include <iomanip>

namespace hel {

const std::vector<SensorDef> SENSORS = {
    { "temp",     "°C",   636.0,  "Température du moteur" },
    { "pressure", "bar",  1.01,   "Pression cuve carburant" },
    { "fuel",     "%",    62.0,   "Niveau de carburant" },
    { "hull",     "%",    98.0,   "Intégrité structurelle" },
    { "o2",       "%",    20.9,   "Niveau d'O₂ à bord" },
    { "motion",   "bool", 0.0,    "Détection de mouvement (0/1)" },
    { "voltage",  "V",    27.4,  "Tension du bus électrique" },
    { "x",         "axe",  0.0,   "Position X du joystick (-1000…1000)" },
    { "y",         "axe",  0.0,   "Position Y du joystick (-1000…1000)" },
};

const std::vector<std::string> MACHINES = {
    "engine", "cooler", "alarm", "generator", "airlock", "lights", "shields", "reactor"
};

SensorState createSensorState() {
    SensorState s;
    for (const auto& d : SENSORS) s.values[d.name] = d.baseline;
    return s;
}

static double frand(uint64_t& seed) {
    // xorshift64* — déterministe à graine donnée
    seed ^= seed >> 12; seed ^= seed << 25; seed ^= seed >> 27;
    return (double)(seed * 0x2545F4914F6CDD1DULL >> 11) / (double)(1ULL << 53);
}

double readSensor(SensorState& state, const std::string& name, uint64_t& seed) {
    double v = state.values.count(name) ? state.values[name] : 0.0;
    if (name == "temp")          v += 3.0 + frand(seed) * 5.5;
    else if (name == "pressure") v += (frand(seed) - 0.5) * 0.04;
    else if (name == "fuel")     v = std::max(0.0, v - 0.03);
    else if (name == "o2")       v += (frand(seed) - 0.5) * 0.05;
    else if (name == "motion")   v = frand(seed) < 0.12 ? 1.0 : 0.0;
    else if (name == "voltage")  v += (frand(seed) - 0.5) * 0.2;
    v = round2(v);
    state.values[name] = v;
    return v;
}

void hiddenDrift(SensorState& state, uint64_t& seed) {
    for (const auto& d : SENSORS) {
        double v = state.values.count(d.name) ? state.values[d.name] : d.baseline;
        double nv = v;
        if (d.name == "temp")          nv = v + 2.2 + frand(seed) * 3.4;
        else if (d.name == "pressure") nv = v + (frand(seed) - 0.5) * 0.03;
        else if (d.name == "fuel")     nv = std::max(0.0, v - 0.012);
        else if (d.name == "o2")       nv = v + (frand(seed) - 0.5) * 0.04;
        else if (d.name == "motion")   nv = frand(seed) < 0.12 ? 1.0 : 0.0;
        else if (d.name == "voltage")  nv = v + (frand(seed) - 0.5) * 0.15;
        state.values[d.name] = round2(nv);
    }
}

std::string formatSensor(const std::string& name, double v) {
    if (name == "temp")     { std::ostringstream o; o << (int)std::lround(v) << " °C"; return o.str(); }
    if (name == "pressure") { std::ostringstream o; o << std::fixed << std::setprecision(2) << v << " bar"; return o.str(); }
    if (name == "fuel")     { std::ostringstream o; o << std::fixed << std::setprecision(1) << v << " %"; return o.str(); }
    if (name == "hull")     { std::ostringstream o; o << std::fixed << std::setprecision(1) << v << " %"; return o.str(); }
    if (name == "o2")       { std::ostringstream o; o << std::fixed << std::setprecision(1) << v << " %"; return o.str(); }
    if (name == "motion")   return v >= 0.5 ? "1" : "0";
    if (name == "voltage")  { std::ostringstream o; o << std::fixed << std::setprecision(1) << v << " V"; return o.str(); }
    return numberToText(v);
}

std::string formatShow(const std::string& expr, const Value& raw) {
    std::string trimmed = trimText(expr);
    bool identOnly = !trimmed.empty();
    for (char c : trimmed) if (!(std::isalnum((unsigned char)c) || c == '_')) { identOnly = false; break; }
    if (identOnly && isString(raw) == false) {
        const std::string& name = trimmed;
        if (isSensorName(name)) return name + " = " + formatSensor(name, asNumber(raw));
        return name + " = " + numberToText(asNumber(raw));
    }
    // chaîne brute littérale → texte déquoté
    if (trimmed.size() >= 2 && trimmed.front() == '"' && trimmed.back() == '"') return unquote(trimmed);
    return valueToText(raw);
}

bool isSensorName(const std::string& name) {
    for (const auto& d : SENSORS) if (d.name == name) return true;
    return false;
}

} // namespace hel
