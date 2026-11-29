/* ═══════════════════════════════════════════════════════════
   exprtree.hpp — calculs et conditions PRÉCOMPILÉS (étape C, 29/11/2026)

   Avant l'étape C, chaque calcul (« temp > seuil », « x * 2 ») était relu
   depuis son texte à chaque fois qu'il servait. Maintenant il est lu UNE fois,
   rangé sous forme d'arbre, puis calculé autant de fois qu'il le faut (60 fois
   par seconde dans une boucle always repeat).

   L'arbre suit EXACTEMENT l'ordre de calcul de l'ancien évaluateur : chaque
   nœud calcule ses enfants de gauche à droite, et la première erreur gagne.
   Une faute de forme (parenthèse manquante…) devient un nœud « Err » placé là
   où l'ancien évaluateur s'arrêtait : le message et le moment de l'erreur ne
   changent pas.

   Pas d'exceptions C++ : une erreur est rangée dans RuntimeState::err.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>
#include "value.hpp"

namespace hel {

/** Un nœud d'un calcul. Les enfants sont des indices dans CompiledExpr::nodes. */
struct ENode {
    enum Op : unsigned char {
        Num, Str,
        Time,          // le mot « time » (valeur spéciale, comme l'ancien évaluateur)
        Elapsed,       // « time » seul : le nombre de ticks écoulés
        Var, Prime,    // une variable ; « nom' » (valeur venue d'une commande personnalisée)
        Neg, Plus, Not,
        Mul, Div, Mod, Add, Sub,
        Cmp,           // comparaison ; num = 1 si « time <op> (n) » (secondes)
        And, Or,
        Btwn, Min, Max, Abs, SimpUp, SimpDown, Random,   // Random : num = nombre de décimales
        Err            // erreur : calcule d'abord ses enfants, puis donne le message « text »
    };
    Op op = Num;
    double num = 0;
    std::string text;
    std::vector<int> kids;
};

struct CompiledExpr {
    std::vector<ENode> nodes;
    int root = -1;
};

/** Une condition : and / or / not découpés comme avant, puis les formes spéciales
    « alert from <ip> », « message approb … », comparateur nu après check, ou un calcul. */
struct CNode {
    enum Op : unsigned char { Or, And, Not, AlertFrom, MessageApprob, Bare, Expr };
    Op op = Expr;
    std::string a, b;                     // AlertFrom : type, ip ; MessageApprob : action, « approb action » ; Bare : comparateur
    std::vector<int> kids;
    const CompiledExpr* expr = nullptr;   // Expr : le calcul (rangé dans le même cache)
};

struct CompiledCond {
    std::vector<CNode> nodes;
    int root = -1;
};

/** Les calculs déjà lus, rangés par leur texte. Le moteur pas à pas les remplit tous
    au démarrage d'un programme : pendant l'exécution, plus rien n'est relu. */
class ExprCache {
public:
    const CompiledExpr& expr(const std::string& src);
    const CompiledCond& cond(const std::string& src);
    size_t exprCount() const { return exprs_.size(); }
    size_t condCount() const { return conds_.size(); }
private:
    std::unordered_map<std::string, std::unique_ptr<CompiledExpr>> exprs_;
    std::unordered_map<std::string, std::unique_ptr<CompiledCond>> conds_;
};

} // namespace hel
