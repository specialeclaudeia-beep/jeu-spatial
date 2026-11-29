/* expr.hpp — évaluation d'expressions & conditions (port du parseur JS). */
#pragma once
#include <string>
#include "value.hpp"
#include "runtime.hpp"

namespace hel {

Value evaluate(const std::string& src, RuntimeState& st);          // expressions complètes
int    evalCondition(const std::string& src, RuntimeState& st);    // conditions (and/or/not + alert/approb/check nus)
int    comparePublic(const std::string& op, const Value& l, const Value& r);  // exposition tests

} // namespace hel
