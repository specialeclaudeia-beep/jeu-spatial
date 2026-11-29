/* sensors.hpp — sondes & affichage (port spec.js + dérive de la démo). */
#pragma once
#include <string>
#include <vector>
#include "runtime.hpp"

namespace hel {

struct SensorDef { std::string name; std::string unit; double baseline; std::string note; };
extern const std::vector<SensorDef> SENSORS;
extern const std::vector<std::string> MACHINES;

SensorState createSensorState();
double readSensor(SensorState& state, const std::string& name, uint64_t& seed);   // xorshift
void hiddenDrift(SensorState& state, uint64_t& seed);
std::string formatSensor(const std::string& name, double v);
std::string formatShow(const std::string& expr, const Value& raw);
bool isSensorName(const std::string& name);

} // namespace hel
