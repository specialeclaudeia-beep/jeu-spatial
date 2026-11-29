/* expr.hpp — calculs et conditions (précompilés depuis l'étape C, sans exceptions).
   Une erreur de calcul est rangée dans st.err (la première seulement) ; la valeur rendue
   vaut alors 0. Celui qui appelle regarde st.err juste après. */
#pragma once
#include <string>
#include "value.hpp"
#include "runtime.hpp"

namespace hel {

Value evaluate(const std::string& src, RuntimeState& st);          // expressions complètes
int    evalCondition(const std::string& src, RuntimeState& st);    // conditions (and/or/not + alert/approb/check nus)
void   precompileExpr(const std::string& src, RuntimeState& st);   // lit le calcul maintenant (au démarrage)
void   precompileCond(const std::string& src, RuntimeState& st);
int    comparePublic(const std::string& op, const Value& l, const Value& r);  // exposition tests

} // namespace hel
